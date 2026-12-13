import 'package:flutter/material.dart';

import '../services/content_sharing_service.dart';

Future<void> showFirdawsShareSheet(
  BuildContext context,
  FirdawsShareContent content,
) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => _FirdawsShareSheet(content: content),
  );
}

class _FirdawsShareSheet extends StatefulWidget {
  final FirdawsShareContent content;

  const _FirdawsShareSheet({required this.content});

  @override
  State<_FirdawsShareSheet> createState() => _FirdawsShareSheetState();
}

class _FirdawsShareSheetState extends State<_FirdawsShareSheet> {
  bool _copying = false;
  bool _sharing = false;
  String? _message;

  Future<void> _copy() async {
    if (_copying || _sharing) return;
    setState(() => _copying = true);
    final copied = await ContentSharingService.copy(widget.content);
    if (!mounted) return;
    setState(() {
      _copying = false;
      _message = copied
          ? 'تم نسخ النص الكامل إلى الحافظة.'
          : 'تعذّر النسخ تلقائياً؛ حدّد النص يدوياً من المعاينة أدناه.';
    });
  }

  Future<void> _share() async {
    if (_copying || _sharing) return;
    setState(() {
      _sharing = true;
      _message = null;
    });
    final result = await ContentSharingService.share(widget.content);
    if (!mounted) return;
    setState(() {
      _sharing = false;
      _message = switch (result.status) {
        ContentShareStatus.shared => 'تم فتح المشاركة بنجاح.',
        ContentShareStatus.dismissed =>
          'أُغلقت نافذة المشاركة دون إرسال. يمكنك نسخ النص يدوياً.',
        ContentShareStatus.unavailable =>
          'المشاركة النظامية غير متاحة هنا. انسخ النص يدوياً من المعاينة.',
        ContentShareStatus.failed =>
          'تعذّرت المشاركة النظامية. لم يُرسل أو يُكتب شيء تلقائياً؛ انسخ النص يدوياً.',
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Material(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 18, 20, 16 + bottom),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'مشاركة المحتوى',
                        style: theme.textTheme.titleLarge
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    IconButton(
                      key: const ValueKey('share_sheet_close'),
                      tooltip: 'إغلاق',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                Text(
                  widget.content.title,
                  textAlign: TextAlign.right,
                  softWrap: true,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  key: const ValueKey('share_sheet_preview'),
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: theme.colorScheme.outlineVariant,
                    ),
                  ),
                  child: SelectableText(
                    widget.content.text,
                    textDirection: TextDirection.rtl,
                    textAlign: TextAlign.right,
                    style: theme.textTheme.bodyLarge?.copyWith(height: 1.9),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'المرجع: ${widget.content.normalizedReference}',
                  textAlign: TextAlign.right,
                  softWrap: true,
                  style: theme.textTheme.bodyMedium?.copyWith(height: 1.6),
                ),
                const SizedBox(height: 6),
                Text(
                  'المشاركة تنقل النص الكامل كما هو في البيانات المضمنة.',
                  textAlign: TextAlign.right,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const ValueKey('share_sheet_copy'),
                        onPressed: _copying || _sharing ? null : _copy,
                        icon: _copying
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.copy_rounded),
                        label: const Text('نسخ النص الكامل'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        key: const ValueKey('share_sheet_system'),
                        onPressed: _copying || _sharing ? null : _share,
                        icon: _sharing
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.ios_share_rounded),
                        label: const Text('مشاركة نظامية'),
                      ),
                    ),
                  ],
                ),
                if (_message != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _message!,
                    key: const ValueKey('share_sheet_status'),
                    textAlign: TextAlign.center,
                    softWrap: true,
                    style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
