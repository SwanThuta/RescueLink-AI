import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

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
  final _sendQueues = <String, Future<void>>{};
  final _sessionGeneration = <String, int>{};
  final _random = Random();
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
        maxConnections: _maxPeers,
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
            _sessionGeneration[peer] = (_sessionGeneration[peer] ?? 0) + 1;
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
            _deferPeer(peer);
            _sessionGeneration[peer] = (_sessionGeneration[peer] ?? 0) + 1;
            _sendQueues.remove(peer);
            if (connectedCount == 0) {
              _outboxTimer?.cancel();
              _outboxTimer = null;
              _phase(LinkPhase.searching);
            }
            // A slot has opened; another recently discovered phone may be waiting.
            _discover(service, service.discoveredPeers);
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
      if (!service.hasConnectionCapacity) break;
      // A scan result may arrive before its manufacturer-data scan response.
      // Wait for the advertised stable ID instead of using a temporary MAC.
      if (!_endpointPattern.hasMatch(peer.id) ||
          _endpointId.compareTo(peer.id) >= 0 ||
          now.difference(peer.lastSeen) > const Duration(seconds: 25) ||
          connected.contains(peer.id) ||
          _cooldown.containsKey(peer.id) ||
          !_connecting.add(peer.id)) {
        continue;
      }
      unawaited(_connect(service, peer));
    }
  }

  void _deferPeer(String peer) {
    _cooldown[peer] = DateTime.now().add(
      _peerCooldown + Duration(seconds: _random.nextInt(15)),
    );
  }

  Future<void> _connect(NearbyService service, Peer peer) async {
    try {
      final accepted = await service.requestConnection(
        peer,
        preSharedKey: _key,
        timeout: const Duration(seconds: 20),
      );
      if (!accepted && _service == service) {
        _deferPeer(peer.id);
      }
    } catch (error) {
      if (_service == service) {
        _deferPeer(peer.id);
      }
      log('Peer ${peer.id}: $error');
    } finally {
      if (_service == service) {
        _connecting.remove(peer.id);
        changed();
        _discover(service, service.discoveredPeers);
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
    if (await UniversalBle.isScanning()) {
      _discover(service, service.discoveredPeers);
      return;
    }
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
    _deferPeer(peer);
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

  /// Serialize payload and receipt writes for each peer independently. A slow
  /// phone cannot hold the send queue of any other connected phone.
  Future<void> _send(NearbyService service, String peer, Uint8List bytes) {
    final generation = _sessionGeneration[peer];
    final previous = _sendQueues[peer] ?? Future.value();
    final next = previous.then((_) async {
      if (_service != service ||
          _sessionGeneration[peer] != generation ||
          !service.connectedPeers.any((connected) => connected.id == peer)) {
        throw StateError('Peer disconnected before transfer');
      }
      await service.sendBytes(peer, bytes);
    });
    _sendQueues[peer] = next.then((_) {}, onError: (Object _) {});
    return next;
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
        await _send(service, peer, frame.encode());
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
        await _send(service, peer, receipt.encode());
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
    _sendQueues.clear();
    _sessionGeneration.clear();
    _key = null;
    _phase(LinkPhase.off);
  }
}
