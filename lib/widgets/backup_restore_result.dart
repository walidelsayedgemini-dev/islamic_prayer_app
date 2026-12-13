import 'package:flutter/material.dart';

import '../models/backup_bundle.dart';
import '../services/backup_service.dart';
import 'calm_ui.dart';

/// Persistent, in-page feedback for the last restore attempt.
///
/// The service report intentionally remains the source of truth: this widget
/// only renders its counts and rollback failures and never implies that
/// provider instances have already reloaded their preferences.
class BackupRestoreResultCard extends StatelessWidget {
  const BackupRestoreResultCard({
    super.key,
    required this.report,
    required this.categories,
    this.onReturnToApp,
  });

  final BackupRestoreReport report;
  final Set<BackupCategory> categories;
  final VoidCallback? onReturnToApp;

  bool get _isNoOp => report.succeeded && report.restoredCount == 0;

  String get _title {
    if (!report.succeeded) return 'تعذّرت الاستعادة';
    if (_isNoOp) return 'لم يحدث أي تغيير';
    return 'اكتملت الاستعادة';
  }

  IconData get _icon {
    if (!report.succeeded) return Icons.error_outline_rounded;
    if (_isNoOp) return Icons.info_outline_rounded;
    return Icons.check_circle_outline_rounded;
  }

  Color _statusColor(ColorScheme scheme) {
    if (!report.succeeded) return scheme.error;
    if (_isNoOp) return scheme.tertiary;
    return scheme.primary;
  }

  String _categoriesLabel() {
    if (categories.isEmpty) return 'لا توجد فئات تحتوي مفاتيح مستعادة.';
    return categories
        .map((category) => BackupBundle.categoryLabels[category]!)
        .join('، ');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final statusColor = _statusColor(scheme);
    final rollbackFailures = report.rollbackFailures;

    return CalmCard(
      color: Color.alphaBlend(
        statusColor.withOpacity(.07),
        scheme.surface,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(_icon, color: statusColor, size: 28),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _title,
                  softWrap: true,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: statusColor,
                    fontWeight: FontWeight.w700,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _ResultLine(
            label: 'عدد التفضيلات المستعادة',
            value: '${report.restoredCount}',
          ),
          const SizedBox(height: 6),
          _ResultLine(
            label: 'عدد المفاتيح التي تمت محاولتها',
            value: '${report.attemptedCount}',
          ),
          const SizedBox(height: 6),
          Text(
            'الفئات في هذه الاستعادة: ${_categoriesLabel()}',
            softWrap: true,
            style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
          ),
          if (_isNoOp) ...[
            const SizedBox(height: 10),
            Text(
              'لم تُستعد أي قيمة؛ لا تحتوي النسخة على بيانات قابلة للاستعادة. بقيت بياناتك الحالية دون تغيير.',
              softWrap: true,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.55,
              ),
            ),
          ],
          if (!report.succeeded) ...[
            const SizedBox(height: 10),
            Text(
              report.failure ?? 'لم يقدّم التقرير سبباً مفصلاً للفشل.',
              softWrap: true,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.error,
                height: 1.55,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              report.attemptedCount == 0
                  ? 'لم تبدأ كتابة البيانات؛ بقيت القيم الحالية دون تغيير.'
                  : report.rolledBack
                      ? 'لم تكتمل الاستعادة؛ أُعيدت القيم التي جرت محاولة تغييرها إلى حالتها السابقة.'
                      : 'لم يكتمل التراجع عن بعض القيم. أغلق التطبيق وافتحه لإعادة محاولة التعافي، ولا تبدأ استعادة جديدة الآن.',
              softWrap: true,
              style: theme.textTheme.bodySmall?.copyWith(height: 1.55),
            ),
          ],
          if (rollbackFailures.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              'مفاتيح تعذّر التراجع عنها (${rollbackFailures.length}):',
              softWrap: true,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.error,
                fontWeight: FontWeight.w700,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              rollbackFailures.join('، '),
              textDirection: TextDirection.ltr,
              softWrap: true,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.error,
                height: 1.5,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            _isNoOp || (!report.succeeded && report.attemptedCount == 0)
                ? 'لا تحتاج إلى إعادة فتح التطبيق؛ لم تتغير البيانات.'
                : 'قد تستمر بعض الشاشات في عرض البيانات القديمة. أغلق التطبيق وافتحه مجدداً لإظهار الحالة الفعلية؛ لم تتم إعادة تشغيل التطبيق تلقائياً.',
            softWrap: true,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.55,
            ),
          ),
          if (onReturnToApp != null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(
                onPressed: onReturnToApp,
                icon: const Icon(Icons.arrow_back_rounded),
                label: const Text('العودة إلى التطبيق'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ResultLine extends StatelessWidget {
  const _ResultLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      '$label: $value',
      softWrap: true,
      style: theme.textTheme.bodyMedium?.copyWith(
        fontWeight: FontWeight.w700,
        height: 1.45,
      ),
    );
  }
}
