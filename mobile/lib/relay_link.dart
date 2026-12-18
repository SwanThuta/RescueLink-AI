import 'dart:async';

import 'package:nearby/nearby.dart';
import 'package:universal_ble/universal_ble.dart';

import 'relay_engine.dart';

enum LinkPhase { off, searching, resting, available, error }

/// The foreground-service isolate exclusively owns the radio. Android's
/// filtered low-power BLE scan handles duty cycling even with the screen off.
class RelayLink {
  RelayLink(
    this.engine, {
    required this.changed,
    required this.saved,
    required this.log,
  });

  static const serviceId = 'rescue-relay';
  static const _maxPeers = 3;
  static const _retryInterval = Duration(seconds: 10);
  static const _idleTimeout = Duration(seconds: 40);
  static const _peerCooldown = Duration(seconds: 45);
  static final _endpointPattern = RegExp(r'^[a-f0-9]{24}$');
  final RelayEngine engine;
  final void Function() changed;
  final void Function() saved;
  final void Function(String) log;
  final _subscriptions = <StreamSubscription<dynamic>>[];
  final _connecting = <String>{};
  final _flushing = <String>{};
  final _lastActivity = <String, DateTime>{};
  final _cooldown = <String, DateTime>{};
  final _retryRounds = <String, int>{};
  final _receiving = <Future<void>>{};
  NearbyService? _service;
  Timer? _outboxTimer;
  String? _key;
  DiscoveryStrategy _strategy = DiscoveryStrategy.bleOnly;
  LinkPhase phase = LinkPhase.off;

  int get connectedCount => _service?.connectedPeers.length ?? 0;
  bool get running => _service != null;
  String get _endpointId => engine.identity.public.id.substring(0, 24);

  void _phase(LinkPhase next) {
    if (phase == next) return;
    phase = next;
    changed();
  }

  Future<void> start({
    required String passphrase,
    required DiscoveryStrategy strategy,
    required bool lowPower,
  }) async {
    await stop();
    _key = passphrase;
    _strategy = strategy;
    try {
      if (!await UniversalBle.hasPermissions()) {
        throw StateError('Nearby permission must be granted in the app');
      }
      final dispatcher = BleScanDispatcher.instance;
      dispatcher.nativeScanFilter = ScanFilter(
        withServices: [BleDiscoveryService.generateServiceUuid(serviceId)],
      );
      dispatcher.androidScanMode = lowPower
          ? AndroidScanMode.lowPower
          : AndroidScanMode.balanced;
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
          final peer = event.peer.id;
          log('$peer: ${event.state.name}');
          if (event.state == PeerConnectionState.connected) {
            _lastActivity[peer] = DateTime.now();
            if (connectedCount > _maxPeers) {
              unawaited(_disconnect(service, peer));
            } else {
              _phase(LinkPhase.available);
              _startRetries(service);
              unawaited(_flush(service, peer));
            }
          } else if (event.state == PeerConnectionState.disconnected) {
            engine.disconnected(peer);
            _lastActivity.remove(peer);
            _retryRounds.remove(peer);
            _cooldown[peer] = DateTime.now().add(_peerCooldown);
            if (connectedCount == 0) {
              _outboxTimer?.cancel();
              _outboxTimer = null;
              _phase(LinkPhase.searching);
            }
          }
          changed();
        }, onError: (Object error) => _fail('Connection: $error')),
        service.payloadReceivedStream.listen((payload) {
          final work = _receive(service, payload);
          _receiving.add(work);
          unawaited(work.whenComplete(() => _receiving.remove(work)));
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
      await service.startDiscovery(
        options: DiscoveryOptions(serviceId: serviceId, strategy: strategy),
      );
      _phase(LinkPhase.searching);
      log('Filtered nearby discovery ready');
    } catch (error) {
      await stop();
      _fail('Nearby start: $error');
    }
  }

  void _fail(String message) {
    log(message);
    _phase(LinkPhase.error);
  }

  Future<void> radioUnavailable(String message) async {
    await stop();
    _fail(message);
  }

