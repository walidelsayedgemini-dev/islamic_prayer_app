import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:islamic_prayer_app/services/search_history_store.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('loads, deduplicates, and bounds recent queries', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      SearchHistoryStore.storageKey: <String>[
        'الأول',
        'الثاني',
        'الأول',
        'الثالث',
      ],
    });
    final store = SearchHistoryStore();

    expect(await store.load(), ['الأول', 'الثاني', 'الثالث']);
    expect(
        await store.add('  الجديد  '), ['الجديد', 'الأول', 'الثاني', 'الثالث']);
    expect(await store.add('الثاني'), ['الثاني', 'الجديد', 'الأول', 'الثالث']);
  });

  test('supports removing one query and clearing all history', () async {
    final store = SearchHistoryStore();

    await store.add('القرآن');
    await store.add('الإعدادات');
    expect(await store.remove('القرآن'), ['الإعدادات']);

    await store.clear();
    expect(store.entries, isEmpty);
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getStringList(SearchHistoryStore.storageKey), isEmpty);
  });

  test('does not persist blank queries', () async {
    final store = SearchHistoryStore();

    expect(await store.add('   '), isEmpty);
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getStringList(SearchHistoryStore.storageKey), isNull);
  });
}
