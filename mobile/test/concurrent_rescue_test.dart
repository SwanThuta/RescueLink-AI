import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rescuelink/relay_engine.dart';
import 'package:rescuelink/relay_protocol.dart';
import 'package:rescuelink/relay_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

String endpoint(RelayEngine engine) =>
    engine.identity.public.id.substring(0, 24);

Future<void> transfer(
  RelayEngine sender,
  RelayEngine receiver,
  RelayFrame frame, {
  bool loseReceipt = false,
}) async {
  sender.noteOffered(endpoint(receiver), frame);
  final receipt = await receiver.receive(endpoint(sender), frame.encode());
  expect(receipt?.receiptId, frame.envelope!.id);
  if (!loseReceipt) await sender.receive(endpoint(receiver), receipt!.encode());
}

void main() {
  sqfliteFfiInit();

  test(
    'three simultaneous citizens receive independent signed rescue progress',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'rescuelink-concurrent-',
      );
      final stores = <RelayStore>[];
      Future<RelayEngine> node(String name) async {
        final store = await RelayStore.open(
          factory: databaseFactoryFfi,
          file: '${directory.path}/$name.db',
        );
        stores.add(store);
        return RelayEngine(
          store,
          await RelayIdentity.fromSeeds(randomBytes(32), randomBytes(32)),
        );
      }

      addTearDown(() async {
        for (final store in stores) {
          await store.close();
        }
        await directory.delete(recursive: true);
      });
      final team = await node('team');
      final relay = await node('relay');
      final citizens = await Future.wait([node('a'), node('b'), node('c')]);
      final ids = await Future.wait(
        citizens.map(
          (citizen) => citizen.createSos(team: team.identity.public),
        ),
      );
      expect(ids.toSet().length, 3);

      // Three independent sessions submit requests before the team processes any.
      await Future.wait(
        citizens.map((citizen) async {
          final frame = (await citizen.pendingFor(endpoint(team))).single;
          await transfer(citizen, team, frame);
          await transfer(
            citizen,
            team,
            frame,
          ); // Lost or repeated application delivery.
        }),
      );
      expect(
        (await team.store.incidents()).map((item) => item.id).toSet(),
        ids.toSet(),
      );

      // The team cannot skip stages, and a citizen cannot issue its own rescue status.
      await expectLater(
        team.updateRescueStatus(ids[1], RescueStage.rescued),
        throwsStateError,
      );
      await expectLater(
        citizens[0].updateRescueStatus(ids[0], RescueStage.acknowledged),
        throwsStateError,
      );
      // Acknowledge out of order, including competing identical taps.
      await Future.wait([
        for (final index in [2, 0, 1, 1]) team.acknowledge(ids[index]),
      ]);
      await Future.wait([
        for (final id in ids) team.updateRescueStatus(id, RescueStage.onTheWay),
      ]);
      await Future.wait([
        for (final index in [2, 0])
          team.updateRescueStatus(ids[index], RescueStage.rescued),
      ]);
      final teamIncidents = {
        for (final item in await team.store.incidents()) item.id: item,
      };
      expect(teamIncidents[ids[1]]!.updates.length, 2);
      expect(teamIncidents[ids[0]]!.updates.length, 3);
      expect(teamIncidents[ids[2]]!.updates.length, 3);

      // Direct-recipient packets take precedence over unrelated encrypted relay copies.
      for (var i = 0; i < 2; i++) {
        final citizen = citizens[i];
        final pending = await team.pendingFor(endpoint(citizen));
        expect(pending.first.envelope!.recipient, citizen.identity.public.id);
        final own = pending
            .where(
              (frame) =>
                  frame.envelope!.recipient == citizen.identity.public.id,
            )
            .toList();
        expect(
          own.length,
          i == 0 ? 4 : 3,
        ); // Team delivery receipt plus progress events.
        for (final frame in own.reversed) {
          await transfer(team, citizen, frame);
          await transfer(team, citizen, frame);
        }
      }

      // C is disconnected. Carry its updates through another phone; a late ACK
      // and duplicate Rescued update must not roll back the current rescue state.
      final offline = citizens[2];
      final carried = (await team.pendingFor(endpoint(relay)))
          .where(
            (frame) => frame.envelope!.recipient == offline.identity.public.id,
          )
          .toList();
      expect(carried.length, 4);
      for (final frame in carried) {
        await transfer(team, relay, frame);
      }
      expect(await relay.store.incidents(), isEmpty);
      final returned = (await relay.pendingFor(
        endpoint(offline),
      )).reversed.toList();
      expect(returned.first.envelope!.kind, RelayKind.rescued);
      await transfer(relay, offline, returned.first, loseReceipt: true);
      final first = (await offline.store.incidents()).single;
      expect(first.rescueStage, RescueStage.rescued);
      expect(first.acknowledgementId, isNull);
      expect(first.updates.map((update) => update.stage), [
        RescueStage.rescued,
      ]);
      relay.disconnected(endpoint(offline));
      final retries = (await relay.pendingFor(
        endpoint(offline),
      )).reversed.toList();
      for (final frame in retries) {
        await transfer(relay, offline, frame);
      }
      expect(await relay.pendingFor(endpoint(offline)), isEmpty);

      for (var i = 0; i < citizens.length; i++) {
        final incident = (await citizens[i].store.incidents()).single;
        expect(incident.id, ids[i]);
        expect(incident.delivery, DeliveryStage.delivered);
        expect(
          incident.rescueStage,
          i == 1 ? RescueStage.onTheWay : RescueStage.rescued,
        );
        expect(incident.updates.length, i == 1 ? 2 : 3);
        expect(
          incident.updates.map((update) => update.id).toSet().length,
          incident.updates.length,
        );
        expect(incident.acknowledgementId, isNotNull);
      }

      final forged = await RelayEnvelope.seal(
        identity: relay.identity,
        recipient: citizens[1].identity.public,
        kind: RelayKind.rescued,
        sosId: ids[1],
        now: DateTime.now().millisecondsSinceEpoch,
        body: {},
      );
      await expectLater(
        citizens[1].receive(
          endpoint(relay),
          RelayFrame.message(forged, 7).encode(),
        ),
        throwsFormatException,
      );
      expect(
        (await citizens[1].store.incidents()).single.rescueStage,
        RescueStage.onTheWay,
      );
    },
  );

  test(
    'v0.3 acknowledged incident migrates and resumes with its original ID',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'rescuelink-migration-',
      );
      final path = '${directory.path}/old.db';
      final team = await RelayIdentity.fromSeeds(
        randomBytes(32),
        randomBytes(32),
      );
      final citizen = await RelayIdentity.fromSeeds(
        randomBytes(32),
        randomBytes(32),
      );
      final sosId = newId();
      final now = DateTime.now().millisecondsSinceEpoch;
      final acknowledgement = await RelayEnvelope.seal(
        identity: team,
        recipient: citizen.public,
        kind: RelayKind.acknowledged,
        sosId: sosId,
        body: {},
        now: now,
      );
      final db = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, version) async {
            await db.execute(
              'CREATE TABLE incidents (id TEXT PRIMARY KEY, created_at INTEGER, incoming INTEGER, sender TEXT, team TEXT, location TEXT, delivery INTEGER, ack_id TEXT)',
            );
            await db.execute(
              'CREATE TABLE envelopes (id TEXT PRIMARY KEY, json TEXT, remaining INTEGER, expires_at INTEGER)',
            );
            await db.execute(
              'CREATE TABLE peer_receipts (peer TEXT, id TEXT, PRIMARY KEY(peer,id))',
            );
          },
        ),
      );
      await db.insert('incidents', {
        'id': sosId,
        'created_at': now,
        'incoming': 1,
        'sender': jsonEncode(citizen.public.toJson()),
        'team': jsonEncode(team.public.toJson()),
        'location': 'null',
        'delivery': DeliveryStage.delivered.index,
        'ack_id': acknowledgement.id,
      });
      await db.insert('envelopes', {
        'id': acknowledgement.id,
        'json': jsonEncode(acknowledgement.toJson()),
        'remaining': relayMaxHops,
        'expires_at': acknowledgement.expiresAt,
      });
      await db.close();
      final store = await RelayStore.open(
        factory: databaseFactoryFfi,
        file: path,
      );
      try {
        final engine = RelayEngine(store, team);
        final migrated = (await store.incidents()).single;
        expect(migrated.rescueStage, RescueStage.acknowledged);
        expect(migrated.acknowledgementId, acknowledgement.id);
        expect(migrated.updates.single.reportedAt, now);
        expect(migrated.updates.single.recordedAt, isNull);
        await engine.updateRescueStatus(sosId, RescueStage.onTheWay);
        expect(
          (await store.incidents()).single.rescueStage,
          RescueStage.onTheWay,
        );
        expect(
          (await engine.pendingFor(citizen.public.id.substring(0, 24))).length,
          2,
        );
      } finally {
        await store.close();
        await directory.delete(recursive: true);
      }
    },
  );
}
