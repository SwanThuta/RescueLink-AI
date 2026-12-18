import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:geolocator_android/geolocator_android.dart';
import 'package:nearby/nearby.dart';
import 'package:universal_ble/universal_ble.dart';

import 'relay_engine.dart';
import 'relay_link.dart';
import 'relay_protocol.dart';
import 'relay_service.dart';
import 'relay_store.dart';

class AppController extends ChangeNotifier with WidgetsBindingObserver {
  AppController._(this.store, this.identity, this._secure) {
    engine = RelayEngine(store, identity);
  }

  final RelayStore store;
  final RelayIdentity identity;
  final FlutterSecureStorage _secure;
  late final RelayEngine engine;
  LinkPhase phase = LinkPhase.off;
  int connectedCount = 0;
  bool serviceRunning = false;
  final _location = GeolocatorAndroid();
  String language = 'my';
  String? networkCode;
  PublicIdentity? team;
  bool relayEnabled = true;
  bool lowPower = true;
  DiscoveryStrategy strategy = DiscoveryStrategy.bleOnly;
  List<Incident> incidents = [];
  LocationFix? fix;
  int queued = 0;
  bool locating = false;
  bool busy = false;
  final _updatingIncidents = <String>{};
  bool isUpdatingIncident(String id) => _updatingIncidents.contains(id);
  bool locationDenied = false;
  bool locationFailed = false;
  bool _foreground = true;
  bool _disposed = false;
  Future<void> _radioWork = Future.value();
  final events = <String>[];

