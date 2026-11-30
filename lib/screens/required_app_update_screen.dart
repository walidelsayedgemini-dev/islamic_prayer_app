import 'package:flutter/material.dart';
import 'package:islamic_prayer_app/services/app_update_service.dart';
import 'package:url_launcher/url_launcher.dart';

class RequiredAppUpdateScreen extends StatelessWidget {
  const RequiredAppUpdateScreen({
    super.key,
    required this.status,
  });

  final AppUpdateStatus status;

  Future<void> _openUpdatePage(BuildContext context) async {
    final updateUri = status.updateUri;
    if (updateUri == null) return;

    try {
      final opened = await launchUrl(
        updateUri,
        mode: LaunchMode.externalApplication,
      );
      if (!opened && context.mounted) _showLaunchError(context);
    } catch (error) {
      debugPrint('Could not open the app update page: $error');
      if (context.mounted) _showLaunchError(context);
    }
  }

  void _showLaunchError(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
            'تعذّر فتح صفحة التحديث. تحقق من اتصال الإنترنت وحاول مرة أخرى.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return PopScope<Object?>(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.system_update_alt_rounded,
                          size: 56,
                          color: colors.primary,
                        ),
                        const SizedBox(height: 18),
                        Text(
                          'تحديث تطبيق الفردوس مطلوب',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'يتوفر إصدار جديد ولا يمكن متابعة استخدام التطبيق قبل تثبيته. بعد التحديث، افتح الفردوس مرة أخرى.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyLarge,
                        ),
                        const SizedBox(height: 20),
                        Text(
                          'الإصدار الحالي: ${status.currentVersionLabel}',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'الإصدار المطلوب: ${status.latestVersionLabel}',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 24),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: () => _openUpdatePage(context),
                            icon: const Icon(Icons.download_rounded),
                            label: const Text('تحديث التطبيق الآن'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
