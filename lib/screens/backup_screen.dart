import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/backup_bundle.dart';
import '../services/backup_service.dart';
import '../widgets/backup_restore_result.dart';
import '../widgets/calm_ui.dart';

class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key});

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  final TextEditingController _controller = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmPasswordController =
      TextEditingController();
  bool _busy = false;
  bool _encryptExport = false;
  final Set<BackupCategory> _selectedCategories = {
    ...BackupBundle.allCategories,
  };
  DateTime? _lastBackup;
  bool _reminderEnabled = false;
  bool _loadedBackupInfo = false;
  BackupRestoreReport? _restoreReport;
  Set<BackupCategory> _restoreCategories = const {};
  final GlobalKey _restoreResultKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _loadInfo();
  }

  Future<void> _loadInfo() async {
    final last = await BackupService.lastBackupAt();
    final reminder = await BackupService.reminderEnabled();
    if (!mounted) return;
    setState(() {
      _lastBackup = last;
      _reminderEnabled = reminder;
      _loadedBackupInfo = true;
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  String _errorText(Object error) => error is FormatException
      ? error.message.toString()
      : 'حدث خطأ غير متوقع؛ لم تُرسل بياناتك إلى أي خادم.';

  String get _selectedCategorySummary => _selectedCategories.isEmpty
      ? 'لم تُحدّد فئات'
      : _selectedCategories
          .map((category) => BackupBundle.categoryLabels[category]!)
          .join('، ');

  Set<BackupCategory> _categoriesFor(BackupInspection preview) {
    return {
      for (final key in preview.bundle.values.keys)
        if (BackupBundle.categoryForKey(key) case final category?) category,
    };
  }

  Future<bool> _confirmPlaintextExport() async {
    return await showDialog<bool>(
          context: context,
          builder: (context) => Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              title: const Text('تأكيد نسخ نسخة غير مشفّرة'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'سيُنسخ النص الكامل للنسخة إلى الحافظة دون تشفير. '
                      'قد تتمكن التطبيقات الأخرى من قراءة الحافظة؛ احفظ النص في مكان خاص واحذفه منها بعد الاستخدام.',
                    ),
                    const SizedBox(height: 12),
                    const Text('النطاق الدقيق لهذه النسخة:'),
                    const SizedBox(height: 6),
                    for (final category in BackupCategory.values)
                      if (_selectedCategories.contains(category))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 5),
                          child: Text(
                            '• ${BackupBundle.categoryLabels[category]} '
                            '(${BackupBundle.keysForCategory(category).length} مفاتيح): '
                            '${BackupBundle.categoryDescriptions[category]}',
                          ),
                        ),
                    const SizedBox(height: 6),
                    Text(
                      'لا تشمل النسخة الأسماء أو الصور أو الملف الشخصي أو الموقع أو الأسرار. '
                      'تُحذف ملاحظات الصلاة اليومية من سجل الصلاة.',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('إلغاء'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('أوافق وأنسخ النص غير المشفّر'),
                ),
              ],
            ),
          ),
        ) ??
        false;
  }

  Future<void> _export() async {
    if (_selectedCategories.isEmpty) {
      _snack('اختر فئة واحدة على الأقل للتصدير.');
      return;
    }
    final password = _encryptExport ? _passwordController.text : null;
    if (_encryptExport) {
      if (password == null ||
          password.length < BackupService.minimumPasswordLength) {
        _snack('استخدم كلمة مرور من 12 محرفاً على الأقل.');
        return;
      }
      if (password != _confirmPasswordController.text) {
        _snack('كلمتا المرور غير متطابقتين.');
        return;
      }
    }

    if (password == null) {
      final confirmed = await _confirmPlaintextExport();
      if (!confirmed || !mounted) return;
    }

    setState(() => _busy = true);
    try {
      final json = await BackupService.exportBackup(
        password: password,
        categories: Set.unmodifiable(_selectedCategories),
      );
      await Clipboard.setData(ClipboardData(text: json));
      await BackupService.markSuccessfulExport();
      await _loadInfo();
      _snack(password == null
          ? 'نُسخت النسخة غير المشفّرة. احفظها في مكان خاص؛ من يملكها يستطيع قراءتها.'
          : 'نُسخت النسخة المشفّرة. احفظ كلمة المرور منفصلة؛ لا يمكن استعادتها إذا فُقدت.');
    } catch (error) {
      _snack(_errorText(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted || data?.text == null) return;
    setState(() => _controller.text = data!.text!);
  }

  Future<bool> _confirmRestore(
    BackupInspection preview,
    BackupRestoreSummary summary,
  ) async {
    final bundle = preview.bundle;
    final when = bundle.exportedAt.toLocal();
    final date =
        '${when.year}-${when.month.toString().padLeft(2, '0')}-${when.day.toString().padLeft(2, '0')}';
    final warnings = <String>[
      if (preview.isLegacy)
        'تحذير: هذه نسخة v1 قديمة وغير مشفّرة؛ اعتبر مصدرها غير موثوق. ستُستورد المفاتيح المسموح بها فقط.',
      if (preview.ignoredKeyCount > 0)
        'سيتم تجاهل ${preview.ignoredKeyCount} مفتاحاً غير مسموح به، بما في ذلك مفاتيح النظام أو الإشعارات أو الموقع.',
      if (preview.isEncrypted)
        'تم التحقق من التشفير. كلمة المرور لا تُخزّن ولا يمكن استعادتها عند فقدها.',
    ];
    final accepted = await showDialog<bool>(
          context: context,
          builder: (context) => Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              title: const Text('معاينة الاستعادة'),
              content: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('الإصدار: v${bundle.version}'),
                    Text('تاريخ التصدير: $date'),
                    Text('تفضيلات جديدة ستُضاف: ${summary.addedCount}'),
                    Text('تفضيلات مختلفة ستُحدّث: ${summary.updatedCount}'),
                    Text('تفضيلات مطابقة دون تغيير: ${summary.unchangedCount}'),
                    Text(
                        'إجمالي مفاتيح النسخة المسموح بها: ${preview.restoreCount}'),
                    const SizedBox(height: 10),
                    const Text(
                      'ستُحدّث المفاتيح المذكورة فقط؛ لن تُحذف التفضيلات الأخرى. '
                      'قد يتعذر التراجع الكامل لأن SharedPreferences لا يوفر معاملة ذرية.',
                    ),
                    for (final warning in warnings) ...[
                      const SizedBox(height: 8),
                      Text(warning,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                            fontWeight: FontWeight.w600,
                          )),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('إلغاء'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('تأكيد الاستعادة'),
                ),
              ],
            ),
          ),
        ) ??
        false;
    return accepted;
  }

  void _showRestoreResult(BackupRestoreReport report,
      {Set<BackupCategory> categories = const {}}) {
    setState(() {
      _restoreReport = report;
      _restoreCategories = categories;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final resultContext = _restoreResultKey.currentContext;
      if (resultContext != null) {
        Scrollable.ensureVisible(resultContext,
            alignment: .1, duration: const Duration(milliseconds: 250));
      }
    });
  }

  Future<void> _import() async {
    final raw = _controller.text.trim();
    if (raw.isEmpty) {
      _showRestoreResult(const BackupRestoreReport(
        restoredCount: 0,
        attemptedCount: 0,
        failure: 'الصق نص النسخة الاحتياطية أولاً.',
      ));
      _snack('الصق نص النسخة الاحتياطية أولاً.');
      return;
    }

    setState(() {
      _busy = true;
      _restoreReport = null;
      _restoreCategories = const {};
    });
    try {
      // Validate the complete JSON, schema, allowlist and encrypted MAC before
      // presenting the confirmation step or writing any preference.
      final preview = await BackupService.inspectBackup(
        raw,
        password:
            _passwordController.text.isEmpty ? null : _passwordController.text,
      );
      if (!mounted) return;
      final summary = await BackupService.summarizeRestore(preview);
      if (!mounted) return;
      final confirmed = await _confirmRestore(preview, summary);
      if (!confirmed || !mounted) return;

      final report = await BackupService.restorePreview(preview);
      if (!mounted) return;
      _showRestoreResult(report, categories: _categoriesFor(preview));
      if (report.succeeded) {
        _snack(report.restoredCount == 0
            ? 'لم تُستعد أي قيمة؛ النسخة لا تحتوي مفاتيح قابلة للاستعادة.'
            : 'تم تحديث ${report.restoredCount} تفضيلاً محلياً. أغلق التطبيق وأعد فتحه لتحديث حالة المزوّدات المحفوظة في الذاكرة.');
      } else if (report.rollbackFailures.isEmpty) {
        _snack(
          'فشلت الكتابة؛ جرت محاولة إعادة القيم السابقة. لا يضمن SharedPreferences ذرية العملية. ${report.failure}',
        );
      } else {
        _snack(
          'فشلت الاستعادة ولم ينجح التراجع عن ${report.rollbackFailures.length} مفاتيح. راجع الحالة ثم أعد فتح التطبيق. ${report.failure}',
        );
      }
    } catch (error) {
      if (!mounted) return;
      _showRestoreResult(BackupRestoreReport(
        restoredCount: 0,
        attemptedCount: 0,
        failure: _errorText(error),
      ));
      _snack(_errorText(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: CalmPage(
        title: 'النسخ الاحتياطي',
        subtitle: 'نسخة محلية آمنة للبيانات التي تختارها',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CalmCard(
              child: Text(
                'تُحفظ النسخة كنص على جهازك أو في الحافظة فقط؛ لا يوجد رفع أو مزامنة سحابية. '
                'اختر فئات الصلاة والعبادة، والألعاب، والتعلّم، والتفضيلات كلّاً على حدة. '
                'ملاحظات الصلاة اليومية تُحذف من النسخة حتى مع تضمين سجل الصلاة. '
                'لا تُصدّر الأسماء أو الصور أو الملف الشخصي أو الموقع أو الإحداثيات أو إعدادات التنبيه والصوت أو الأسرار.',
                style: theme.textTheme.bodyMedium?.copyWith(height: 1.6),
              ),
            ),
            const SizedBox(height: 14),
            CalmCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'اختر نطاق النسخة',
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'المحدد: $_selectedCategorySummary',
                    style: theme.textTheme.bodySmall,
                  ),
                  for (final category in BackupCategory.values)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _selectedCategories.contains(category),
                      onChanged: _busy
                          ? null
                          : (selected) => setState(() {
                                if (selected == true) {
                                  _selectedCategories.add(category);
                                } else {
                                  _selectedCategories.remove(category);
                                }
                              }),
                      title: Text(BackupBundle.categoryLabels[category]!),
                      subtitle: Text(
                        '${BackupBundle.categoryDescriptions[category]} '
                        '(${BackupBundle.keysForCategory(category).length} مفاتيح ممكنة)',
                      ),
                      controlAffinity: ListTileControlAffinity.leading,
                    ),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const Text('عرض المفاتيح الدقيقة لكل فئة'),
                    children: [
                      for (final category in BackupCategory.values)
                        if (_selectedCategories.contains(category))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: Text(
                                '${BackupBundle.categoryLabels[category]}: '
                                '${BackupBundle.keysForCategory(category).join(', ')}',
                                textDirection: TextDirection.ltr,
                                style: theme.textTheme.bodySmall,
                              ),
                            ),
                          ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            CalmCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    value: _encryptExport,
                    onChanged: _busy
                        ? null
                        : (value) => setState(() => _encryptExport = value),
                    title: const Text('تشفير النسخة بكلمة مرور'),
                    subtitle: const Text(
                        'AES-256-GCM مع اشتقاق مفتاح PBKDF2-HMAC-SHA256'),
                  ),
                  if (_encryptExport) ...[
                    TextField(
                      controller: _passwordController,
                      obscureText: true,
                      enableSuggestions: false,
                      autocorrect: false,
                      textDirection: TextDirection.ltr,
                      decoration: const InputDecoration(
                        labelText: 'كلمة المرور (12 محرفاً على الأقل)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _confirmPasswordController,
                      obscureText: true,
                      enableSuggestions: false,
                      autocorrect: false,
                      textDirection: TextDirection.ltr,
                      decoration: const InputDecoration(
                        labelText: 'تأكيد كلمة المرور',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'لا تحفظ كلمة المرور داخل النسخة أو التطبيق. إذا نسيتها فلن يمكن فك التشفير أو استعادتها.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            SwitchListTile.adaptive(
              contentPadding: const EdgeInsets.symmetric(horizontal: 10),
              value: _reminderEnabled,
              onChanged: _busy
                  ? null
                  : (value) async {
                      setState(() => _reminderEnabled = value);
                      await BackupService.setReminderEnabled(value);
                    },
              title: const Text('تذكير اختياري داخل شاشة النسخ'),
              subtitle: const Text(
                'يعرض التنبيه هنا بعد ٧ أيام عند فتح الشاشة. لا يرسل إشعارًا بعد إغلاق التطبيق.',
              ),
            ),
            if (_loadedBackupInfo)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: CalmCard(
                  child: Row(children: [
                    Icon(
                      _reminderEnabled && BackupService.isDue(_lastBackup)
                          ? Icons.warning_amber_rounded
                          : Icons.check_circle_outline_rounded,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(_lastBackup == null
                          ? 'لم تصدّر نسخة بعد.'
                          : _reminderEnabled && BackupService.isDue(_lastBackup)
                              ? 'مرّ أسبوع أو أكثر على آخر نسخ ناجح (${_lastBackup!.year}-${_lastBackup!.month}-${_lastBackup!.day}).'
                              : 'آخر نسخ ناجح: ${_lastBackup!.year}-${_lastBackup!.month}-${_lastBackup!.day}'),
                    ),
                  ]),
                ),
              ),
            FilledButton.icon(
              onPressed: _busy || _selectedCategories.isEmpty ? null : _export,
              icon: const Icon(Icons.copy_all_rounded),
              label: Text(_encryptExport
                  ? 'إنشاء نسخة مشفّرة ونسخها'
                  : 'إنشاء نسخة ونسخها'),
              style: FilledButton.styleFrom(minimumSize: const Size(0, 50)),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _controller,
              minLines: 5,
              maxLines: 8,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(
                labelText: 'نص النسخة الاحتياطية للاستعادة',
                hintText: 'الصق هنا نص النسخة الاحتياطية للاستعادة',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : _paste,
                    icon: const Icon(Icons.content_paste_rounded),
                    label: const Text('لصق من الحافظة'),
                    style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _busy ? null : _import,
                    icon: const Icon(Icons.restore_rounded),
                    label: const Text('تحقق ومعاينة'),
                    style:
                        FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                  ),
                ),
              ],
            ),
            if (_busy) ...[
              const SizedBox(height: 14),
              const Center(child: CircularProgressIndicator()),
            ],
            if (_restoreReport != null) ...[
              const SizedBox(height: 14),
              BackupRestoreResultCard(
                key: _restoreResultKey,
                report: _restoreReport!,
                categories: _restoreCategories,
                onReturnToApp: () => Navigator.of(context).maybePop(),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
