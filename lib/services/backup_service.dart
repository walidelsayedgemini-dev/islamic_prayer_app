import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/backup_bundle.dart';

class BackupInspection {
  const BackupInspection({
    required this.bundle,
    required this.isEncrypted,
  });

  final BackupBundle bundle;
  final bool isEncrypted;

  bool get isLegacy => bundle.version == BackupBundle.legacyVersion;
  int get restoreCount => bundle.entryCount;
  int get ignoredKeyCount => bundle.ignoredKeyCount;
}

class BackupRestoreReport {
  const BackupRestoreReport({
    required this.restoredCount,
    required this.attemptedCount,
    this.failure,
    this.rollbackFailures = const [],
  });

  final int restoredCount;
  final int attemptedCount;
  final String? failure;
  final List<String> rollbackFailures;

  bool get succeeded => failure == null;
  bool get rolledBack => failure != null && rollbackFailures.isEmpty;
}

class BackupRecoveryReport {
  const BackupRecoveryReport({
    required this.didRecover,
    this.failure,
    this.restoreFailures = const [],
  });

  final bool didRecover;
  final String? failure;
  final List<String> restoreFailures;

  bool get succeeded => failure == null;
}

class BackupRestoreSummary {
  const BackupRestoreSummary({
    required this.addedCount,
    required this.updatedCount,
    required this.unchangedCount,
  });

  final int addedCount;
  final int updatedCount;
  final int unchangedCount;
}

/// Local-only backup service. It neither uploads data nor reads arbitrary
/// SharedPreferences keys; only BackupBundle.allowedPreferenceKinds are used.
class BackupService {
  BackupService._();