  static Future<AppController> open() async {
    const secure = FlutterSecureStorage();
    var seedData = await secure.read(key: 'rescuelink-identity-v1');
    if (seedData == null) {
      seedData = jsonEncode({
        's': base64Encode(randomBytes(32)),
        'x': base64Encode(randomBytes(32)),
      });
      await secure.write(key: 'rescuelink-identity-v1', value: seedData);
    }
    final seeds = jsonDecode(seedData) as Map<String, dynamic>;
    final identity = await RelayIdentity.fromSeeds(
      base64Decode(seeds['s'] as String),
      base64Decode(seeds['x'] as String),
    );
    final store = await RelayStore.open();
    final controller = AppController._(store, identity, secure);
    controller.language = await store.setting('language') == 'en' ? 'en' : 'my';
    controller.networkCode = await secure.read(key: 'rescuelink-network-v1');
    controller.relayEnabled = await store.setting('relay') != 'off';
    controller.lowPower = await store.setting('low_power') != 'off';
    controller.strategy = await store.setting('strategy') == 'hybrid'
        ? DiscoveryStrategy.hybrid
        : DiscoveryStrategy.bleOnly;
    final teamCode = await store.setting('team');
    if (teamCode != null) {
      controller.team = PublicIdentity.fromTeamCode(teamCode);
      try {
        await controller.engine.assignPending(controller.team!);
      } catch (error) {
        controller._log('Saved requests waiting for assignment: $error');
      }
    }
    await controller._reload();
    FlutterForegroundTask.addTaskDataCallback(controller._receiveServiceData);
    WidgetsBinding.instance.addObserver(controller);
    unawaited(controller._loadCachedLocation());
    unawaited(controller._reconfigureRadio());
    return controller;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _log(String message) {
    if (_disposed) return;
    events.insert(
      0,
      '${DateTime.now().toLocal().toIso8601String().substring(11, 19)} $message',
    );
    if (events.length > 100) events.removeLast();
    _notify();
  }

  Future<void> _reload() async {
    if (_disposed) return;
    incidents = await store.incidents();
    queued = await store.activeEnvelopeCount(
      DateTime.now().millisecondsSinceEpoch,
    );
    _notify();
  }

  Future<void> setLanguage(String value) async {
    language = value == 'en' ? 'en' : 'my';
    await store.setSetting('language', language);
    _notify();
    if (serviceRunning) FlutterForegroundTask.sendDataToTask('configure');
  }

  Future<void> configureNetwork(String value) async {
    final code = value.trim();
    if (code.length < 12 || code.length > 128) {
      throw const FormatException('Test network key');
    }
    await _secure.write(key: 'rescuelink-network-v1', value: code);
    networkCode = code;
    relayEnabled = true;
    await store.setSetting('relay', 'on');
    _notify();
    await _reconfigureRadio();
  }

  Future<void> setTeam(String code) async {
    final selected = PublicIdentity.fromTeamCode(code);
    await store.setSetting('team', selected.teamCode);
    team = selected;
    try {
      await engine.assignPending(selected);
    } catch (error) {
      _log('Request kept pending: $error');
    }
    await _reload();
    FlutterForegroundTask.sendDataToTask('flush');
  }

  Future<void> setRelay(bool enabled) async {
    relayEnabled = enabled;
    await store.setSetting('relay', enabled ? 'on' : 'off');
    _notify();
    await _reconfigureRadio();
  }

  Future<void> setLowPower(bool enabled) async {
    lowPower = enabled;
    await store.setSetting('low_power', enabled ? 'on' : 'off');
    _notify();
    await _reconfigureRadio();
  }

  Future<void> setStrategy(DiscoveryStrategy value) async {
    strategy = value;
    await store.setSetting('strategy', value.name);
    _notify();
    await _reconfigureRadio();
  }

  Future<void> _reconfigureRadio() {
    _radioWork = _radioWork
        .then((_) async {
          if (_disposed) return;
          relayEnabled = await store.setting('relay') != 'off';
          serviceRunning = await FlutterForegroundTask.isRunningService;
          if (!relayEnabled || networkCode == null) {
            if (serviceRunning) {
              final result = await FlutterForegroundTask.stopService();
              if (result is ServiceRequestFailure) throw result.error;
            }
            serviceRunning = false;
            phase = LinkPhase.off;
            connectedCount = 0;
          } else if (serviceRunning) {
            FlutterForegroundTask.sendDataToTask('configure');
          } else if (_foreground) {
            await _startService();
          }
          _notify();
        })
        .catchError((Object error) {
          phase = LinkPhase.error;
          _log('Radio: $error');
        });
    return _radioWork;
  }

  Future<void> _startService() async {
    if (!await UniversalBle.hasPermissions()) {
      await UniversalBle.requestPermissions();
    }
    if (!await UniversalBle.hasPermissions()) {
      throw StateError('Nearby permission denied');
    }
    if (await FlutterForegroundTask.checkNotificationPermission() ==
        NotificationPermission.denied) {
      await FlutterForegroundTask.requestNotificationPermission();
    }
    if (!_foreground || !relayEnabled || _disposed) return;
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'rescuelink_relay_v1',
        channelName: 'RescueLink offline relay',
        channelDescription: 'Keeps SOS relay available when the screen is off',
        onlyAlertOnce: true,
      ),
      iosNotificationOptions: const IOSNotificationOptions(
        showNotification: false,
      ),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.repeat(60000),
        autoRunOnBoot: false,
        autoRunOnMyPackageReplaced: false,
        allowAutoRestart: true,
        allowWakeLock: false,
        allowWifiLock: false,
        stopWithTask: false,
      ),
    );
    phase = LinkPhase.searching;
    final result = await FlutterForegroundTask.startService(
      serviceId: 701,
      serviceTypes: [ForegroundServiceTypes.connectedDevice],
      notificationTitle: 'RescueLink',
      notificationText: language == 'my'
          ? 'အနီးအနား SOS ဆင့်ပို့ခြင်း ဖွင့်ထားသည်'
          : 'Offline SOS relay enabled',
      notificationButtons: [
        NotificationButton(
          id: 'stop',
          text: language == 'my' ? 'ရပ်ရန်' : 'Stop relay',
        ),
      ],
      callback: relayServiceEntryPoint,
    );
    if (result is ServiceRequestFailure) throw result.error;
    serviceRunning = true;
  }

  void _receiveServiceData(Object data) {
    if (_disposed || data is! Map) return;
    final phaseName = data['phase'];
    for (final value in LinkPhase.values) {
      if (value.name == phaseName) phase = value;
    }
    connectedCount = data['connected'] as int? ?? 0;
    relayEnabled = data['enabled'] as bool? ?? relayEnabled;
    if (!relayEnabled) serviceRunning = false;
    final log = data['events'];
    if (log is List) {
      events.clear();
      events.addAll(log.whereType<String>());
    }
    if (data['saved'] == true) unawaited(_reload());
    _notify();
  }

  void searchNow() {
    if (serviceRunning) {
      FlutterForegroundTask.sendDataToTask('search');
    } else if (networkCode != null && relayEnabled) {
      unawaited(_reconfigureRadio());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) return;
    final foreground = state == AppLifecycleState.resumed;
    if (foreground != _foreground) {
      _foreground = foreground;
      if (foreground) {
        unawaited(_refreshService());
      }
    }
  }

  Future<void> _refreshService() async {
    relayEnabled = await store.setting('relay') != 'off';
    await _reload();
    serviceRunning = await FlutterForegroundTask.isRunningService;
    if (serviceRunning) {
      FlutterForegroundTask.sendDataToTask('snapshot');
    } else if (relayEnabled && networkCode != null) {
      await _reconfigureRadio();
    } else {
      phase = LinkPhase.off;
      connectedCount = 0;
      _notify();
    }
  }

  bool _allowed(LocationPermission permission) =>
      permission == LocationPermission.whileInUse ||
      permission == LocationPermission.always;

  Future<void> _cachePosition(Position position) async {
    final candidate = LocationFix(
      position.latitude,
      position.longitude,
      position.accuracy,
      position.timestamp.millisecondsSinceEpoch,
    );
    LocationFix.decode(candidate.toJson());
    if (fix == null || candidate.capturedAt >= fix!.capturedAt) {
      fix = candidate;
      await store.setSetting('last_location', jsonEncode(candidate.toJson()));
    }
  }

  Future<void> _loadCachedLocation() async {
    try {
      if (!_allowed(await _location.checkPermission())) {
        locationDenied = true;
        fix = null;
        return;
      }
      locationDenied = false;
      final stored = await store.setting('last_location');
      if (stored != null) fix = LocationFix.decode(jsonDecode(stored));
      final cached = await _location
          .getLastKnownPosition(forceLocationManager: true)
          .timeout(const Duration(seconds: 1), onTimeout: () => null);
      if (cached != null) await _cachePosition(cached);
    } catch (error) {
      _log('Cached GPS: $error');
    } finally {
      _notify();
    }
  }

  Future<void> updateLocation() async {
    if (locating) return;
    locating = true;
    locationFailed = false;
    _notify();
    try {
      var permission = await _location.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await _location.requestPermission();
      }
      if (!_allowed(permission)) {
        locationDenied = true;
        fix = null;
        return;
      }
      await _loadCachedLocation();
      final position = await _location.getCurrentPosition(
        locationSettings: AndroidSettings(
          forceLocationManager: true,
          accuracy: LocationAccuracy.high,
          timeLimit: const Duration(seconds: 10),
        ),
      );
      await _cachePosition(position);
    } catch (error) {
      locationFailed = true;
      _log('Location refresh: $error');
    } finally {
      locating = false;
      _notify();
    }
  }

  Future<void> sendSos() async {
    if (busy) return;
    busy = true;
    _notify();
    try {
      // Save first, using only a previously obtained location when currently
      // permitted. Never request a permission or wait for a new GPS fix here.
      LocationFix? usable;
      try {
        final permission = await _location.checkPermission().timeout(
          const Duration(milliseconds: 600),
        );
        if (_allowed(permission)) usable = fix;
      } catch (_) {
        // The SOS can still be saved.
      }
      await engine.createSos(location: usable);
      if (team != null) {
        try {
          await engine.assignPending(team!);
        } catch (error) {
          _log('SOS saved; transfer pending: $error');
        }
      }
      await _reload();
      searchNow();
      FlutterForegroundTask.sendDataToTask('flush');
    } finally {
      busy = false;
      _notify();
    }
  }

  Future<void> updateRescueStatus(String id, RescueStage stage) async {
    if (!_updatingIncidents.add(id)) return;
    _notify();
    try {
      await engine.updateRescueStatus(id, stage);
      await _reload();
      searchNow();
      FlutterForegroundTask.sendDataToTask('flush');
    } finally {
      _updatingIncidents.remove(id);
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    FlutterForegroundTask.removeTaskDataCallback(_receiveServiceData);
    unawaited(_radioWork.then((_) => store.close()));
    super.dispose();
  }
}
