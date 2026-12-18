import 'dart:convert';
import 'dart:typed_data';

import 'relay_protocol.dart';
import 'relay_store.dart';

/// All roles use the same persistent, bounded store-and-forward engine.
class RelayEngine {
  RelayEngine(this.store, this.identity, {int Function()? clock})
    : _clock = clock ?? (() => DateTime.now().millisecondsSinceEpoch);
  final RelayStore store;
  final RelayIdentity identity;
  final int Function() _clock;
  final Map<String, Set<String>> _offered = {};

  Future<String> createSos({
    PublicIdentity? team,
    LocationFix? location,
  }) async {
    final id = newId();
    final now = _clock();
    final envelope = team == null
        ? null
        : await _sealSos(id, now, team, location);
    await store.database.transaction((tx) async {
      await store.insertIncident(
        tx,
        id: id,
        createdAt: now,
        incoming: false,
        sender: identity.public,
        team: team,
        location: location,
      );
      if (envelope != null) {
        await store.saveEnvelope(tx, envelope, relayMaxHops, now);
      }
    });
    return id;
  }

  Future<RelayEnvelope> _sealSos(
    String id,
    int created,
    PublicIdentity team,
    LocationFix? location,
  ) => RelayEnvelope.seal(
    identity: identity,
    recipient: team,
    kind: RelayKind.sos,
    sosId: id,
    id: id,
    now: created,
    body: {'location': location?.toJson()},
  );

  /// Assign previously saved, unassigned requests once; never silently retarget.
  Future<void> assignPending(PublicIdentity team) async {
    final now = _clock();
    for (final incident in await store.incidents()) {
      if (incident.incoming ||
          incident.team != null ||
          now >= incident.createdAt + relayLifetime.inMilliseconds) {
        continue;
      }
      final envelope = await _sealSos(
        incident.id,
        incident.createdAt,
        team,
        incident.location,
      );
      await store.database.transaction((tx) async {
        final changed = await tx.update(
          'incidents',
          {'team': jsonEncode(team.toJson())},
          where: 'id = ? AND team IS NULL AND incoming = 0',
          whereArgs: [incident.id],
        );
        if (changed == 1) {
          await store.saveEnvelope(tx, envelope, relayMaxHops, now);
        }
      });
    }
  }

  Future<void> acknowledge(String sosId) async {
    await updateRescueStatus(sosId, RescueStage.acknowledged);
  }

  /// Only the assigned rescue device can advance a local incident. A repeat
  /// tap is idempotent, and competing writes are checked inside the transaction.
  Future<void> updateRescueStatus(String sosId, RescueStage stage) async {
    final incident = await store.findIncident(store.database, sosId);
    if (incident == null ||
        !incident.incoming ||
        incident.team?.id != identity.public.id) {
      throw StateError('Only the receiving rescue team can report progress');
    }
    if (incident.rescueStage == stage) return;
    if (stage.index != incident.rescueStage.index + 1) {
      throw StateError('Invalid rescue status transition');
    }
    final now = _clock();
    final update = await RelayEnvelope.seal(
      identity: identity,
      recipient: incident.sender,
      kind: RelayKind.forStage(stage),
      sosId: sosId,
      now: now,
      body: {},
    );
    await store.database.transaction((tx) async {
      final current = await store.findIncident(tx, sosId);
      if (current == null ||
          !current.incoming ||
          current.team?.id != identity.public.id) {
        throw StateError('Rescue incident is unavailable');
      }
      if (current.rescueStage == stage) return;
      if (stage.index != current.rescueStage.index + 1) {
        throw StateError('Rescue status has changed');
      }
      await store.saveEnvelope(tx, update, relayMaxHops, now);
      await store.recordRescueUpdate(tx, update, stage, now);
    });
  }

  Future<List<RelayFrame>> pendingFor(String peer) async =>
      (await store.pendingFor(peer, _clock()))
          .map((item) => RelayFrame.message(item.envelope, item.remaining - 1))
          .toList();

  /// A hop receipt is accepted only for a message offered to this session peer.
  void noteOffered(String peer, RelayFrame frame) {
    final envelope = frame.envelope;
    if (envelope != null) (_offered[peer] ??= {}).add(envelope.id);
  }

  void disconnected(String peer) => _offered.remove(peer);

  Future<RelayFrame?> receive(String peer, Uint8List bytes) async {
    final frame = RelayFrame.decode(bytes);
    final receiptId = frame.receiptId;
    if (receiptId != null) {
      if (_offered[peer]?.contains(receiptId) != true) return null;
      await store.database.transaction((tx) async {
        final saved = await tx.query(
          'envelopes',
          where: 'id = ?',
          whereArgs: [receiptId],
        );
        if (saved.isEmpty) return;
        final envelope = StoredEnvelope.fromRow(saved.first).envelope;
        await store.markPeer(tx, peer, receiptId);
        if (envelope.kind == RelayKind.sos &&
            envelope.sender.id == identity.public.id) {
          await store.advanceDelivery(
            tx,
            envelope.sosId,
            DeliveryStage.relayed,
          );
        }
      });
      _offered[peer]?.remove(receiptId);
      return null;
    }
    final envelope = frame.envelope!;
    final now = _clock();
    if (envelope.expiresAt <= now ||
        envelope.createdAt > now + const Duration(hours: 6).inMilliseconds ||
        !await envelope.verify()) {
      throw const FormatException('Invalid or expired signature');
    }

    final intended = envelope.recipient == identity.public.id;
    LocationFix? location;
    RelayEnvelope? teamReceipt;
    if (intended) {
      final body = await envelope.decrypt(identity);
      if (envelope.kind == RelayKind.sos) {
        location = LocationFix.decode(body['location']);
        teamReceipt = await RelayEnvelope.seal(
          identity: identity,
          recipient: envelope.sender,
          kind: RelayKind.teamReceived,
          sosId: envelope.sosId,
          now: now,
          body: {},
        );
      }
    }
    await store.database.transaction((tx) async {
      final inserted = await store.saveEnvelope(
        tx,
        envelope,
        intended ? 0 : frame.remaining,
        now,
      );
      if (inserted && intended) {
        if (envelope.kind == RelayKind.sos) {
          final existing = await store.findIncident(tx, envelope.sosId);
          if (existing != null) throw const FormatException('SOS ID collision');
          await store.insertIncident(
            tx,
            id: envelope.sosId,
            createdAt: envelope.createdAt,
            incoming: true,
            sender: envelope.sender,
            team: identity.public,
            location: location,
          );
          await store.saveEnvelope(tx, teamReceipt!, relayMaxHops, now);
        } else {
          final incident = await store.findIncident(tx, envelope.sosId);
          if (incident == null ||
              incident.incoming ||
              incident.team?.id != envelope.sender.id) {
            throw const FormatException('Response from an unauthorized team');
          }
          await store.advanceDelivery(
            tx,
            envelope.sosId,
            DeliveryStage.delivered,
          );
          final stage = envelope.kind.rescueStage;
          if (stage != null) {
            await store.recordRescueUpdate(tx, envelope, stage, now);
          }
        }
      }
      await store.markPeer(tx, peer, envelope.id);
    });
    // The durable transaction has completed before this receipt exists.
    return RelayFrame.receipt(envelope.id);
  }
}
