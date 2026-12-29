import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naiweaver/core/services/kv_store.dart';
import 'package:naiweaver/core/services/presets.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const key = 'saved_generation_presets';

  test('bad data is copied to its own preferences key, once', () async {
    SharedPreferences.setMockInitialValues({key: 'bad 1'});
    final prefs = await SharedPreferences.getInstance();
    await KvStore.keepCorruptPref(prefs, key, 'bad 1');
    await KvStore.keepCorruptPref(prefs, key, 'bad 1');
    await KvStore.keepCorruptPref(prefs, key, 'bad 2');

    final copies = prefs.getKeys().where((k) => k != key).toList();
    expect(copies, everyElement(matches('^$key\\.corrupt-\\d+\$')));
    expect(copies.map(prefs.getString).toSet(), {'bad 1', 'bad 2'});
    expect(copies, hasLength(2));
    expect(prefs.getString(key), 'bad 1');
  });

  // Runs with `flutter test --platform chrome`.
  test('unreadable presets survive a save on web', () async {
    SharedPreferences.setMockInitialValues({key: '[{"name":"mine"},'});
    final prefs = await SharedPreferences.getInstance();
    expect(await PresetStorage.loadPresets('presets.json'), isEmpty);
    await PresetStorage.savePresets('presets.json', []);
    expect(prefs.getString(key), '[]');
    final copy = prefs.getKeys().singleWhere((k) => k != key);
    expect(prefs.getString(copy), '[{"name":"mine"},');
  }, skip: kIsWeb ? false : 'web only');
}
