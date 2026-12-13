import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../models/quran_model.dart';

/// A piece of bundled religious content that can be shown and shared without
/// changing or truncating its original text.
class FirdawsShareContent {
  final String title;
  final String text;
  final String reference;

  const FirdawsShareContent({
    required this.title,
    required this.text,
    required this.reference,
  });

  factory FirdawsShareContent.forQuranAyah({
    required QuranSurah surah,
    required QuranAyah ayah,
  }) {
    return FirdawsShareContent(
      title: 'آية من سورة ${surah.cleanName}',
      text: ayah.text,
      reference:
          'سورة ${surah.cleanName} (رقم ${toArabicIndicDigits(surah.number)})، الآية ${toArabicIndicDigits(ayah.number)}',
    );
  }

  String get normalizedReference {
    final value = reference.trim();
    return value.isEmpty ? 'غير متوفر في البيانات المضمنة.' : value;
  }

  /// The plain payload deliberately contains the complete source text and
  /// only a reference available in the bundled source.
  String get plainText => '$text\n\nالمرجع: $normalizedReference';
}

enum ContentShareStatus { shared, dismissed, unavailable, failed }

class ContentShareResult {
  final ContentShareStatus status;
  final Object? error;

  const ContentShareResult(this.status, {this.error});

  bool get isSuccess => status == ContentShareStatus.shared;
}

typedef SystemShareCallback = Future<ShareResult> Function(ShareParams params);
typedef ClipboardWriteCallback = Future<void> Function(String text);

class ContentSharingService {
  const ContentSharingService._();

  static Future<bool> copy(
    FirdawsShareContent content, {
    ClipboardWriteCallback? write,
  }) async {
    try {
      await (write ?? (text) => Clipboard.setData(ClipboardData(text: text)))(
        content.plainText,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<ContentShareResult> share(
    FirdawsShareContent content, {
    SystemShareCallback? shareCallback,
  }) async {
    try {
      final result = await (shareCallback ?? SharePlus.instance.share)(
        ShareParams(
          title: content.title,
          subject: content.title,
          text: content.plainText,
          // Do not silently open mail, download, or write anywhere on web.
          downloadFallbackEnabled: false,
          mailToFallbackEnabled: false,
        ),
      );
      switch (result.status) {
        case ShareResultStatus.success:
          return const ContentShareResult(ContentShareStatus.shared);
        case ShareResultStatus.dismissed:
          return const ContentShareResult(ContentShareStatus.dismissed);
        case ShareResultStatus.unavailable:
          return const ContentShareResult(ContentShareStatus.unavailable);
      }
    } catch (error) {
      return ContentShareResult(ContentShareStatus.failed, error: error);
    }
  }
}
