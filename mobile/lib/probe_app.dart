import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nearby/nearby.dart';
import 'package:universal_ble/universal_ble.dart';

import 'probe_packet.dart';

void main() => runApp(const RescueLinkProbeApp());

class RescueLinkProbeApp extends StatelessWidget {
  const RescueLinkProbeApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'RescueLink transport test',
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xff18765f),
        brightness: Brightness.dark,
      ),
      useMaterial3: true,
    ),
    home: const TransportProbeScreen(),
  );
}

class TransportProbeScreen extends StatefulWidget {
  const TransportProbeScreen({super.key});

  @override
  State<TransportProbeScreen> createState() => _TransportProbeScreenState();
}

class _TransportProbeScreenState extends State<TransportProbeScreen> {
  static const _serviceId = 'rescue-test';

  final _code = TextEditingController();
  final _service = NearbyService(
    localDisplayName: 'RescueLink ${Platform.operatingSystem}',
  );
  final _subscriptions = <StreamSubscription<dynamic>>[];
  final _events = <String>[];
  final _pending = <String, String>{};
  final _received = <String>{};
  List<Peer> _discovered = [];
  DiscoveryStrategy _strategy = DiscoveryStrategy.bleOnly;
  bool _busy = false;
  bool _active = false;
  int _confirmed = 0;
  int _sequence = 0;
  String? _sessionCode;

  @override
  void initState() {
    super.initState();
    _subscriptions.addAll([
      _service.discoveredPeersStream.listen((peers) {
        if (!mounted) return;
        final previousIds = _discovered.map((peer) => peer.id).toSet();
        setState(() => _discovered = peers);
        for (final peer in peers) {
          if (!previousIds.contains(peer.id)) {
            _log(
              'Discovered ${peer.displayName} [${peer.id}] via ${peer.discoveredVia.name}',
            );
          }
        }
      }, onError: (Object error) => _log('Discovery error: $error')),
      _service.peerStateStream.listen((event) {
        _log('Peer ${event.peer.id}: ${event.state.name}');
      }, onError: (Object error) => _log('Connection error: $error')),
      _service.payloadReceivedStream.listen((payload) {
        unawaited(_receive(payload));
      }, onError: (Object error) => _log('Receive error: $error')),
      UniversalBle.availabilityStream.listen((state) {
        _log('Bluetooth: ${state.name}');
      }, onError: (Object error) => _log('Bluetooth error: $error')),
    ]);
    _events.add(
      '${Platform.operatingSystem} ${Platform.operatingSystemVersion}',
    );
  }

  void _log(String message) {
    if (!mounted) return;
    final time = DateTime.now().toLocal().toIso8601String().substring(11, 19);
    setState(() {
      _events.insert(0, '$time  $message');
      if (_events.length > 150) _events.removeLast();
    });
  }

