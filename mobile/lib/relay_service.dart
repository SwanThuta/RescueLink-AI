import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:nearby/nearby.dart';
import 'package:universal_ble/universal_ble.dart';

import 'relay_engine.dart';
import 'relay_link.dart';
import 'relay_protocol.dart';
import 'relay_store.dart';

@pragma('vm:entry-point')
void relayServiceEntryPoint() {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterForegroundTask.setTaskHandler(RelayServiceTask());
}

/// This service owns the radio even while the Flutter activity is invisible.
/// The UI creates and reads incidents using its own SQLite connection.
class RelayServiceTask extends TaskHandler {
  final _secure = const FlutterSecureStorage();
  RelayStore? _store;
  RelayLink? _link;
  Future<void> _work = Future.value();
  StreamSubscription<AvailabilityState>? _availability;
  final _events = <String>[];
  bool _stopping = false;
  bool _enabled = true;
  DateTime? _lastAttempt;
  String? _configuration;
  String _language = 'my';

  void _publish({bool saved = false}) {
    FlutterForegroundTask.sendDataToMain({
      'phase': (_link?.phase ?? LinkPhase.off).name,
      'connected': _link?.connectedCount ?? 0,
      'enabled': _enabled,
      'saved': saved,
      'events': List<String>.of(_events),
    });
  }

  void _log(String message) {
    _events.insert(
      0,
      '${DateTime.now().toLocal().toIso8601String().substring(11, 19)} $message',
    );
    if (_events.length > 80) _events.removeLast();
    _publish();
  }

  Future<void> _serialize(Future<void> Function() task) {
    _work = _work
        .then((_) async {
          if (!_stopping) await task();
        })
        .catchError((Object error) => _log('Relay service: $error'));
    return _work;
  }

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) =>
      _serialize(() async {
        _store = await RelayStore.open();
        final raw = await _secure.read(key: 'rescuelink-identity-v1');
        if (raw == null) {
          throw StateError('Device identity unavailable; reopen RescueLink');
        }
        final seeds = jsonDecode(raw) as Map<String, dynamic>;
        final identity = await RelayIdentity.fromSeeds(
          base64Decode(seeds['s'] as String),
          base64Decode(seeds['x'] as String),
        );
        _link = RelayLink(
          RelayEngine(_store!, identity),
          changed: _publish,
          saved: () => _publish(saved: true),
          log: _log,
        );
        _availability = UniversalBle.availabilityStream.listen((state) {
          if (_stopping) return;
          unawaited(
            _serialize(() async {
              if (state == AvailabilityState.poweredOn) {
                await _configure(force: true);
              } else {
                await _link?.radioUnavailable(
                  'Bluetooth unavailable: ${state.name}',
                );
              }
            }),
          );
        });
        _log('Relay service started (${starter.name})');
        await _configure(force: true);
      });

  Future<void> _configure({bool force = false}) async {
    final store = _store;
    final link = _link;
    if (store == null || link == null) return;
    _enabled = await store.setting('relay') != 'off';
    final code = await _secure.read(key: 'rescuelink-network-v1');
    if (!_enabled || code == null) {
      await link.stop();
      _publish();
      unawaited(FlutterForegroundTask.stopService());
      return;
    }
    _language = await store.setting('language') == 'en' ? 'en' : 'my';
    final lowPower = await store.setting('low_power') != 'off';
    final strategy = await store.setting('strategy') == 'hybrid'
        ? DiscoveryStrategy.hybrid
        : DiscoveryStrategy.bleOnly;
    final configuration = '$code:${strategy.name}:$lowPower';
    if (!force &&
        _configuration == configuration &&
        link.running &&
        link.phase != LinkPhase.error) {
      _publish();
      return;
    }
    _lastAttempt = DateTime.now();
    await link.start(passphrase: code, strategy: strategy, lowPower: lowPower);
    _configuration = configuration;
    _publish(saved: true);
    await FlutterForegroundTask.updateService(
      notificationTitle: 'RescueLink',
      notificationText: _language == 'my'
          ? 'အနီးအနား SOS ဆင့်ပို့ခြင်း ဖွင့်ထားသည်'
          : 'Offline SOS relay enabled',
      notificationButtons: [
        NotificationButton(
          id: 'stop',
          text: _language == 'my' ? 'ရပ်ရန်' : 'Stop relay',
        ),
      ],
    );
  }

  @override
  void onRepeatEvent(DateTime timestamp) {
    final link = _link;
    if (link == null || _stopping) return;
    // The filtered scan and BLE callbacks do the work. This slow watchdog is
    // only for recovering a failed radio; no CPU or Wi-Fi wake lock is held.
    if ((!link.running || link.phase == LinkPhase.error) &&
        timestamp.difference(
              _lastAttempt ?? DateTime.fromMillisecondsSinceEpoch(0),
            ) >=
            const Duration(seconds: 60)) {
      unawaited(_serialize(() => _configure(force: true)));
    } else if (link.running) {
      unawaited(_serialize(link.checkDiscovery));
    }
  }

  @override
  void onReceiveData(Object data) {
    if (_stopping) return;
    if (data == 'configure') {
      unawaited(_serialize(() => _configure()));
    } else if (data == 'snapshot') {
      _publish(saved: true);
    } else if (data == 'flush') {
      _link?.flush();
    } else if (data == 'search') {
      final link = _link;
      if (link != null && (!link.running || link.phase == LinkPhase.error)) {
        unawaited(_serialize(() => _configure(force: true)));
      } else {
        link?.scanNow();
        if (link != null) unawaited(_serialize(link.checkDiscovery));
      }
    }
  }

  @override
  void onNotificationButtonPressed(String id) {
    if (id != 'stop') return;
    unawaited(
      _serialize(() async {
        await _store?.setSetting('relay', 'off');
        _enabled = false;
        await _link?.stop();
        _publish();
        unawaited(FlutterForegroundTask.stopService());
      }),
    );
  }

  @override
  void onNotificationPressed() => FlutterForegroundTask.launchApp('/');

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    _stopping = true;
    await _availability?.cancel();
    await _work;
    await _link?.stop();
    await _store?.close();
  }
}
