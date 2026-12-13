import 'package:flutter/material.dart';

import '../services/feature_help_store.dart';
import 'firdaws_modal_sheet.dart';

/// Compact, non-blocking first-use help for the three supported features.
///
/// Place this as a sibling above the screen's existing content. It renders a
/// prompt only until dismissed, then leaves a small [مساعدة] button in place
/// so the guidance can be reopened without changing the original action flow.
class FeatureHelp extends StatefulWidget {
  final FeatureHelpFeature feature;
  final FeatureHelpStore? store;
  final VoidCallback? onDismissed;

  const FeatureHelp({
    super.key,
    required this.feature,
    this.store,
    this.onDismissed,
  });

  /// Opens the shared details sheet on demand; it is never shown automatically.
  static Future<void> showDetails(
    BuildContext context,
    FeatureHelpFeature feature,
  ) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => FeatureHelpDetailsSheet(feature: feature),
    );
  }

  @override
  State<FeatureHelp> createState() => _FeatureHelpState();
}

class _FeatureHelpState extends State<FeatureHelp> {
  bool? _seen;
  bool _reopened = false;
  int _loadToken = 0;
  final FeatureHelpStore _defaultStore = FeatureHelpStore();
  FeatureHelpStore get _store => widget.store ?? _defaultStore;

  @override
  void initState() {
    super.initState();
    _loadSeen();
  }

  @override
  void didUpdateWidget(covariant FeatureHelp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.feature != widget.feature ||
        oldWidget.store != widget.store) {
      _seen = null;
      _reopened = false;
      _loadSeen();
    }
  }

  Future<void> _loadSeen() async {
    final token = ++_loadToken;
    final seen = await _store.hasSeen(widget.feature);
    if (!mounted || token != _loadToken) return;
    setState(() => _seen = seen);
  }

  Future<void> _dismiss() async {
    // Hide immediately after the local write resolves; an unavailable store
    // still leaves the current screen usable and will retry on the next mount.
    await _store.markSeen(widget.feature);
    if (!mounted) return;
    setState(() {
      _seen = true;
      _reopened = false;
    });
    widget.onDismissed?.call();
  }

  @override
  Widget build(BuildContext context) {
    if (_seen == null) return const SizedBox.shrink();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: _seen! && !_reopened
          ? _ReopenHelpButton(onPressed: () {
              setState(() => _reopened = true);
            })
          : _FirstUseHelpCard(
              feature: widget.feature,
              onDismiss: _dismiss,
              onDetails: () => FeatureHelp.showDetails(
                context,
                widget.feature,
              ),
            ),
    );
  }
}

class _FirstUseHelpCard extends StatelessWidget {
  final FeatureHelpFeature feature;
  final VoidCallback onDismiss;
  final VoidCallback onDetails;