  Future<void> _run(String operation, Future<void> Function() action) async {
    if (_busy || !mounted) return;
    setState(() => _busy = true);
    _log('$operation…');
    try {
      await action();
    } catch (error) {
      _log('$operation failed: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _start({required bool advertise}) => _run(
    advertise ? 'Start receiver' : 'Start discovery',
    () async {
      final code = _code.text.trim();
      if (code.length < 12) {
        throw StateError(
          'Enter the same test passphrase (12+ characters) on both phones.',
        );
      }
      if (_strategy != DiscoveryStrategy.networkOnly) {
        await UniversalBle.requestPermissions();
        _log('Bluetooth permissions granted');
      }
      _sessionCode = code;
      if (advertise) {
        await _service.startAdvertising(
          options: AdvertisingOptions(
            serviceId: _serviceId,
            strategy: _strategy,
            securityMode: SecurityMode.preSharedKey,
            preSharedKey: code,
          ),
        );
      } else {
        await _service.startDiscovery(
          options: DiscoveryOptions(serviceId: _serviceId, strategy: _strategy),
        );
      }
      if (mounted) setState(() => _active = true);
      _log(
        advertise
            ? 'Advertising via ${_strategy.name}'
            : 'Scanning via ${_strategy.name}',
      );
    },
  );

  Future<void> _connect(Peer peer) => _run('Connect to ${peer.id}', () async {
    final connected = await _service.requestConnection(
      peer,
      preSharedKey: _sessionCode,
    );
    _log(
      connected
          ? 'Authenticated connection established'
          : 'Connection rejected or timed out',
    );
  });

  Future<void> _stop() => _run('Stop nearby', () async {
    await Future.wait([
      _service.stopDiscovery(),
      _service.stopAdvertising(),
      _service.disconnectAll(),
    ]);
    if (mounted) {
      setState(() {
        _active = false;
        _discovered = [];
        _sessionCode = null;
      });
    }
    _log('Nearby stopped');
  });

  Future<void> _send(
    Peer peer, {
    String? retryId,
  }) => _run('Send test', () async {
    final id =
        retryId ??
        '${_service.localPeerId}-${DateTime.now().millisecondsSinceEpoch}-${_sequence++}';
    // Keep a probe pending until the exact peer returns its application receipt.
    _pending[id] = peer.id;
    await _service.sendBytes(peer.id, ProbePacket(ProbeKind.ping, id).encode());
    _log('Sent $id; waiting for receipt from ${peer.id}');
  });

  Future<void> _receive(NearbyPayload payload) async {
    final bytes = payload.bytes;
    final peerId = payload.peerId;
    if (payload.type != PayloadType.bytes || bytes == null || peerId == null) {
      _log('Ignored non-test payload');
      return;
    }
    try {
      final packet = ProbePacket.decode(bytes);
      if (packet.kind == ProbeKind.ping) {
        final first = _received.add('$peerId/${packet.id}');
        _log(
          '${first ? 'Received' : 'Received duplicate'} ${packet.id} from $peerId',
        );
        await _service.sendBytes(
          peerId,
          ProbePacket(ProbeKind.receipt, packet.id).encode(),
        );
        _log('Returned receipt for ${packet.id}');
      } else if (_pending[packet.id] == peerId) {
        if (!mounted) return;
        setState(() {
          _pending.remove(packet.id);
          _confirmed++;
        });
        _log('ROUND TRIP OK: ${packet.id}');
      } else {
        _log('Ignored unmatched or duplicate receipt from $peerId');
      }
    } catch (error) {
      _log('Packet or receipt failed: $error');
    }
  }

  @override
  void dispose() {
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    unawaited(_service.dispose());
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final peers = _service.connectedPeers;
    final connectedIds = peers.map((peer) => peer.id).toSet();
    return Scaffold(
      appBar: AppBar(title: const Text('RescueLink · Offline test')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              'Transport prototype',
              style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            const Text(
              'Synthetic test messages only. Keep both apps open, turn off mobile data and disconnect internet Wi-Fi. Leave Bluetooth on.',
            ),
            const SizedBox(height: 20),
            Text('Device ${_service.localPeerId}\n${Platform.operatingSystem}'),
            const SizedBox(height: 12),
            TextField(
              controller: _code,
              enabled: !_active && !_busy,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(
                labelText: 'Shared test passphrase',
                helperText: 'Enter the same 12+ characters on both phones.',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<DiscoveryStrategy>(
              initialValue: _strategy,
              decoration: const InputDecoration(
                labelText: 'Transport',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(
                  value: DiscoveryStrategy.bleOnly,
                  child: Text('Bluetooth LE only'),
                ),
                DropdownMenuItem(
                  value: DiscoveryStrategy.hybrid,
                  child: Text('Bluetooth LE + local Wi-Fi'),
                ),
                DropdownMenuItem(
                  value: DiscoveryStrategy.networkOnly,
                  child: Text('Local Wi-Fi only'),
                ),
              ],
              onChanged: _active || _busy
                  ? null
                  : (value) => setState(() => _strategy = value!),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _busy || _active
                  ? null
                  : () => _start(advertise: true),
              child: const Text('Start receiver'),
            ),
            OutlinedButton(
              onPressed: _busy || _active
                  ? null
                  : () => _start(advertise: false),
              child: const Text('Find receiver'),
            ),
            OutlinedButton(
              onPressed: _busy || !_active ? null : _stop,
              child: const Text('Stop and disconnect'),
            ),
            if (_busy) const LinearProgressIndicator(),
            const SizedBox(height: 20),
            Text(
              '${peers.length} connected · $_confirmed confirmed · ${_pending.length} pending',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            for (final peer in _discovered.where(
              (peer) => !connectedIds.contains(peer.id),
            ))
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(peer.displayName),
                subtitle: Text('${peer.id} · ${peer.discoveredVia.name}'),
                trailing: FilledButton.tonal(
                  onPressed: _busy ? null : () => _connect(peer),
                  child: const Text('Connect'),
                ),
              ),
            for (final peer in peers) ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(peer.displayName),
                subtitle: Text('${peer.id} · connected'),
                trailing: FilledButton(
                  onPressed: _busy ? null : () => _send(peer),
                  child: const Text('Send test'),
                ),
              ),
              for (final entry in _pending.entries.where(
                (entry) => entry.value == peer.id,
              ))
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => _send(peer, retryId: entry.key),
                  child: Text('Retry ${entry.key}', softWrap: true),
                ),
            ],
            const Divider(height: 32),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Connection log',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                TextButton(
                  onPressed: () async {
                    await Clipboard.setData(
                      ClipboardData(text: _events.reversed.join('\n')),
                    );
                    _log('Log copied');
                  },
                  child: const Text('Copy log'),
                ),
              ],
            ),
            for (final event in _events)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: SelectableText(
                  event,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
