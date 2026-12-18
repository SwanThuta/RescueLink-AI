import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rescuelink/relay_engine.dart';
import 'package:rescuelink/relay_protocol.dart';
import 'package:rescuelink/relay_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  test(
    'service database survives UI closure and sends the saved SOS',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'rescuelink-service-',
      );
      Future<RelayStore> open(String name) => RelayStore.open(
        factory: databaseFactoryFfi,
        file: '${directory.path}/$name.db',
      );
      final uiStore = await open('citizen');
      final serviceStore = await open('citizen');
      final teamStore = await open('team');
      final identity = await RelayIdentity.fromSeeds(
        randomBytes(32),
        randomBytes(32),
      );
      final teamIdentity = await RelayIdentity.fromSeeds(
        randomBytes(32),
        randomBytes(32),
      );
      final ui = RelayEngine(uiStore, identity);
      final service = RelayEngine(serviceStore, identity);
      final team = RelayEngine(teamStore, teamIdentity);
      var uiClosed = false;
      addTearDown(() async {
        if (!uiClosed) await uiStore.close();
        await serviceStore.close();
        await teamStore.close();
        await directory.delete(recursive: true);
      });

      final sosId = await ui.createSos();
      await ui.assignPending(teamIdentity.public);
      await uiStore.close();
      uiClosed = true;
      final request = (await service.pendingFor('team')).single;
      service.noteOffered('team', request);
      final receipt = await team.receive('citizen', request.encode());
      await service.receive('team', receipt!.encode());
      await team.acknowledge(sosId);
      for (final response in await team.pendingFor('citizen')) {
        await service.receive('team', response.encode());
      }
      final reopened = await open('citizen');
      try {
        final incident = (await reopened.incidents()).single;
        expect(incident.id, sosId);
        expect(incident.delivery, DeliveryStage.delivered);
        expect(incident.acknowledged, isTrue);
      } finally {
        await reopened.close();
      }
    },
  );

  test('SOS and signed response survive a three-node offline relay', () async {
    final directory = await Directory.systemTemp.createTemp('rescuelink-test-');
    Future<RelayStore> open(String name) => RelayStore.open(
      factory: databaseFactoryFfi,
      file: '${directory.path}/$name.db',
    );
    Future<RelayIdentity> identity() =>
        RelayIdentity.fromSeeds(randomBytes(32), randomBytes(32));

    final a = await open('citizen');
    var b = await open('relay');
    final c = await open('rescue');
    final citizen = RelayEngine(a, await identity());
    final relayIdentity = await identity();
    var relay = RelayEngine(b, relayIdentity);
    final rescue = RelayEngine(c, await identity());
    addTearDown(() async {
      await a.close();
      await b.close();
      await c.close();
      await directory.delete(recursive: true);
    });

    final location = LocationFix(
      16.73,
      95.65,
      15,
      DateTime.now().millisecondsSinceEpoch,
    );
    final id = await citizen.createSos(location: location);
    expect((await a.incidents()).single.delivery, DeliveryStage.pending);
    expect(await citizen.pendingFor('relay'), isEmpty);
    await citizen.assignPending(rescue.identity.public);

    final first = (await citizen.pendingFor('relay')).single;
    citizen.noteOffered('relay', first);
    await relay.receive('citizen', first.encode()); // Lost hop receipt.
    citizen.disconnected('relay');
    expect((await a.incidents()).single.delivery, DeliveryStage.pending);
    final retry = (await citizen.pendingFor('relay')).single;
    expect(retry.envelope!.id, id);
    citizen.noteOffered('relay', retry);
    final receipt = await relay.receive('citizen', retry.encode());
    await citizen.receive('relay', receipt!.encode());
    expect((await a.incidents()).single.delivery, DeliveryStage.relayed);
    expect(await b.incidents(), isEmpty);

    await b.close();
    b = await open('relay');
    relay = RelayEngine(b, relayIdentity);
    final carried = (await relay.pendingFor('rescue')).single;
    relay.noteOffered('rescue', carried);
    final received = await rescue.receive('relay', carried.encode());
    await relay.receive('rescue', received!.encode());
    await rescue.receive('relay', carried.encode());
    final incident = (await c.incidents()).single;
    expect(incident.id, id);
    expect(incident.location!.toJson(), location.toJson());
    await rescue.acknowledge(id);
    await rescue.acknowledge(id);
    for (final response in await rescue.pendingFor('relay')) {
      rescue.noteOffered('relay', response);
      final saved = await relay.receive('rescue', response.encode());
      await rescue.receive('relay', saved!.encode());
    }
    expect(await b.incidents(), isEmpty);
    final responses = (await relay.pendingFor('citizen')).reversed.toList();
    expect(responses.length, 2);
    expect(responses.first.envelope!.kind, RelayKind.acknowledged);
    for (final response in responses) {
      relay.noteOffered('citizen', response);
      final saved = await citizen.receive('relay', response.encode());
      await relay.receive('citizen', saved!.encode());
      await citizen.receive('relay', response.encode());
    }
    final result = (await a.incidents()).single;
    expect(result.id, id);
    expect(result.delivery, DeliveryStage.delivered);
    expect(result.acknowledged, isTrue);
    expect(await relay.pendingFor('citizen'), isEmpty);

    final fake = await RelayEnvelope.seal(
      identity: relayIdentity,
      recipient: citizen.identity.public,
      kind: RelayKind.acknowledged,
      sosId: id,
      now: DateTime.now().millisecondsSinceEpoch,
      body: {},
    );
    await expectLater(
      citizen.receive('relay', RelayFrame.message(fake, 7).encode()),
      throwsFormatException,
    );
    expect(
      (await a.incidents()).single.acknowledgementId,
      result.acknowledgementId,
    );

    final noLocationId = await citizen.createSos();
    await citizen.assignPending(rescue.identity.public);
    final direct = (await citizen.pendingFor(
      'rescue',
    )).firstWhere((frame) => frame.envelope!.sosId == noLocationId);
    final directReceipt = await rescue.receive('citizen', direct.encode());
    expect(directReceipt!.receiptId, noLocationId);
    final withoutGps = await c.findIncident(c.database, noLocationId);
    expect(withoutGps!.location, isNull);
  });
}
