import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';

enum AncMode {
  off('Off'),
  adaptive('Adaptive'),
  transparency('Transparency'),
  deepAnc('Deep ANC');

  const AncMode(this.label);
  final String label;
}

/// Single source of truth for the earbuds.
///
/// State is stored through home_widget (Android SharedPreferences), so the native
/// home screen widget and the popup read exactly what the app shows.
/// Real hardware goes through the native GAIA client over [_channel]; demo mode is pure Dart.
class DeviceController extends ChangeNotifier {
  static const _channel = MethodChannel('tws/companion');
  static const _events = EventChannel('tws/companion/events');
  static const widgetProvider = 'BatteryAncWidget';

  bool demo = false;
  bool connected = false;
  String? deviceName;
  int? left, right, box, single;
  AncMode anc = AncMode.adaptive;
  String scanStatus = '';
  bool scanning = false;

  /// Community profile in use for the connected earbuds (null in demo mode or when disconnected).
  String? profileId;

  StreamSubscription<dynamic>? _sub;

  bool get hasDevice => demo || connected;

  Future<void> load() async {
    // Demo mode only exists in debug builds; release always talks to real earbuds.
    demo =
        kDebugMode &&
        (await HomeWidget.getWidgetData<bool>('demo', defaultValue: false) ??
            false);
    final ancName = await HomeWidget.getWidgetData<String>(
      'anc',
      defaultValue: 'adaptive',
    );
    anc = AncMode.values.firstWhere(
      (m) => m.name == ancName,
      orElse: () => AncMode.adaptive,
    );
    if (demo) {
      _applyDemoBattery();
    } else {
      // The background service may have connected while the app was closed.
      int? level(int? v) => v == null || v < 0 ? null : v;
      connected = await HomeWidget.getWidgetData<bool>('connected') ?? false;
      profileId = connected
          ? await HomeWidget.getWidgetData<String>('profile')
          : null;
      deviceName = connected
          ? await HomeWidget.getWidgetData<String>('name')
          : null;
      left = level(await HomeWidget.getWidgetData<int>('left'));
      right = level(await HomeWidget.getWidgetData<int>('right'));
      box = level(await HomeWidget.getWidgetData<int>('case'));
      single = level(await HomeWidget.getWidgetData<int>('single'));
    }
    _sub ??= _events.receiveBroadcastStream().listen(_onEvent, onError: (_) {});
    notifyListeners();
  }

  void _applyDemoBattery() {
    left = 82;
    right = 76;
    box = 91;
    deviceName = 'Demo earbuds';
  }

  void _onEvent(dynamic e) {
    if (e is! Map) return;
    switch (e['type']) {
      case 'scan':
        scanStatus = e['status'] as String? ?? '';
        scanning = e['active'] == true;
      case 'connection':
        connected = e['connected'] == true;
        deviceName = e['name'] as String?;
        profileId = connected ? e['profile'] as String? : null;
        if (!connected && !demo) left = right = box = single = null;
      case 'battery':
        if (demo) return;
        left = e['left'] as int?;
        right = e['right'] as int?;
        box = e['case'] as int?;
        single = e['single'] as int?;
      case 'anc':
        if (demo) return;
        final i = e['mode'] as int?;
        if (i != null && i >= 0 && i < AncMode.values.length) {
          anc = AncMode.values[i];
        }
    }
    notifyListeners();
    _syncWidget();
  }

  Future<void> setDemo(bool on) async {
    if (!kDebugMode) return;
    demo = on;
    if (on) {
      _applyDemoBattery();
    } else {
      left = right = box = single = null;
      deviceName = null;
    }
    notifyListeners();
    await _syncWidget();
  }

  /// Returns false when there is nothing to control yet.
  Future<bool> setAnc(AncMode mode) async {
    if (!hasDevice) return false;
    anc = mode;
    notifyListeners();
    if (!demo) {
      try {
        await _channel.invokeMethod('setAnc', {'mode': mode.index});
      } on PlatformException catch (e) {
        debugPrint('setAnc failed: $e');
      }
    }
    await _syncWidget();
    return true;
  }

  Future<void> startScan() async {
    try {
      await _channel.invokeMethod('startScan');
    } on PlatformException catch (e) {
      scanStatus = e.message ?? 'Scan failed';
      notifyListeners();
    }
  }

  /// Shows the connect popup now through the same native path a real connection uses.
  /// Returns a short status for the Settings footer.
  Future<String> previewPopup() async {
    await _syncWidget();
    try {
      final r = await _channel.invokeMethod<String>('previewPopup');
      return switch (r) {
        'overlay' => 'Popup shown over other apps',
        'notification' =>
          'Display over other apps is off, so a notification was shown instead',
        _ => 'Popup requested',
      };
    } on PlatformException catch (e) {
      return 'Popup failed: ${e.message}';
    }
  }

  /// Asks the launcher to place the battery widget; false if the launcher can't pin widgets.
  /// Android API level, used to pick defaults for older phones.
  Future<int?> sdkInt() => _channel.invokeMethod<int>('sdkInt');

  /// [anc] true pins the noise-control widget, false the battery widget.
  Future<bool> requestPinWidget({bool anc = false}) async =>
      await _channel.invokeMethod<bool>('requestPinWidget', {
        'kind': anc ? 'anc' : 'battery',
      }) ??
      false;

  Future<void> requestOverlayPermission() =>
      _channel.invokeMethod('requestOverlayPermission');
  Future<bool> hasOverlayPermission() async =>
      await _channel.invokeMethod<bool>('hasOverlayPermission') ?? false;

  Future<void> _syncWidget() async {
    await Future.wait([
      HomeWidget.saveWidgetData<bool>('demo', demo),
      HomeWidget.saveWidgetData<bool>('connected', connected),
      HomeWidget.saveWidgetData<String>('name', deviceName),
      HomeWidget.saveWidgetData<int>('left', left ?? -1),
      HomeWidget.saveWidgetData<int>('right', right ?? -1),
      HomeWidget.saveWidgetData<int>('case', box ?? -1),
      HomeWidget.saveWidgetData<int>('single', single ?? -1),
      HomeWidget.saveWidgetData<String>('anc', anc.name),
    ]);
    await HomeWidget.updateWidget(androidName: widgetProvider);
    await HomeWidget.updateWidget(androidName: 'AncWidget');
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
