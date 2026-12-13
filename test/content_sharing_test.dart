import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:islamic_prayer_app/models/quran_model.dart';
import 'package:islamic_prayer_app/providers/settings_provider.dart';
import 'package:islamic_prayer_app/screens/quran_azkar_sheet.dart';
import 'package:islamic_prayer_app/services/content_sharing_service.dart';

Widget _adhkarApp() {
  return ChangeNotifierProvider(
    create: (_) => SettingsProvider(),
    child: MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              key: const ValueKey('open_adhkar_for_share_test'),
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('Quran mapping keeps complete text and authoritative local reference',
      () {
    const surah = QuranSurah(
      number: 2,
      ornateName: 'سُورَةُ الْبَقَرَةِ',
      cleanName: 'البقرة',
      normalizedName: 'البقرة',
      englishName: 'Al-Baqarah',
      isMakki: false,
      ayahs: <QuranAyah>[],
    );
    const ayah = QuranAyah(
      number: 255,
      text: 'نص كامل لا ينبغي اقتطاعه ۝ مع تتمة الآية.',
      normalizedText: '',
      juz: 3,
      page: 42,
    );
    final content = FirdawsShareContent.forQuranAyah(
      surah: surah,
      ayah: ayah,
    );

    expect(content.text, ayah.text);
    expect(content.reference, contains('البقرة'));
    expect(content.reference, contains('رقم ٢'));
    expect(content.reference, contains('الآية ٢٥٥'));
    expect(content.plainText, contains(ayah.text));
    expect(content.plainText, endsWith('المرجع: ${content.reference}'));
  });

  test('unknown reference is explicit and dhikr text remains exact', () {
    const content = FirdawsShareContent(
      title: 'ذكر محلي',
      text: 'النص الكامل للذكر، دون حذف.',
      reference: '',
    );

    expect(content.text, 'النص الكامل للذكر، دون حذف.');
    expect(content.normalizedReference, 'غير متوفر في البيانات المضمنة.');
    expect(
        content.plainText, contains('المرجع: غير متوفر في البيانات المضمنة.'));
  });

  test('copy writes only after the explicit copy call', () async {
    const content = FirdawsShareContent(
      title: 'اختبار النسخ',
      text: 'نص قابل للنسخ كاملًا.',
      reference: 'إحالة محلية',
    );

    String? copied;
    expect(
      await ContentSharingService.copy(
        content,
        write: (text) async => copied = text,
      ),
      isTrue,
    );
    expect(copied, content.plainText);
  });

  test('canceled and unavailable system sharing are not reported as success',
      () async {
    const content = FirdawsShareContent(
      title: 'اختبار المشاركة',
      text: 'النص الكامل',
      reference: 'مرجع موجود',
    );
    ShareParams? received;

    final dismissed = await ContentSharingService.share(
      content,
      shareCallback: (params) async {
        received = params;
        return const ShareResult('cancelled', ShareResultStatus.dismissed);
      },
    );
    expect(dismissed.status, ContentShareStatus.dismissed);
    expect(dismissed.isSuccess, isFalse);
    expect(received?.text, content.plainText);

    final unavailable = await ContentSharingService.share(
      content,
      shareCallback: (_) async => ShareResult.unavailable,
    );
    expect(unavailable.status, ContentShareStatus.unavailable);
    expect(unavailable.isSuccess, isFalse);
  });

  testWidgets('guided adhkar session exposes the real share action and preview',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_adhkarApp());
    await tester.tap(find.byKey(const ValueKey('open_adhkar_for_share_test')));
    await tester.pumpAndSettle();
    final morning = find.byKey(const ValueKey('adhkar_session_morning'));
    await tester.ensureVisible(morning);
    await tester.tap(morning);
    await tester.pumpAndSettle();

    final shareAction = find.byKey(
      const ValueKey('dhikr_share_morning_evening_ownership'),
    );
    await tester.ensureVisible(shareAction);
    expect(shareAction, findsOneWidget);
    await tester.tap(shareAction);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('share_sheet_preview')), findsOneWidget);
    expect(
      find.textContaining('أَصْبَحْنَا وَأَصْبَحَ الْمُلْكُ لِلَّهِ'),
      findsWidgets,
    );
    expect(find.textContaining('صحيح مسلم'), findsWidgets);
  });
}