  static const String lastBackupKey = 'last_backup_at';
  static const String reminderEnabledKey = 'backup_reminder_enabled_v1';
  static const String recoveryJournalKey = 'backup_restore_journal_v1';
  static const int reminderDays = 7;
  static const int _restoreJournalVersion = 1;
  static const int _pbkdf2Iterations = 200000;
  static const String _cipherName = 'AES-256-GCM';
  static const String _kdfName = 'PBKDF2-HMAC-SHA256';
  static const int _saltLength = 16;
  static const int _nonceLength = 12;
  static const int _tagLength = 16;
  static const int minimumPasswordLength = 12;
  static final AesGcm _aesGcm = AesGcm.with256bits();
  static final Pbkdf2 _pbkdf2 = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: _pbkdf2Iterations,
    bits: 256,
  );

  static Future<DateTime?> lastBackupAt() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(lastBackupKey);
    return raw == null ? null : DateTime.tryParse(raw);
  }

  static bool isDue(DateTime? last, {DateTime? now}) =>
      last == null ||
      (now ?? DateTime.now()).difference(last).inDays >= reminderDays;

  static Future<bool> reminderEnabled({
    SharedPreferences? preferences,
  }) async {
    final prefs = preferences ?? await SharedPreferences.getInstance();
    return prefs.getBool(reminderEnabledKey) ?? false;
  }

  static Future<void> setReminderEnabled(
    bool enabled, {
    SharedPreferences? preferences,
  }) async {
    final prefs = preferences ?? await SharedPreferences.getInstance();
    await prefs.setBool(reminderEnabledKey, enabled);
  }

  /// Call only after the generated backup has been copied or otherwise saved.
  static Future<void> markSuccessfulExport({
    SharedPreferences? preferences,
    DateTime? at,
  }) async {
    final prefs = preferences ?? await SharedPreferences.getInstance();
    await prefs.setString(
      lastBackupKey,
      (at ?? DateTime.now()).toUtc().toIso8601String(),
    );
  }

  static Future<String> exportBackup({
    String? password,
    SharedPreferences? preferences,
    DateTime? now,
    Set<BackupCategory> categories = BackupBundle.allCategories,
  }) async {
    if (password != null && password.length < minimumPasswordLength) {
      throw const FormatException('استخدم كلمة مرور من 12 محرفاً على الأقل.');
    }
    final prefs = preferences ?? await SharedPreferences.getInstance();
    final values = <String, Object?>{};
    for (final key in BackupBundle.allowedPreferenceKinds.keys) {
      final value = prefs.get(key);
      if (value != null) values[key] = value;
    }
    final timestamp = (now ?? DateTime.now()).toUtc();
    final bundle = BackupBundle.capture(
      values,
      exportedAt: timestamp,
      categories: categories,
    );
    final raw = password == null
        ? bundle.toPlainText()
        : await _encryptBundle(bundle, password);
    if (utf8.encode(raw).length > BackupBundle.maximumJsonBytes) {
      throw const FormatException('حجم النسخة يتجاوز الحد المسموح.');
    }
    return raw;
  }

  /// Validates the complete payload and, for encrypted bundles, authenticates
  /// and decrypts it before the UI can display a confirmation preview.
  static Future<BackupInspection> inspectBackup(
    String raw, {
    String? password,
  }) async {
    if (utf8.encode(raw).length > BackupBundle.maximumJsonBytes) {
      throw const FormatException('حجم النسخة أكبر من الحد المسموح.');
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(raw.trim());
    } on FormatException {
      throw const FormatException('النص ليس JSON صالحاً.');
    }
    if (decoded is! Map || decoded['app'] != BackupBundle.appId) {
      throw const FormatException('ليست نسخة احتياطية من الفردوس.');
    }
    if (decoded['encrypted'] == true) {
      final bundle = await _decryptEnvelope(decoded, password);
      return BackupInspection(bundle: bundle, isEncrypted: true);
    }
    final bundle = BackupBundle.decodePlaintext(decoded);
    return BackupInspection(bundle: bundle, isEncrypted: false);
  }

  /// Restores only validated, allowlisted preview values. A prior-state journal
  /// is written before the first preference mutation so startup can retry a
  /// rollback after interruption. SharedPreferences still cannot provide a
  /// durable multi-key transaction; this narrows, but cannot eliminate, risk.
  static Future<BackupRestoreReport> restorePreview(
    BackupInspection preview, {
    SharedPreferences? preferences,
  }) async {
    // Revalidate even if this API is called without going through inspectBackup.
    final validated = BackupBundle.capture(
      preview.bundle.values,
      exportedAt: preview.bundle.exportedAt,
    );
    if (validated.values.isEmpty) {
      return const BackupRestoreReport(restoredCount: 0, attemptedCount: 0);
    }
    final prefs = preferences ?? await SharedPreferences.getInstance();
    await prefs.reload();

    final before = <String, Object?>{};
    for (final key in validated.values.keys) {
      before[key] = prefs.get(key);
    }

    final String journal;
    try {
      journal = _encodeRestoreJournal(before);
    } catch (error) {
      return BackupRestoreReport(
        restoredCount: 0,
        attemptedCount: 0,
        failure: 'تعذر تجهيز سجل التعافي قبل الاستعادة: $error',
      );
    }
    try {
      final journalWritten = await prefs.setString(recoveryJournalKey, journal);
      if (!journalWritten) {
        return const BackupRestoreReport(
          restoredCount: 0,
          attemptedCount: 0,
          failure: 'تعذر حفظ سجل التعافي؛ لم تبدأ كتابة التفضيلات.',
        );
      }
    } catch (error) {
      return BackupRestoreReport(
        restoredCount: 0,
        attemptedCount: 0,
        failure: 'تعذر حفظ سجل التعافي؛ لم تبدأ كتابة التفضيلات: $error',
      );
    }

    final attempted = <String>[];
    String? failedKey;
    Object? writeError;
    for (final entry in validated.values.entries) {
      failedKey = entry.key;
      attempted.add(entry.key);
      try {
        final ok = await _writePreference(prefs, entry.key, entry.value!);
        if (!ok) throw StateError('تعذر حفظ التفضيل.');
      } catch (error) {
        writeError = error;
        break;
      }
    }
    if (writeError == null) {
      if (!await _clearRestoreJournal(prefs)) {
        final rollbackFailures = await _restoreSnapshot(
          prefs,
          before,
          keys: validated.values.keys,
        );
        return BackupRestoreReport(
          restoredCount: 0,
          attemptedCount: attempted.length,
          failure:
              'اكتملت الكتابة لكن تعذر حذف سجل التعافي؛ جرت محاولة التراجع.',
          rollbackFailures: List.unmodifiable(rollbackFailures),
        );
      }
      return BackupRestoreReport(
        restoredCount: attempted.length,
        attemptedCount: attempted.length,
      );
    }

    final rollbackFailures = <String>[];
    rollbackFailures.addAll(
      await _restoreSnapshot(
        prefs,
        before,
        keys: attempted.reversed,
      ),
    );
    var failureMessage = 'تعذرت كتابة $failedKey: $writeError';
    if (rollbackFailures.isEmpty && !await _clearRestoreJournal(prefs)) {
      failureMessage =
          '$failureMessage تعذر حذف سجل التعافي وسيعاد تطبيقه عند الإقلاع.';
    }
    return BackupRestoreReport(
      restoredCount: 0,
      attemptedCount: attempted.length,
      failure: failureMessage,
      rollbackFailures: List.unmodifiable(rollbackFailures),
    );
  }

  /// Replays an interrupted restore's prior-state snapshot. Invoke before any
  /// provider loads its preferences. Invalid or unwriteable journals are kept
  /// in place and reported so startup can fail closed rather than discard it.
  static Future<BackupRecoveryReport> recoverInterruptedRestore({
    SharedPreferences? preferences,
  }) async {
    final SharedPreferences prefs;
    try {
      prefs = preferences ?? await SharedPreferences.getInstance();
      await prefs.reload();
    } catch (error) {
      return BackupRecoveryReport(
        didRecover: false,
        failure: 'تعذر قراءة تفضيلات التعافي: $error',
      );
    }

    final String? rawJournal;
    try {
      rawJournal = prefs.getString(recoveryJournalKey);
    } catch (error) {
      return BackupRecoveryReport(
        didRecover: false,
        failure: 'نوع سجل التعافي غير صالح: $error',
      );
    }
    if (rawJournal == null) {
      return const BackupRecoveryReport(didRecover: false);
    }

    final Map<String, Object?> snapshot;
    try {
      snapshot = _decodeRestoreJournal(rawJournal);
    } catch (error) {
      return BackupRecoveryReport(
        didRecover: false,
        failure: 'سجل التعافي تالف؛ تُرك دون تعديل: $error',
      );
    }

    final restoreFailures = await _restoreSnapshot(prefs, snapshot);
    if (restoreFailures.isNotEmpty) {
      return BackupRecoveryReport(
        didRecover: false,
        failure: 'تعذرت إعادة بعض القيم السابقة؛ سيعاد المحاولة عند الإقلاع.',
        restoreFailures: List.unmodifiable(restoreFailures),
      );
    }
    if (!await _clearRestoreJournal(prefs)) {
      return const BackupRecoveryReport(
        didRecover: false,
        failure: 'أعيدت القيم السابقة لكن تعذر حذف سجل التعافي.',
      );
    }
    return const BackupRecoveryReport(didRecover: true);
  }

  static String _encodeRestoreJournal(Map<String, Object?> snapshot) {
    final entries = <String, Object?>{};
    for (final entry in snapshot.entries) {
      if (!BackupBundle.allowedPreferenceKinds.containsKey(entry.key)) {
        throw const FormatException('مفتاح خارج القائمة المسموح بها.');
      }
      final value = entry.value;
      if (value == null) {
        entries[entry.key] = const {'present': false};
      } else {
        final normalized = _normalizeJournalValue(entry.key, value);
        entries[entry.key] = {'present': true, 'value': normalized};
      }
    }
    final raw = jsonEncode({
      'app': BackupBundle.appId,
      'version': _restoreJournalVersion,
      'entries': entries,
    });
    if (utf8.encode(raw).length > BackupBundle.maximumJsonBytes) {
      throw const FormatException('حجم سجل التعافي يتجاوز الحد المسموح.');
    }
    return raw;
  }

  static Map<String, Object?> _decodeRestoreJournal(String raw) {
    if (utf8.encode(raw).length > BackupBundle.maximumJsonBytes) {
      throw const FormatException('حجم سجل التعافي يتجاوز الحد المسموح.');
    }
    final decoded = jsonDecode(raw);
    if (decoded is! Map ||
        decoded.length != 3 ||
        decoded['app'] != BackupBundle.appId ||
        decoded['version'] != _restoreJournalVersion ||
        decoded['entries'] is! Map) {
      throw const FormatException('بنية سجل التعافي غير مدعومة.');
    }
    final entries = decoded['entries'] as Map;
    if (entries.isEmpty ||
        entries.length > BackupBundle.allowedPreferenceKinds.length) {
      throw const FormatException('عدد مفاتيح سجل التعافي غير صالح.');
    }
    final snapshot = <String, Object?>{};
    for (final entry in entries.entries) {
      final key = entry.key;
      final encodedValue = entry.value;
      if (key is! String ||
          !BackupBundle.allowedPreferenceKinds.containsKey(key) ||
          encodedValue is! Map) {
        throw const FormatException('مفتاح سجل التعافي غير صالح.');
      }
      if (encodedValue.length == 1 && encodedValue['present'] == false) {
        snapshot[key] = null;
        continue;
      }
      if (encodedValue.length != 2 ||
          encodedValue['present'] != true ||
          !encodedValue.containsKey('value')) {
        throw const FormatException('قيمة سجل التعافي غير صالحة.');
      }
      snapshot[key] = _normalizeJournalValue(key, encodedValue['value']);
    }
    return snapshot;
  }

  static Object _normalizeJournalValue(String key, Object? value) {
    final kind = BackupBundle.allowedPreferenceKinds[key];
    final Object? normalized;
    switch (kind) {
      case BackupValueKind.boolean:
        normalized = value is bool ? value : null;
      case BackupValueKind.integer:
        normalized = value is int ? value : null;
      case BackupValueKind.decimal:
        normalized = value is double ? value : null;
      case BackupValueKind.string:
        normalized = value is String ? value : null;
      case BackupValueKind.stringList:
        normalized = value is List && value.every((item) => item is String)
            ? List<String>.from(value)
            : null;
      case null:
        normalized = null;
    }
    if (normalized == null) {
      throw FormatException('نوع قيمة سجل التعافي غير صالح للمفتاح $key.');
    }
    return normalized;
  }

  static Future<List<String>> _restoreSnapshot(
    SharedPreferences prefs,
    Map<String, Object?> snapshot, {
    Iterable<String>? keys,
  }) async {
    final failures = <String>[];
    for (final key in keys ?? snapshot.keys) {
      try {
        final oldValue = snapshot[key];
        final ok = oldValue == null
            ? await prefs.remove(key)
            : await _writePreference(prefs, key, oldValue);
        if (!ok) failures.add(key);
      } catch (_) {
        failures.add(key);
      }
    }
    return failures;
  }

  static Future<bool> _clearRestoreJournal(SharedPreferences prefs) async {
    try {
      await prefs.remove(recoveryJournalKey);
      await prefs.reload();
      return prefs.getString(recoveryJournalKey) == null;
    } catch (_) {
      return false;
    }
  }

  /// Counts changes without returning any preference values to the UI.
  static Future<BackupRestoreSummary> summarizeRestore(
    BackupInspection preview, {
    SharedPreferences? preferences,
  }) async {
    final validated = BackupBundle.capture(
      preview.bundle.values,
      exportedAt: preview.bundle.exportedAt,
    );
    final prefs = preferences ?? await SharedPreferences.getInstance();
    await prefs.reload();
    var added = 0;
    var updated = 0;
    var unchanged = 0;
    for (final entry in validated.values.entries) {
      final current = prefs.get(entry.key);
      if (current == null) {
        added++;
      } else if (_samePreferenceValue(current, entry.value)) {
        unchanged++;
      } else {
        updated++;
      }
    }
    return BackupRestoreSummary(
      addedCount: added,
      updatedCount: updated,
      unchangedCount: unchanged,
    );
  }

  static bool _samePreferenceValue(Object? a, Object? b) {
    if (a is List<String> && b is List<String>) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (a[i] != b[i]) return false;
      }
      return true;
    }
    return a == b;
  }

  static Future<bool> _writePreference(
      SharedPreferences prefs, String key, Object value) {
    if (value is bool) return prefs.setBool(key, value);
    if (value is int) return prefs.setInt(key, value);
    if (value is double) return prefs.setDouble(key, value);
    if (value is String) return prefs.setString(key, value);
    if (value is List<String>) return prefs.setStringList(key, value);
    throw FormatException('نوع غير مدعوم للمفتاح: $key');
  }

  static Future<String> _encryptBundle(
      BackupBundle bundle, String password) async {
    final salt = _secureRandomBytes(_saltLength);
    final nonce = _secureRandomBytes(_nonceLength);
    final exportedAt = bundle.exportedAt.toUtc().toIso8601String();
    final aad = _associatedData(exportedAt);
    final secretKey = await _deriveKey(password, salt);
    final encrypted = await _aesGcm.encrypt(
      utf8.encode(bundle.toPlainText()),
      secretKey: secretKey,
      nonce: nonce,
      aad: aad,
    );
    final envelope = <String, Object?>{
      'app': BackupBundle.appId,
      'version': BackupBundle.currentVersion,
      'exportedAt': exportedAt,
      'encrypted': true,
      'encryption': {
        'algorithm': _cipherName,
        'kdf': _kdfName,
        'iterations': _pbkdf2Iterations,
        'salt': base64Encode(salt),
        'nonce': base64Encode(nonce),
      },
      'ciphertext': base64Encode(encrypted.cipherText),
      'tag': base64Encode(encrypted.mac.bytes),
    };
    return jsonEncode(envelope);
  }

  static Future<BackupBundle> _decryptEnvelope(
      Map<dynamic, dynamic> envelope, String? password) async {
    if (envelope['version'] != BackupBundle.currentVersion) {
      throw const FormatException('التشفير متاح للإصدار الثاني فقط.');
    }
    if (password == null || password.isEmpty) {
      throw const FormatException('أدخل كلمة مرور هذه النسخة لمعاينتها.');
    }
    final exportedAt = envelope['exportedAt'];
    final encryption = envelope['encryption'];
    if (exportedAt is! String ||
        DateTime.tryParse(exportedAt) == null ||
        encryption is! Map ||
        encryption['algorithm'] != _cipherName ||
        encryption['kdf'] != _kdfName ||
        encryption['iterations'] != _pbkdf2Iterations ||
        encryption['salt'] is! String ||
        encryption['nonce'] is! String ||
        envelope['ciphertext'] is! String ||
        envelope['tag'] is! String) {
      throw const FormatException(
          'بيانات تشفير النسخة غير صالحة أو غير مدعومة.');
    }

    final List<int> salt;
    final List<int> nonce;
    final List<int> ciphertext;
    final List<int> tag;
    try {
      salt = base64Decode(encryption['salt'] as String);
      nonce = base64Decode(encryption['nonce'] as String);
      ciphertext = base64Decode(envelope['ciphertext'] as String);
      tag = base64Decode(envelope['tag'] as String);
    } on FormatException {
      throw const FormatException('بيانات التشفير ليست Base64 صالحة.');
    }
    if (salt.length != _saltLength ||
        nonce.length != _nonceLength ||
        tag.length != _tagLength ||
        ciphertext.length > BackupBundle.maximumJsonBytes) {
      throw const FormatException('أطوال بيانات التشفير غير صالحة.');
    }

    try {
      final key = await _deriveKey(password, salt);
      final cleartext = await _aesGcm.decrypt(
        SecretBox(ciphertext, nonce: nonce, mac: Mac(tag)),
        secretKey: key,
        aad: _associatedData(exportedAt),
      );
      final inner = jsonDecode(utf8.decode(cleartext));
      final bundle = BackupBundle.decodePlaintext(inner);
      if (bundle.version != BackupBundle.currentVersion ||
          bundle.exportedAt.toUtc().toIso8601String() != exportedAt) {
        throw const FormatException('بيانات الغلاف لا تطابق محتوى النسخة.');
      }
      return bundle;
    } on FormatException {
      rethrow;
    } catch (_) {
      // Never expose cryptographic implementation details or distinguish a
      // wrong password from altered ciphertext to callers.
      throw const FormatException('كلمة المرور خاطئة أو النسخة تالفة.');
    }
  }

  static Future<SecretKey> _deriveKey(String password, List<int> salt) =>
      _pbkdf2.deriveKey(
        secretKey: SecretKey(utf8.encode(password)),
        nonce: salt,
      );

  static List<int> _associatedData(String exportedAt) => utf8.encode(
      '${BackupBundle.appId}|${BackupBundle.currentVersion}|$_cipherName|$_kdfName|$_pbkdf2Iterations|$exportedAt');

  static List<int> _secureRandomBytes(int length) {
    final random = Random.secure();
    return List<int>.generate(length, (_) => random.nextInt(256),
        growable: false);
  }
}
