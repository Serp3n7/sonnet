import 'dart:convert';

import 'package:flutter/painting.dart';

/// A community device profile (docs/PROFILE_FORMAT.md). Dart validates and displays profiles;
/// the native DeviceClient runs them.
class DeviceProfile {
  DeviceProfile._(this.json, this.raw, {required this.builtIn});

  final Map<String, dynamic> json;
  final String raw;
  final bool builtIn;

  static const appModes = ['off', 'adaptive', 'transparency', 'deepAnc'];
  static const statuses = ['unverified', 'community-tested', 'verified'];
  static const batterySlots = ['left', 'right', 'case', 'single'];

  String get id => json['id'] as String;
  String get brand => (json['brand'] as String?) ?? '';
  String get name => json['name'] as String;
  String get displayName => brand.isEmpty ? name : '$brand $name';
  String get status => json['status'] as String;
  List<String> get matchNames =>
      List<String>.from((json['match'] as Map)['names'] as List);
  String get transportType => (json['transport'] as Map)['type'] as String;
  String get codecType => (json['codec'] as Map)['type'] as String;
  bool get hasBattery => json['battery'] is Map;
  bool get hasAnc => json['anc'] is Map;
  List<String> get contributors =>
      List<String>.from((json['contributors'] as List?) ?? const []);
  String? get notes => json['notes'] as String?;

  /// App modes this model supports; buttons for the others are disabled.
  /// Battery slots this model reports, from its ids/offsets map.
  Set<String> get batteryMap {
    if (!hasBattery) return const {};
    final b = json['battery'] as Map;
    final m = b[b['format'] == 'offsets' ? 'offsets' : 'ids'];
    return m is Map ? Set<String>.from(m.keys) : const {};
  }

  /// Headphones (one "single" battery) instead of two earbuds and a case.
  bool get isSingle =>
      batteryMap.contains('single') &&
      !batteryMap.contains('left') &&
      !batteryMap.contains('right');

  /// Product image for a battery slot: a bundled asset under assets/profiles/ or a data: URI.
  ImageProvider? imageFor(String slot) {
    final ref = (json['images'] as Map?)?[slot];
    if (ref is! String || ref.isEmpty) return null;
    if (ref.startsWith('data:')) {
      try {
        return MemoryImage(base64Decode(ref.substring(ref.indexOf(',') + 1)));
      } on FormatException {
        return null;
      }
    }
    return AssetImage('assets/profiles/$ref');
  }

  bool get hasImages => batterySlots.any((s) => imageFor(s) != null);

  Set<String> get ancModes => hasAnc
      ? Set<String>.from(((json['anc'] as Map)['modes'] as Map).keys)
      : const {};

  String get transportLabel => switch (transportType) {
    'rfcomm' => 'Classic Bluetooth (RFCOMM)',
    'ble' => 'Bluetooth LE (GATT)',
    _ => transportType,
  };

  String get codecLabel => switch (codecType) {
    'gaia_v3' => 'Qualcomm GAIA v3',
    'raw' => 'Raw bytes',
    _ => codecType,
  };

  String get statusLabel => switch (status) {
    'verified' => 'Verified',
    'community-tested' => 'Community tested',
    _ => 'Unverified',
  };

  bool matches(String btName) {
    final n = btName.toLowerCase();
    return matchNames.any(
      (m) => m.trim().isNotEmpty && n.contains(m.toLowerCase()),
    );
  }

  String pretty() => const JsonEncoder.withIndent('  ').convert(json);

  /// Parses and validates; throws [ProfileError] listing every problem found.
  static DeviceProfile parse(String raw, {bool builtIn = false}) {
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException catch (e) {
      throw ProfileError(['Not valid JSON: ${e.message}']);
    }
    if (decoded is! Map<String, dynamic>) {
      throw ProfileError(['The profile must be a JSON object']);
    }
    final errors = validate(decoded);
    if (errors.isNotEmpty) throw ProfileError(errors);
    return DeviceProfile._(decoded, raw, builtIn: builtIn);
  }

