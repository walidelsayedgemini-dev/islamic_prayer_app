import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:islamic_prayer_app/providers/comfort_provider.dart';
import 'package:islamic_prayer_app/providers/firdaws_user_provider.dart';
import 'package:islamic_prayer_app/providers/settings_provider.dart';
import 'package:islamic_prayer_app/screens/settings_screen.dart';
import 'package:islamic_prayer_app/screens/unified_search_screen.dart';

void main() {
  testWidgets('settings search has a visible return to unchanged results',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ComfortProvider()),
        ChangeNotifierProvider(create: (_) => SettingsProvider()),
        ChangeNotifierProvider(create: (_) => FirdawsUserProvider()),
      ],
      child: MaterialApp(
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child!,
        ),
        home: const UnifiedSearchScreen(),
      ),
    ));
    await tester.pumpAndSettle();
    final chips =
        tester.widgetList<FilterChip>(find.byType(FilterChip)).toList();
    for (final chip in chips) {
      if ((chip.label as Text).data != 'الإعدادات') {
        final filter =
            find.widgetWithText(FilterChip, (chip.label as Text).data!);
        await tester.ensureVisible(filter);
        await tester.pumpAndSettle();
        await tester.tap(filter);
        await tester.pump();
      }
    }
    const fieldKey = ValueKey('unified-search-field');
    await tester.enterText(find.byKey(fieldKey), 'حجم الخط');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حجم الخط وتكبير النص'));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.byTooltip('العودة إلى البحث').hitTestable(), findsOneWidget);
    await tester.tap(find.byTooltip('العودة إلى البحث'));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsNothing);
    expect(find.text('حجم الخط وتكبير النص'), findsOneWidget);
    expect(tester.widget<TextField>(find.byKey(fieldKey)).controller!.text,
        'حجم الخط');
    expect(tester.takeException(), isNull);
  });
}
