import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:islamic_prayer_app/models/adhkar_session.dart';
import 'package:islamic_prayer_app/providers/settings_provider.dart';
import 'package:islamic_prayer_app/screens/quran_azkar_sheet.dart';
import 'package:islamic_prayer_app/services/adhkar_session_store.dart';

Widget _app() {
  return ChangeNotifierProvider(
    create: (_) => SettingsProvider(),
    child: MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              key: const ValueKey('open_adhkar'),
              onPressed: () => QuranAzkarSheet.showAzkarReader(
                context,
                Colors.teal,
              ),
              child: const Text('فتح الأذكار'),
            ),
          ),
        ),
      ),
    ),
  );
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _openMorningSession(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('open_adhkar')));
  await tester.pumpAndSettle();
  await _tapVisible(
    tester,
    find.byKey(const ValueKey('adhkar_session_morning')),
  );
  await tester.ensureVisible(find.text('الذكر 1 من 4'));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('session store validates stable ids, bounds state, and reopens',
      () async {
    const validIds = <String>['ownership', 'istighfar'];
    const state = AdhkarSessionState(
      period: AdhkarSessionPeriod.morning,
      itemIndex: 1,
      counts: {'ownership': 2},
    );

    expect(
      await AdhkarSessionStore.save(
        state,
        validIds: validIds,
        itemCount: 2,
      ),
      isTrue,
    );
    final reopened = await AdhkarSessionStore.load(
      validIds: validIds,
      itemCount: 2,
    );
    expect(reopened?.period, AdhkarSessionPeriod.morning);
    expect(reopened?.itemIndex, 1);
    expect(reopened?.counts, const {'ownership': 2});

    final rejected = await AdhkarSessionStore.save(
      state.copyWith(counts: const {'unknown': 4}),
      validIds: validIds,
      itemCount: 2,
    );
    expect(rejected, isFalse);
    expect(
      (await AdhkarSessionStore.load(validIds: validIds, itemCount: 2))?.counts,
      const {'ownership': 2},
    );
  });

  test('corrupt persisted index and counter are safely bounded', () async {
    SharedPreferences.setMockInitialValues({
      AdhkarSessionStore.prefsKey: jsonEncode({
        'v': AdhkarSessionStore.schemaVersion,
        'selectedPeriod': 'evening',
        'periods': {
          'evening': {
            'index': 999,
            'counts': {'known': -1, 'other': 10000},
            'completed': true,
          },
        },
      }),
    });

    final state = await AdhkarSessionStore.load(
      validIds: const ['known'],
      itemCount: 3,
    );
    expect(state?.period, AdhkarSessionPeriod.evening);
    expect(state?.itemIndex, 0);
    expect(state?.counts, isEmpty);
    expect(state?.completed, isTrue);
  });

  test('rejects invalid item bounds and empty id sets', () async {
    const state = AdhkarSessionState(
      period: AdhkarSessionPeriod.morning,
      itemIndex: 1,
    );
    expect(
      await AdhkarSessionStore.save(
        state,
        validIds: const [],
        itemCount: 2,
      ),
      isFalse,
    );
    expect(
      await AdhkarSessionStore.save(
        state,
        validIds: const ['known'],
        itemCount: 1,
      ),
      isFalse,
    );
    expect(
      await AdhkarSessionStore.load(validIds: const [], itemCount: 2),
      isNull,
    );
    expect(
      await AdhkarSessionStore.load(validIds: const ['known'], itemCount: 0),
      isNull,
    );
  });

  test(
      'morning and evening states remain independent and selected period is kept',
      () async {
    const ids = <String>['first', 'second', 'third'];
    expect(
      await AdhkarSessionStore.save(
        const AdhkarSessionState(
          period: AdhkarSessionPeriod.morning,
          itemIndex: 1,
          counts: {'first': 2},
        ),
        validIds: ids,
        itemCount: 3,
      ),
      isTrue,
    );
    expect(
      await AdhkarSessionStore.save(
        const AdhkarSessionState(
          period: AdhkarSessionPeriod.evening,
          itemIndex: 2,
          counts: {'first': 7},
        ),
        validIds: ids,
        itemCount: 3,
      ),
      isTrue,
    );

    final evening = await AdhkarSessionStore.load(
      validIds: ids,
      itemCount: 3,
      period: AdhkarSessionPeriod.evening,
    );
    final morning = await AdhkarSessionStore.load(
      validIds: ids,
      itemCount: 3,
      period: AdhkarSessionPeriod.morning,
    );
    final selected = await AdhkarSessionStore.load(
      validIds: ids,
      itemCount: 3,
    );
    expect(evening?.itemIndex, 2);
    expect(evening?.counts, const {'first': 7});
    expect(morning?.itemIndex, 1);
    expect(morning?.counts, const {'first': 2});
    expect(selected?.period, AdhkarSessionPeriod.evening);
  });

  test('migrates a validated v1 flat state without losing it on evening save',
      () async {
    SharedPreferences.setMockInitialValues({
      AdhkarSessionStore.prefsKey: jsonEncode({
        'v': 1,
        'period': 'morning',
        'index': 2,
        'counts': {'first': 4},
        'completed': true,
      }),
    });
    const ids = <String>['first', 'second', 'third'];
    final migrated = await AdhkarSessionStore.load(
      validIds: ids,
      itemCount: 3,
      period: AdhkarSessionPeriod.morning,
    );
    expect(migrated?.itemIndex, 2);
    expect(migrated?.counts, const {'first': 4});
    expect(migrated?.completed, isTrue);

    await AdhkarSessionStore.save(
      const AdhkarSessionState(
        period: AdhkarSessionPeriod.evening,
        itemIndex: 1,
        counts: {'second': 3},
      ),
      validIds: ids,
      itemCount: 3,
    );
    expect(
      (await AdhkarSessionStore.load(
        validIds: ids,
        itemCount: 3,
        period: AdhkarSessionPeriod.morning,
      ))
          ?.counts,
      const {'first': 4},
    );
  });

  test('serializes concurrent writes and clear in call order', () async {
    const ids = <String>['first'];
    final morning = AdhkarSessionStore.save(
      const AdhkarSessionState(
        period: AdhkarSessionPeriod.morning,
        itemIndex: 0,
        counts: {'first': 1},
      ),
      validIds: ids,
      itemCount: 1,
    );
    final evening = AdhkarSessionStore.save(
      const AdhkarSessionState(
        period: AdhkarSessionPeriod.evening,
        itemIndex: 0,
        counts: {'first': 2},
      ),
      validIds: ids,
      itemCount: 1,
    );
    final clear = AdhkarSessionStore.clear();
    expect(
        await Future.wait<bool>([morning, evening, clear]), [true, true, true]);
    expect(
      await AdhkarSessionStore.load(validIds: ids, itemCount: 1),
      isNull,
    );
  });

  testWidgets('switching morning to evening and back retains each session',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_app());
    await _openMorningSession(tester);

    await _tapVisible(
      tester,
      find.byKey(const ValueKey('adhkar_session_count')),
    );
    await _tapVisible(
      tester,
      find.byKey(const ValueKey('adhkar_session_evening')),
    );
    expect(find.text('الذكر 1 من 4'), findsOneWidget);
    expect(find.text('تسجيل قراءة • 0'), findsOneWidget);

    await _tapVisible(
      tester,
      find.byKey(const ValueKey('adhkar_session_count')),
    );
    await _tapVisible(
      tester,
      find.byKey(const ValueKey('adhkar_session_morning')),
    );
    expect(find.text('الذكر 1 من 4'), findsOneWidget);
    expect(find.text('تسجيل قراءة • 1'), findsOneWidget);
  });

  testWidgets('guided count action remains pinned while the dhikr scrolls',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_app());
    await _openMorningSession(tester);
    final countAction = find.byKey(const ValueKey('adhkar_session_count'));
    final before = tester.getTopLeft(countAction);
    expect(countAction.hitTestable(), findsOneWidget);
    final readingScroll = find
        .ancestor(
          of: find.text('الذكر 1 من 4'),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.drag(readingScroll, const Offset(0, -240));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(countAction), before);
    expect(countAction.hitTestable(), findsOneWidget);
    await tester.tap(countAction);
    await tester.pumpAndSettle();
    expect(find.text('تسجيل قراءة • 1'), findsOneWidget);
  });

  testWidgets('short RTL keyboard layout does not overflow', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 480));
    addTearDown(() {
      tester.view.resetViewInsets();
      tester.binding.setSurfaceSize(null);
    });
    await tester.pumpWidget(_app());
    await _openMorningSession(tester);
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    await tester.pump();
    expect(find.text('الذكر 1 من 4'), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.text('الذكر 1 من 4'))),
      TextDirection.rtl,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'guided session is RTL, counts, navigates, completes, and reopens',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_app());
    await _openMorningSession(tester);

    expect(find.text('الذكر 1 من 4'), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.text('الذكر 1 من 4'))),
      TextDirection.rtl,
    );

    await _tapVisible(
      tester,
      find.byKey(const ValueKey('adhkar_session_count')),
    );
    var state = await AdhkarSessionStore.load(
      validIds: const [
        'morning_evening_ownership',
        'sayyid_al_istighfar',
        'bismillah_alladhi_la_yadurr',
        'raditu_billahi_rabban',
      ],
      itemCount: 4,
    );
    expect(state?.counts['morning_evening_ownership'], 1);

    await _tapVisible(tester, find.byTooltip('إغلاق'));
    await _openMorningSession(tester);
    expect(find.text('الذكر 1 من 4'), findsOneWidget);
    expect(find.text('تسجيل قراءة • 1'), findsOneWidget);

    await _tapVisible(
      tester,
      find.byKey(const ValueKey('adhkar_session_next')),
    );
    expect(find.text('الذكر 2 من 4'), findsOneWidget);
    await _tapVisible(
      tester,
      find.byKey(const ValueKey('adhkar_session_previous')),
    );
    expect(find.text('الذكر 1 من 4'), findsOneWidget);
    await _tapVisible(
      tester,
      find.byKey(const ValueKey('adhkar_session_complete')),
    );
    expect(find.text('تمت القراءة'), findsOneWidget);

    state = await AdhkarSessionStore.load(
      validIds: const [
        'morning_evening_ownership',
        'sayyid_al_istighfar',
        'bismillah_alladhi_la_yadurr',
        'raditu_billahi_rabban',
      ],
      itemCount: 4,
    );
    expect(state?.completed, isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