  static final _uuid = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );
  static final _hex = RegExp(r'^([0-9a-fA-F]{2}|\{mode\}|\{ids\}|\s)*$');
  static final _imageAsset = RegExp(
    r'^[a-z0-9][a-z0-9/_.-]*\.(png|webp|jpg|jpeg)$',
  );
  static final _imageData = RegExp(
    r'^data:image/(png|webp|jpeg);base64,[A-Za-z0-9+/=\s]+$',
  );
  static final _id = RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$');

  static List<String> validate(Map<String, dynamic> j) {
    final e = <String>[];
    void need(bool ok, String msg) {
      if (!ok) e.add(msg);
    }

    need(j['schema'] == 1, 'schema must be 1');
    need(
      j['id'] is String && _id.hasMatch(j['id'] as String),
      'id must be lowercase words joined by dashes, like brand-model',
    );
    need(
      j['name'] is String && (j['name'] as String).isNotEmpty,
      'name is required',
    );
    need(
      statuses.contains(j['status']),
      'status must be one of ${statuses.join(', ')}',
    );
    final names = (j['match'] is Map) ? (j['match'] as Map)['names'] : null;
    need(
      names is List &&
          names.isNotEmpty &&
          names.every((n) => n is String && n.trim().isNotEmpty),
      'match.names needs at least one Bluetooth name fragment',
    );

    final t = j['transport'];
    if (t is! Map) {
      e.add('transport is required');
    } else if (t['type'] == 'rfcomm') {
      need(
        t['uuid'] is String && _uuid.hasMatch(t['uuid'] as String),
        'transport.uuid must be a UUID',
      );
    } else if (t['type'] == 'ble') {
      for (final k in ['service', 'write', 'notify']) {
        need(
          t[k] is String && _uuid.hasMatch(t[k] as String),
          'transport.$k must be a UUID',
        );
      }
    } else {
      e.add('transport.type must be rfcomm or ble');
    }

    final codec = (j['codec'] is Map) ? (j['codec'] as Map)['type'] : null;
    need(
      codec == 'gaia_v3' || codec == 'raw',
      'codec.type must be gaia_v3 or raw',
    );

    void command(Object? c, String where) {
      if (c is! Map) return e.add('$where is required');
      if (codec == 'raw') {
        need(
          c['hex'] is String && _hex.hasMatch(c['hex'] as String),
          '$where.hex must be hex bytes',
        );
      } else {
        need(
          c['feature'] is int && c['command'] is int,
          '$where needs feature and command numbers',
        );
        need(
          c['payload'] == null ||
              (c['payload'] is String && _hex.hasMatch(c['payload'] as String)),
          '$where.payload must be hex bytes',
        );
      }
    }

    void report(Object? r, String where) {
      if (r is! Map) return e.add('$where is required');
      if (codec == 'raw') {
        need(
          r['prefix'] is String && _hex.hasMatch(r['prefix'] as String),
          '$where.prefix must be hex bytes',
        );
      } else {
        need(
          r['feature'] is int && r['command'] is int,
          '$where needs feature and command numbers',
        );
      }
    }

    final b = j['battery'];
    if (b != null) {
      if (b is! Map) {
        e.add('battery must be an object');
      } else {
        command(b['request'], 'battery.request');
        report(b['report'], 'battery.report');
        final f = b['format'];
        need(
          f == 'id_level_pairs' || f == 'offsets',
          'battery.format must be id_level_pairs or offsets',
        );
        final map = b[f == 'offsets' ? 'offsets' : 'ids'];
        need(
          map is Map &&
              map.isNotEmpty &&
              map.keys.every(batterySlots.contains) &&
              map.values.every((v) => v is int && v >= 0 && v < 256),
          'battery.${f == 'offsets' ? 'offsets' : 'ids'} must map ${batterySlots.join('/')} to byte values',
        );
        final d = b['discover'];
        if (d != null) {
          if (d is! Map) {
            e.add('battery.discover must be an object');
          } else {
            command(d['request'], 'battery.discover.request');
            report(d['report'], 'battery.discover.report');
          }
        }
        final req = b['request'];
        final usesIds =
            req is Map &&
            '${req['payload'] ?? req['hex'] ?? ''}'.contains('{ids}');
        need(
          !usesIds || d != null,
          'battery.request uses {ids}, which needs battery.discover',
        );
      }
    }

    final images = j['images'];
    if (images != null) {
      if (images is! Map) {
        e.add('images must be an object');
      } else {
        for (final entry in images.entries) {
          need(
            batterySlots.contains(entry.key),
            'images keys must be ${batterySlots.join('/')}',
          );
          final v = entry.value;
          need(
            v is String && (_imageAsset.hasMatch(v) || _imageData.hasMatch(v)),
            'images.${entry.key} must be a file under assets/profiles/ (png, webp or jpg) or a data:image URI',
          );
        }
      }
    }

    final a = j['anc'];
    if (a != null) {
      if (a is! Map) {
        e.add('anc must be an object');
      } else {
        final modes = a['modes'];
        need(
          modes is Map &&
              modes.isNotEmpty &&
              modes.keys.every(appModes.contains) &&
              modes.values.every((v) => v is int && v >= 0 && v < 256),
          'anc.modes maps ${appModes.join('/')} to byte values',
        );
        command(a['set'], 'anc.set');
        if (a['get'] != null) command(a['get'], 'anc.get');
        final reps = a['reports'];
        if (reps is List) {
          for (var i = 0; i < reps.length; i++) {
            report(reps[i], 'anc.reports[$i]');
          }
        }
      }
    }
    return e;
  }

  /// Starter profile for a paired device, prefilled from what Android knows about it.
  static String template({
    required String btName,
    required List<String> uuids,
  }) {
    const gaia = '00001107-d102-11e1-9b23-00025b00a5a5';
    final hasGaia = uuids.map((u) => u.toLowerCase()).contains(gaia);
    final slug = btName
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-|-$'), '');
    final Map<String, dynamic> j = {
      'schema': 1,
      'id': slug.isEmpty ? 'my-earbuds' : slug,
      'brand': '',
      'name': btName,
      'status': 'unverified',
      'match': {
        'names': [btName.toLowerCase()],
      },
      'transport': hasGaia
          ? {'type': 'rfcomm', 'uuid': gaia.toUpperCase()}
          : {
              'type': 'ble',
              'service': '00000000-0000-0000-0000-000000000000',
              'write': '00000000-0000-0000-0000-000000000000',
              'notify': '00000000-0000-0000-0000-000000000000',
            },
      'codec': hasGaia
          ? {'type': 'gaia_v3', 'vendor': 29, 'version': 1}
          : {'type': 'raw'},
      'battery': hasGaia
          ? {
              'discover': {
                'request': {'feature': 13, 'command': 0},
                'report': {'feature': 13, 'command': 0},
              },
              'request': {'feature': 13, 'command': 1, 'payload': '{ids}'},
              'report': {'feature': 13, 'command': 1},
              'format': 'id_level_pairs',
              'ids': {'left': 1, 'right': 2, 'case': 3},
            }
          : {
              'request': {'hex': '00'},
              'report': {'prefix': '00', 'offset': 0},
              'format': 'offsets',
              'offsets': {'left': 1, 'right': 2, 'case': 3},
            },
      'anc': hasGaia
          ? {
              'modes': {'off': 0, 'transparency': 2, 'deepAnc': 1},
              'set': {'feature': 33, 'command': 4, 'payload': '{mode}'},
              'get': {'feature': 33, 'command': 3},
              'reports': [
                {'feature': 33, 'command': 3, 'type': 'response', 'offset': 0},
              ],
            }
          : {
              'modes': {'off': 0, 'transparency': 2, 'deepAnc': 1},
              'set': {'hex': '00{mode}'},
            },
      'contributors': ['your-github-handle'],
      'notes': hasGaia
          ? 'Advertises Qualcomm GAIA. Battery and ANC commands are guesses based on the Moondrop profile and need a capture to confirm.'
          : 'Fill in the BLE service, characteristics and commands from an HCI snoop capture. Remove UUIDs that are 0000….',
      'advertisedUuids': uuids,
    };
    return const JsonEncoder.withIndent('  ').convert(j);
  }
}

class ProfileError implements Exception {
  ProfileError(this.errors);
  final List<String> errors;
  @override
  String toString() => errors.join('\n');
}
