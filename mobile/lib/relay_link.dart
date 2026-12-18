import 'dart:async';
import 'dart:math';

import 'package:nearby/nearby.dart';
import 'package:universal_ble/universal_ble.dart';

import 'relay_engine.dart';

enum LinkPhase { off, searching, resting, available, error }

/// Foreground-only nearby transport with bounded, optional scan windows.
class RelayLink {
  RelayLink(
    this.engine, {
    required this.changed,
    required this.saved,
    required this.log,
  });

  static const serviceId = 'rescue-relay';
  static const _maxPeers = 3;
  final RelayEngine engine;
  final void Function() changed;
  final void Function() saved;
  final void Function(String) log;
  final _random = Random();
  final _subscriptions = <StreamSubscription<dynamic>>[];
  final _connecting = <String>{};
  final _flushing = <String>{};
  NearbyService? _service;
  Timer? _scanTimer;
  Timer? _outboxTimer;
  Future<void> _scanWork = Future.value();
  DiscoveryStrategy _strategy = DiscoveryStrategy.bleOnly;
  bool _lowPower = true;
  String? _key;
  LinkPhase phase = LinkPhase.off;

  int get connectedCount => _service?.connectedPeers.length ?? 0;
  bool get running => _service != null;
  String get _endpointId => engine.identity.public.id.substring(0, 24);

  void _phase(LinkPhase next) {
    phase = next;
    changed();
  }

  Future<void> start({
    required String passphrase,
    required DiscoveryStrategy strategy,
    required bool lowPower,
  }) async {
    await stop();
    _strategy = strategy;
    _lowPower = lowPower;
    _key = passphrase;
    try {
      if (strategy != DiscoveryStrategy.networkOnly) {
        await UniversalBle.requestPermissions();
      }
      final service = NearbyService(
        localPeerId: _endpointId,
        localDisplayName: 'RescueLink',
      );
      _service = service;
      _subscriptions.addAll([
        service.discoveredPeersStream.listen(
          (peers) => _discover(service, peers),
          onError: (Object error) => _fail('Discovery: $error'),
        ),
        service.peerStateStream.listen((event) {
          if (_service != service) return;
          log('${event.peer.id}: ${event.state.name}');
          if (event.state == PeerConnectionState.connected) {
            unawaited(_flush(service, event.peer.id));
          } else if (event.state == PeerConnectionState.disconnected) {
            engine.disconnected(event.peer.id);
          }
          changed();
        }, onError: (Object error) => _fail('Connection: $error')),
        service.payloadReceivedStream.listen((payload) {
          unawaited(_receive(service, payload));
        }, onError: (Object error) => _fail('Payload: $error')),
      ]);
      await service.startAdvertising(
        options: AdvertisingOptions(
          serviceId: serviceId,
          strategy: strategy,
          securityMode: SecurityMode.preSharedKey,
          preSharedKey: passphrase,
        ),
      );
      log('Nearby advertising ready');
      _outboxTimer = Timer.periodic(const Duration(seconds: 3), (_) => flush());
      scanNow();
    } catch (error) {
      await stop();
      _fail('Nearby start: $error');
    }
  }

  void _fail(String message) {
    log(message);
    _phase(LinkPhase.error);
  }

  void scanNow() {
    final service = _service;
    if (service != null) {
      _enqueueScan(() => _startWindow(service, const Duration(seconds: 12)));
    }
  }

  void _enqueueScan(Future<void> Function() work) {
    _scanWork = _scanWork.then((_) => work()).catchError((Object error) {
      if (running) _fail('Scan: $error');
    });
  }

  Future<void> _startWindow(NearbyService service, Duration duration) async {
    if (_service != service) return;
    _scanTimer?.cancel();
    if (connectedCount + _connecting.length >= _maxPeers) {
      await _pauseWindow(service);
      return;
    }
    if (!service.isDiscovering) {
      await service.startDiscovery(
        options: DiscoveryOptions(serviceId: serviceId, strategy: _strategy),
      );
    }
    if (_service != service) return;
    _phase(LinkPhase.searching);
    _scanTimer = Timer(
      duration,
      () => _enqueueScan(() => _pauseWindow(service)),
    );
  }

  Future<void> _pauseWindow(NearbyService service) async {
    if (_service != service) return;
    _scanTimer?.cancel();
    if (service.isDiscovering) await service.stopDiscovery();
    if (_service != service) return;
    _phase(LinkPhase.resting);
    final rest = Duration(
      milliseconds: (_lowPower ? 8000 : 4000) + _random.nextInt(800),
    );
    _scanTimer = Timer(rest, () {
      _enqueueScan(
        () => _startWindow(service, Duration(seconds: _lowPower ? 2 : 8)),
      );
    });
  }

  void _discover(NearbyService service, List<Peer> peers) {
    if (_service != service) return;
    final connected = service.connectedPeers.map((peer) => peer.id).toSet();
    for (final peer in peers) {
      if (connected.length + _connecting.length >= _maxPeers) break;
      // All enabled devices advertise and discover. A stable ordering avoids
      // double dialing the same pair during simultaneous discovery.
      if (_endpointId.compareTo(peer.id) >= 0 ||
          connected.contains(peer.id) ||
          !_connecting.add(peer.id)) {
        continue;
      }
      unawaited(_connect(service, peer));
    }
  }

  Future<void> _connect(NearbyService service, Peer peer) async {
    try {
      log('Connecting to ${peer.id}');
      await service.requestConnection(
        peer,
        preSharedKey: _key,
        timeout: const Duration(seconds: 20),
      );
    } catch (error) {
      log('Peer ${peer.id}: $error');
    } finally {
      if (_service == service) {
        _connecting.remove(peer.id);
        changed();
      }
    }
  }

  void flush() {
    final service = _service;
    if (service == null) return;
    for (final peer in service.connectedPeers) {
      unawaited(_flush(service, peer.id));
    }
  }

  Future<void> _flush(NearbyService service, String peer) async {
    if (_service != service || !_flushing.add(peer)) return;
    try {
      for (final frame in (await engine.pendingFor(peer)).take(8)) {
        if (_service != service) break;
        engine.noteOffered(peer, frame);
        await service.sendBytes(peer, frame.encode());
      }
    } catch (error) {
      log('Send retry queued for $peer: $error');
    } finally {
      if (_service == service) _flushing.remove(peer);
    }
  }

  Future<void> _receive(NearbyService service, NearbyPayload payload) async {
    final bytes = payload.bytes;
    final peer = payload.peerId;
    if (_service != service ||
        payload.type != PayloadType.bytes ||
        bytes == null ||
        peer == null) {
      return;
    }
    try {
      final receipt = await engine.receive(peer, bytes);
      saved();
      if (receipt != null && _service == service) {
        await service.sendBytes(peer, receipt.encode());
      }
      flush();
    } catch (error) {
      log('Rejected or interrupted message from $peer: $error');
    }
  }

  Future<void> stop() async {
    final service = _service;
    _service = null;
    _scanTimer?.cancel();
    _outboxTimer?.cancel();
    _scanTimer = null;
    _outboxTimer = null;
    await _scanWork;
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    _subscriptions.clear();
    if (service != null) {
      for (final peer in service.connectedPeers) {
        engine.disconnected(peer.id);
      }
      try {
        await service.dispose();
      } catch (error) {
        log('Stop: $error');
      }
    }
    _connecting.clear();
    _flushing.clear();
    _key = null;
    _phase(LinkPhase.off);
  }
}