  const _FirstUseHelpCard({
    required this.feature,
    required this.onDismiss,
    required this.onDetails,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final content = _FeatureHelpContent.forFeature(feature);

    return Semantics(
      container: true,
      label: 'مساعدة ${content.title}',
      child: Card(
        margin: const EdgeInsetsDirectional.only(top: 8, bottom: 10),
        elevation: 0,
        color: scheme.primaryContainer.withOpacity(.58),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: scheme.outlineVariant.withOpacity(.78)),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 360;
            return ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 190),
              child: SingleChildScrollView(
                padding: EdgeInsetsDirectional.fromSTEB(
                  compact ? 12 : 16,
                  10,
                  compact ? 8 : 12,
                  10,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: compact ? 34 : 38,
                          height: compact ? 34 : 38,
                          decoration: BoxDecoration(
                            color: scheme.primary.withOpacity(.12),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            content.icon,
                            size: compact ? 19 : 21,
                            color: scheme.primary,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                content.title,
                                softWrap: true,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  height: 1.3,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                content.summary,
                                softWrap: true,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                  height: 1.45,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: onDismiss,
                          tooltip: 'إغلاق المساعدة',
                          icon: const Icon(Icons.close_rounded),
                          iconSize: 19,
                          visualDensity: VisualDensity.compact,
                          constraints:
                              const BoxConstraints(minWidth: 44, minHeight: 44),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      alignment: WrapAlignment.start,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        TextButton.icon(
                          onPressed: onDetails,
                          icon:
                              const Icon(Icons.info_outline_rounded, size: 18),
                          label: const Text('عرض التفاصيل'),
                          style: TextButton.styleFrom(
                            minimumSize: const Size(44, 44),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                        ),
                        OutlinedButton(
                          onPressed: onDismiss,
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(44, 44),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                          ),
                          child: const Text('تخطي'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _ReopenHelpButton extends StatelessWidget {
  final VoidCallback onPressed;

  const _ReopenHelpButton({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Tooltip(
        message: 'إعادة فتح المساعدة',
        child: TextButton.icon(
          onPressed: onPressed,
          icon: const Icon(Icons.help_outline_rounded, size: 18),
          label: const Text('مساعدة'),
          style: TextButton.styleFrom(
            minimumSize: const Size(44, 44),
            padding: const EdgeInsetsDirectional.only(start: 4, end: 12),
          ),
        ),
      ),
    );
  }
}

/// The shared, on-demand details surface used by all three feature variants.
class FeatureHelpDetailsSheet extends StatelessWidget {
  final FeatureHelpFeature feature;

  const FeatureHelpDetailsSheet({super.key, required this.feature});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final content = _FeatureHelpContent.forFeature(feature);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: FirdawsModalSheet(
        title: 'مساعدة',
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(content.title, style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(content.summary, style: theme.textTheme.bodyMedium),
            const SizedBox(height: 16),
            ...content.details.map((detail) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.check_circle_outline_rounded,
                          size: 19, color: scheme.primary),
                      const SizedBox(width: 8),
                      Expanded(
                          child: Text(detail,
                              softWrap: true,
                              style: theme.textTheme.bodyMedium
                                  ?.copyWith(height: 1.45))),
                    ],
                  ),
                )),
          ],
        ),
      ),
    );
  }
}

class _FeatureHelpContent {
  final String title;
  final String summary;
  final IconData icon;
  final List<String> details;

  const _FeatureHelpContent({
    required this.title,
    required this.summary,
    required this.icon,
    required this.details,
  });

  factory _FeatureHelpContent.forFeature(FeatureHelpFeature feature) {
    switch (feature) {
      case FeatureHelpFeature.quranReader:
        return const _FeatureHelpContent(
          title: 'مساعدة القارئ',
          summary: 'مرّر الصفحة للقراءة، واستخدم شريط الأدوات للحفظ أو الصوت.',
          icon: Icons.menu_book_rounded,
          details: [
            'مرّر الصفحة للتنقل بين مواضع القراءة.',
            'افتح شريط الأدوات للوصول إلى الحفظ والصوت.',
          ],
        );
      case FeatureHelpFeature.tasbih:
        return const _FeatureHelpContent(
          title: 'مساعدة السبحة',
          summary:
              'اضغط زر العدّ لتسجيل التقدم، ويمكنك التراجع من أدوات التحكم.',
          icon: Icons.touch_app_rounded,
          details: [
            'اضغط منطقة العدّ لتحديث الرقم الحالي.',
            'استخدم أدوات التحكم للمراجعة أو بدء عدّ جديد.',
          ],
        );
      case FeatureHelpFeature.audioDownloads:
        return const _FeatureHelpContent(
          title: 'مساعدة التنزيلات',
          summary:
              'تابع الملفات على المنصات المدعومة؛ الصوت على الويب للبث المباشر فقط.',
          icon: Icons.download_rounded,
          details: [
            'على المنصات المدعومة، ابدأ أو أعد محاولة التنزيل من زر السهم.',
            'راجع حالة الملفات من قائمة الصوتيات.',
          ],
        );
    }
  }
}