  void _discover(NearbyService service, List<Peer> peers) {
    if (_service != service) return;
    final now = DateTime.now();
    _cooldown.removeWhere((_, until) => !until.isAfter(now));
    final connected = service.connectedPeers.map((peer) => peer.id).toSet();
    for (final peer in peers) {
      if (connected.length + _connecting.length >= _maxPeers) break;
      // A scan result may arrive before its manufacturer-data scan response.
      // Wait for the advertised stable ID instead of using a temporary MAC.
      if (!_endpointPattern.hasMatch(peer.id) ||
          _endpointId.compareTo(peer.id) >= 0 ||
          connected.contains(peer.id) ||
          _cooldown.containsKey(peer.id) ||
          !_connecting.add(peer.id)) {
        continue;
      }
      unawaited(_connect(service, peer));
    }
  }

  Future<void> _connect(NearbyService service, Peer peer) async {
    try {
      final accepted = await service.requestConnection(
        peer,
        preSharedKey: _key,
        timeout: const Duration(seconds: 20),
      );
      if (!accepted && _service == service) {
        _cooldown[peer.id] = DateTime.now().add(_peerCooldown);
      }
    } catch (error) {
      if (_service == service) {
        _cooldown[peer.id] = DateTime.now().add(_peerCooldown);
      }
      log('Peer ${peer.id}: $error');
    } finally {
      if (_service == service) {
        _connecting.remove(peer.id);
        changed();
      }
    }
  }

  void _startRetries(NearbyService service) {
    _outboxTimer ??= Timer.periodic(_retryInterval, (_) {
      if (_service != service || service.connectedPeers.isEmpty) {
        _outboxTimer?.cancel();
        _outboxTimer = null;
        return;
      }
      flush();
    });
  }

  void scanNow() => flush();

  Future<void> checkDiscovery() async {
    final service = _service;
    if (service == null || _connecting.isNotEmpty) return;
    if (await UniversalBle.isScanning()) return;
    if (_service != service) return;
    try {
      await service.stopDiscovery();
      await service.startDiscovery(
        options: DiscoveryOptions(serviceId: serviceId, strategy: _strategy),
      );
      _phase(connectedCount == 0 ? LinkPhase.searching : LinkPhase.available);
      log('Recovered filtered discovery');
    } catch (error) {
      _fail('Discovery recovery: $error');
    }
  }

  void flush() {
    final service = _service;
    if (service == null) return;
    for (final peer in service.connectedPeers) {
      unawaited(_flush(service, peer.id));
    }
  }

  Future<void> _disconnect(NearbyService service, String peer) async {
    _cooldown[peer] = DateTime.now().add(_peerCooldown);
    try {
      await service.disconnect(peer, reason: 'Relay session idle');
    } catch (error) {
      log('Disconnect $peer: $error');
    } finally {
      engine.disconnected(peer);
      _lastActivity.remove(peer);
      _retryRounds.remove(peer);
    }
  }

  Future<void> _flush(NearbyService service, String peer) async {
    if (_service != service || !_flushing.add(peer)) return;
    try {
      final frames = await engine.pendingFor(peer);
      if (_service != service) return;
      if (frames.isEmpty &&
          DateTime.now().difference(_lastActivity[peer] ?? DateTime.now()) >=
              _idleTimeout) {
        await _disconnect(service, peer);
        return;
      }
      if (frames.isNotEmpty) {
        final rounds = (_retryRounds[peer] ?? 0) + 1;
        _retryRounds[peer] = rounds;
        if (rounds > 5) {
          await _disconnect(service, peer);
          return;
        }
      } else {
        _retryRounds.remove(peer);
      }
      for (final frame in frames.take(8)) {
        if (_service != service) break;
        engine.noteOffered(peer, frame);
        await service.sendBytes(peer, frame.encode());
        _lastActivity[peer] = DateTime.now();
      }
    } catch (error) {
      log('Send retry queued for $peer: $error');
      if (DateTime.now().difference(_lastActivity[peer] ?? DateTime.now()) >=
          _idleTimeout) {
        await _disconnect(service, peer);
      }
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
      _lastActivity[peer] = DateTime.now();
      _retryRounds.remove(peer);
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
    _outboxTimer?.cancel();
    _outboxTimer = null;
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
    await Future.wait(_receiving.toList());
    _connecting.clear();
    _flushing.clear();
    _lastActivity.clear();
    _cooldown.clear();
    _retryRounds.clear();
    _key = null;
    _phase(LinkPhase.off);
  }
}
