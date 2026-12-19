import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tws_companion/profiles/device_profile.dart';

/// Every built-in profile must validate, so a pull request with a broken profile fails CI.
void main() {
  final dir = Directory('assets/profiles');
  final index = jsonDecode(File('${dir.path}/index.json').readAsStringSync()) as Map<String, dynamic>;
  final listed = List<String>.from(index['profiles'] as List);

  test('index lists every profile file and nothing else', () {
    final files = dir
        .listSync()
        .whereType<File>()
        .map((f) => f.uri.pathSegments.last)
        .where((n) => n.endsWith('.json') && n != 'index.json')
        .toSet();
    expect(listed.toSet(), files);
  });

  for (final file in listed) {
    test('$file is a valid profile whose id matches its file name', () {
      final p = DeviceProfile.parse(File('${dir.path}/$file').readAsStringSync(), builtIn: true);
      expect('${p.id}.json', file);
      expect(p.matchNames, isNotEmpty);
    });
  }

  test('ids are unique', () {
    final ids = [for (final f in listed) DeviceProfile.parse(File('${dir.path}/$f').readAsStringSync()).id];
    expect(ids.toSet().length, ids.length);
  });

  test('invalid profiles report readable errors', () {
    expect(() => DeviceProfile.parse('not json'), throwsA(isA<ProfileError>()));
    try {
      DeviceProfile.parse(jsonEncode({
        'schema': 1,
        'id': 'Bad Id',
        'name': 'X',
        'status': 'great',
        'match': {'names': []},
        'transport': {'type': 'ble', 'service': 'nope', 'write': 'nope', 'notify': 'nope'},
        'codec': {'type': 'raw'},
        'anc': {'modes': {'loud': 1}, 'set': {'hex': 'zz'}},
      }));
      fail('expected ProfileError');
    } on ProfileError catch (e) {
      expect(e.errors, contains(startsWith('id must be')));
      expect(e.errors, contains(startsWith('status must be')));
      expect(e.errors, contains(startsWith('match.names')));
      expect(e.errors, contains('transport.service must be a UUID'));
      expect(e.errors, contains(startsWith('anc.modes')));
      expect(e.errors, contains('anc.set.hex must be hex bytes'));
    }
  });

  test('starter templates validate and pick GAIA when advertised', () {
    final gaia = DeviceProfile.parse(DeviceProfile.template(
      btName: 'Acme Buds Pro',
      uuids: ['00001107-D102-11E1-9B23-00025B00A5A5', '0000110b-0000-1000-8000-00805f9b34fb'],
    ));
    expect(gaia.id, 'acme-buds-pro');
    expect(gaia.codecType, 'gaia_v3');
    expect(gaia.matches('ACME BUDS PRO'), isTrue);

    final ble = DeviceProfile.parse(DeviceProfile.template(btName: 'Other', uuids: const []));
    expect(ble.transportType, 'ble');
    expect(ble.codecType, 'raw');
  });

  Map<String, dynamic> base() => {
        'schema': 1,
        'id': 'acme-phones',
        'name': 'Phones',
        'status': 'unverified',
        'match': {'names': ['acme phones']},
        'transport': {'type': 'rfcomm', 'uuid': '00001107-D102-11E1-9B23-00025B00A5A5'},
        'codec': {'type': 'gaia_v3'},
      };

  test('battery {ids} requires discover, and headphones are detected as single', () {
    final noDiscover = base()
      ..['battery'] = {
        'request': {'feature': 13, 'command': 1, 'payload': '{ids}'},
        'report': {'feature': 13, 'command': 1},
        'format': 'id_level_pairs',
        'ids': {'single': 0},
      };
    expect(
      () => DeviceProfile.parse(jsonEncode(noDiscover)),
      throwsA(isA<ProfileError>().having((e) => e.errors.join(), 'errors', contains('needs battery.discover'))),
    );

    final ok = Map<String, dynamic>.from(noDiscover)
      ..['battery'] = {
        ...(noDiscover['battery'] as Map),
        'discover': {
          'request': {'feature': 13, 'command': 0},
          'report': {'feature': 13, 'command': 0},
        },
      };
    final p = DeviceProfile.parse(jsonEncode(ok));
    expect(p.isSingle, isTrue);
    expect(p.batteryMap, {'single'});
  });

  test('images accept bundled files and data URIs, and reject anything else', () {
    final good = base()
      ..['images'] = {
        'single': 'images/acme-phones/single.png',
        'case': 'data:image/png;base64,iVBORw0KGgo=',
      };
    final p = DeviceProfile.parse(jsonEncode(good));
    expect(p.hasImages, isTrue);
    expect(p.imageFor('single'), isNotNull);
    expect(p.imageFor('left'), isNull);

    final bad = base()..['images'] = {'left': 'https://example.com/x.png', 'tail': 'a.png'};
    try {
      DeviceProfile.parse(jsonEncode(bad));
      fail('expected ProfileError');
    } on ProfileError catch (e) {
      expect(e.errors, contains(startsWith('images.left must be')));
      expect(e.errors, contains(startsWith('images keys must be')));
    }
  });
}
