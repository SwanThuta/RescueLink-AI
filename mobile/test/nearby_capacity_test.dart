import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nearby/nearby.dart';

void main() {
  test(
    'connection slots include pending outgoing handshakes and recover',
    () async {
      final listener = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final sockets = <Socket>[];
      final subscription = listener.listen((socket) {
        sockets.add(socket);
        socket.listen((_) {}); // Hold handshake open without accepting it.
      });
      final service = NearbyService(localPeerId: 'hub', maxConnections: 2);
      addTearDown(() async {
        await service.dispose();
        for (final socket in sockets) {
          socket.destroy();
        }
        await subscription.cancel();
        await listener.close();
      });
      Peer peer(String id) => Peer(
        id: id,
        displayName: id,
        discoveredVia: DiscoveryMedium.network,
        ipAddress: listener.address.address,
        port: listener.port,
        lastSeen: DateTime.now(),
      );

      final first = service.requestConnection(
        peer('a'),
        timeout: const Duration(milliseconds: 500),
      );
      final second = service.requestConnection(
        peer('b'),
        timeout: const Duration(milliseconds: 500),
      );
      expect(service.hasConnectionCapacity, isFalse);
      expect(await service.requestConnection(peer('c')), isFalse);
      expect(await Future.wait([first, second]), [false, false]);
      expect(service.hasConnectionCapacity, isTrue);
      expect(sockets.length, 2);

      expect(
        await service.requestConnection(
          peer('c'),
          timeout: const Duration(milliseconds: 500),
        ),
        isFalse,
      );
      expect(sockets.length, 3);
      expect(service.hasConnectionCapacity, isTrue);
    },
  );
}
