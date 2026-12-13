import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_prayer_app/models/events_missions_catalog.dart';
import 'package:islamic_prayer_app/models/tasbih_reset_snapshot.dart';
import 'package:islamic_prayer_app/providers/comfort_provider.dart';
import 'package:islamic_prayer_app/providers/family_challenge_provider.dart';
import 'package:islamic_prayer_app/providers/firdaws_user_provider.dart';
import 'package:islamic_prayer_app/providers/hasanat_provider.dart';
import 'package:islamic_prayer_app/providers/hoor_companion_provider.dart';
import 'package:islamic_prayer_app/providers/jannati_provider.dart';
import 'package:islamic_prayer_app/screens/tasbih_screen.dart';
import 'package:islamic_prayer_app/widgets/interactive_tasbih_beads.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('cancel keeps the session and reset undo changes no metrics',
      (tester) async {
    final hasanat = await _pumpTasbih(tester);
    final initialMetric = hasanat.metricValue(EventMissionMetric.tasbihCount);

    await _tapVisible(tester, find.text('تسبيح'));
    expect(_counter(tester), 1);

    await _tapVisible(tester, find.text('إعادة العدّ'));
    expect(find.text('هل تريد تصفير العدد الحالي؟'), findsOneWidget);
    await _tapVisible(tester, find.text('إلغاء'));
    expect(_counter(tester), 1);

    await _confirmReset(tester);
    expect(_counter(tester), 0);
    expect(find.text('تراجع عن التصفير'), findsOneWidget);

    await _tapVisible(tester, find.text('تراجع عن التصفير'));
    expect(_counter(tester), 1);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('tasbih_lifetime'), 1);
    expect(
        hasanat.metricValue(EventMissionMetric.tasbihCount), initialMetric + 1);
  });

  testWidgets('a new count invalidates the last reset undo', (tester) async {
    final hasanat = await _pumpTasbih(tester);

    await _tapVisible(tester, find.text('تسبيح'));
    await _confirmReset(tester);
    expect(find.text('تراجع عن التصفير'), findsOneWidget);

    await _tapVisible(tester, find.text('تسبيح'));
    expect(find.text('تراجع عن التصفير'), findsNothing);
    expect(_counter(tester), 1);
    // Both real count taps contribute; resetting does not alter this metric.
    expect(hasanat.metricValue(EventMissionMetric.tasbihCount), 2);
  });

  testWidgets('rapid count reset undo reopens with the last queued state',
      (tester) async {
    await _pumpTasbih(tester);

    await _ensureVisible(tester, find.text('تسبيح'));
    await tester.tap(find.text('تسبيح'));
    await tester.tap(find.text('تسبيح'));
    await tester.pumpAndSettle();
    expect(_counter(tester), 2);

    await _confirmReset(tester);
    await _tapVisible(tester, find.text('تراجع عن التصفير'));
    expect(_counter(tester), 2);

    await _pumpTasbih(tester);
    expect(_counter(tester), 2);
    expect(find.text('تراجع عن التصفير'), findsNothing);
  });

  testWidgets('a legitimate free counter above its target is preserved',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'tasbih_counter': 100,
      'tasbih_target': 33,
    });
    await _pumpTasbih(tester);
    expect(_counter(tester), 100);
  });

  testWidgets('switching to a challenge invalidates the last reset undo',
      (tester) async {
    await _pumpTasbih(tester);

    await _tapVisible(tester, find.text('تسبيح'));
    await _confirmReset(tester);
    expect(find.text('تراجع عن التصفير'), findsOneWidget);

    await _tapVisible(tester, find.byTooltip('خيارات السبحة').first);
    await _tapVisible(tester, find.text('الأوراد والتحديات').last);
    await _tapVisible(tester, find.text('ابدأ التحدي').first);

    expect(find.text('تراجع عن التصفير'), findsNothing);
  });

  testWidgets(
      'simple view persists and remains usable at 320px with larger RTL text',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await _pumpTasbih(tester, textScale: 1.35);

    await _tapVisible(tester, find.byTooltip('خيارات السبحة').first);
    await _tapVisible(tester, find.text('واجهة مبسطة'));
    await _tapVisible(tester, find.byTooltip('إغلاق'));

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('tasbih_simple_view_enabled'), isTrue);
    expect(find.text('الخروج من الواجهة المبسطة'), findsOneWidget);
    expect(find.text('تسبيح'), findsOneWidget);
    expect(find.text('حصادك في السبحة'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('reset snapshots reject malformed, huge, unknown, and stale records',
      () {
    Map<String, dynamic> record({
      Object? counter = 4,
      Object? id,
      Object? progress = 0,
      Object? target = 33,
      Object? dhikrIndex = 0,
    }) {
      return {
        'counter': counter,
        'activeChallengeId': id,
        'activeChallengeProgress': progress,
        'target': target,
        'selectedDhikrIndex': dhikrIndex,
      };
    }

    expect(TasbihResetSnapshot.fromJson(record(counter: 4.5)), isNull);
    expect(
      TasbihResetSnapshot.fromJson(
        record(counter: TasbihResetSnapshot.maxPersistedCount + 1),
      ),
      isNull,
    );
    expect(
      TasbihResetSnapshot.fromJson(record(id: 'not-a-known-challenge')),
      isNull,
    );
    expect(
      TasbihResetSnapshot.fromJson(
        record(),
        currentCounter: 0,
        currentActiveChallengeId: null,
        currentActiveChallengeProgress: 0,
        currentTarget: 34,
        currentSelectedDhikrIndex: 0,
      ),
      isNull,
    );
    expect(
      TasbihResetSnapshot.fromJson(
        record(id: 'custom_user', progress: 4, target: 33),
        knownChallengeIds: const ['custom_user'],
      ),
      isNotNull,
    );
  });
}

Future<HasanatProvider> _pumpTasbih(
  WidgetTester tester, {
  double textScale = 1,
}) async {
  // Replace the old tree first so repeated calls model leaving and reopening
  // the screen instead of updating the existing TasbihScreen State object.
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();

  final hasanat = HasanatProvider();
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ComfortProvider>.value(
          value: ComfortProvider(systemReduceMotion: true),
        ),
        ChangeNotifierProvider(create: (_) => FirdawsUserProvider()),
        ChangeNotifierProvider(create: (_) => JannatiProvider()),
        ChangeNotifierProvider(create: (_) => HoorCompanionProvider()),
        ChangeNotifierProvider(create: (_) => FamilyChallengeProvider()),
        ChangeNotifierProvider<HasanatProvider>.value(value: hasanat),
      ],
      child: MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
            ),
            child: const Directionality(
              textDirection: TextDirection.rtl,
              child: TasbihScreen(),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return hasanat;
}

int _counter(WidgetTester tester) => tester
    .widget<InteractiveTasbihBeads>(find.byType(InteractiveTasbihBeads))
    .count;

Future<void> _confirmReset(WidgetTester tester) async {
  await _tapVisible(tester, find.text('إعادة العدّ'));
  await _tapVisible(tester, find.text('تصفير'));
}

Future<void> _ensureVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await _ensureVisible(tester, finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}
