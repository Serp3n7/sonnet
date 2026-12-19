import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'device_profile.dart';

class PairedDevice {
  PairedDevice(Map<dynamic, dynamic> m)
    : name = m['name'] as String? ?? 'Unnamed device',
      type = m['type'] as String? ?? 'unknown',
      audio = m['audio'] == true,
      uuids = List<String>.from((m['uuids'] as List?) ?? const []),
      profileId = m['profile'] as String?;
  final String name, type;
  final bool audio;
  final List<String> uuids;
  final String? profileId;
}

/// Built-in profiles (assets/profiles, contributed by pull request) plus profiles the user imported.
class ProfileRepository extends ChangeNotifier {
  static const _channel = MethodChannel('tws/companion');

  List<DeviceProfile> builtIn = [];
  List<DeviceProfile> user = [];
  List<String> wanted = [];
  bool loaded = false;

  /// User profiles override built-ins with the same id, like the native side.
  List<DeviceProfile> get all {
    final byId = <String, DeviceProfile>{for (final p in builtIn) p.id: p};
    for (final p in user) {
      byId[p.id] = p;
    }
    return byId.values.toList();
  }

  /// Model previewed in demo mode: the newest profile you imported (so contributors can check
  /// their images), otherwise the first built-in one.
  DeviceProfile? get demoProfile => user.lastOrNull ?? builtIn.firstOrNull;

  DeviceProfile? byId(String? id) =>
      id == null ? null : all.where((p) => p.id == id).firstOrNull;

  Future<void> load() async {
    final index = jsonDecode(
      await rootBundle.loadString('assets/profiles/index.json'),
    ) as Map<String, dynamic>;
    final files = List<String>.from(index['profiles'] as List);
    builtIn = [
      for (final f in files)
        DeviceProfile.parse(
          await rootBundle.loadString('assets/profiles/$f'),
          builtIn: true,
        ),
    ];
    wanted = List<String>.from((index['wanted'] as List?) ?? const []);
    try {
      final r = await _channel.invokeMapMethod<String, dynamic>('listProfiles');
      user = [
        for (final raw in List<String>.from((r?['user'] as List?) ?? const []))
          ?_tryParse(raw),
      ];
    } on PlatformException {
      user = [];
    } on MissingPluginException {
      user = []; // the popup engine has no profile channel; built-in profiles still load
    }
    loaded = true;
    notifyListeners();
  }

  DeviceProfile? _tryParse(String raw) {
    try {
      return DeviceProfile.parse(raw);
    } on ProfileError {
      return null;
    }
  }

  /// Validates and saves; throws [ProfileError] with readable problems.
  Future<DeviceProfile> save(String raw) async {
    final p = DeviceProfile.parse(raw);
    try {
      await _channel.invokeMethod('saveUserProfile', {'json': raw});
    } on PlatformException catch (e) {
      throw ProfileError([e.message ?? 'The app could not save this profile']);
    }
    await load();
    return p;
  }

  Future<void> delete(String id) async {
    await _channel.invokeMethod('deleteUserProfile', {'id': id});
    await load();
  }

  /// Opens the system file picker; returns the file's text, or null if cancelled.
  Future<String?> pickFile() =>
      _channel.invokeMethod<String>('importProfileFile');

  Future<List<PairedDevice>> pairedDevices() async {
    final list =
        await _channel.invokeListMethod<dynamic>('bondedDevices') ?? const [];
    return [for (final m in list) PairedDevice(m as Map)];
  }
}
