import 'package:adhan/adhan.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/settings_provider.dart';
import '../services/prayer_reliability_labels.dart';
import '../widgets/calm_ui.dart';
import '../widgets/manual_city_picker.dart';
import '../widgets/paradise_ui.dart';

class PrayerSetupScreen extends StatefulWidget {
  const PrayerSetupScreen({super.key});

  @override
  State<PrayerSetupScreen> createState() => _PrayerSetupScreenState();
}

enum _NetworkConsentChoice { consent, manual, cancel }

class _PrayerSetupScreenState extends State<PrayerSetupScreen> {
  Future<void> _chooseCity(SettingsProvider settings) async {
    final city = await ManualCityPicker.show(
      context,
      selectedCityName: settings.cityName,
    );
    if (!mounted || city == null) return;
    settings.setManualLocation(city.latitude, city.longitude, city.name);
  }

  Future<void> _requestLocation(
    SettingsProvider settings, {
    bool allowNetworkFallback = false,
  }) async {
    final result = allowNetworkFallback
        ? await settings.confirmNetworkLocationConsentAndRefresh()
        : await settings.refreshCurrentLocation();
    if (!mounted) return;
    final message = result.succeeded
        ? 'تم تحديد موقعك: ${result.displayName}'
        : result.errorMessage ??
            'تعذر تحديد الموقع؛ يمكنك اختيار مدينة يدويًا.';
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _requestNetworkLocation(SettingsProvider settings) async {
    final choice = await showDialog<_NetworkConsentChoice>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('موافقة على التحديد عبر الشبكة'),
        content: const Text(
          'إذا تعذّر GPS، يستخدم هذا الخيار عنوان IP لدى ipwho.is أو ipapi.co لتقدير موقعك؛ وقد يكشف موقعك التقريبي وعنوان اتصالك. وللحصول على اسم المدينة بالعربية عند الحاجة، تُرسل الإحداثيات إلى BigDataCloud. لا يحدث هذا الإرسال في خيار GPS فقط. يمكنك رفض الشبكة واختيار مدينة يدويًا بدلاً منها.',
        ),
        actions: [
          TextButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(_NetworkConsentChoice.cancel),
            child: const Text('ليس الآن'),
          ),
          TextButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(_NetworkConsentChoice.manual),
            child: const Text('اختيار مدينة يدويًا'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(_NetworkConsentChoice.consent),
            child: const Text('أوافق على استخدام الشبكة'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (choice == _NetworkConsentChoice.manual) {
      await _chooseCity(settings);
    } else if (choice == _NetworkConsentChoice.consent) {
      await _requestLocation(settings, allowNetworkFallback: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: SingleChildScrollView(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Center(
                      child: CalmIconBadge(Icons.mosque_rounded, size: 52),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'لنهيّئ الفردوس ليومك',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'اختر مدينة أو طريقة تحديدها. يمكنك إكمال ذلك الآن أو لاحقًا.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 14),
                    ParadiseSection(
                      title: 'موقع ومواقيت الصلاة',
                      child: CalmCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              settings.hasConfirmedLocation
                                  ? 'المدينة المؤكدة: ${settings.cityName}'
                                  : 'المواقيت الحالية مؤقتة وغير مؤكدة حتى تختار مدينة أو ينجح تحديد GPS.',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: settings.hasConfirmedLocation
                                    ? scheme.primary
                                    : scheme.onSurfaceVariant,
                                height: 1.45,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'يظهر طلب إذن الموقع بعد ضغطك على «استخدم GPS فقط» ليحسب التطبيق مواقيت الصلاة حسب موقعك؛ لن يُطلب الإذن تلقائيًا.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                                height: 1.4,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'خيار GPS لا يستخدم عنوان IP ولا يرسل الإحداثيات لخدمة تحديد اسم المدينة.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                                height: 1.4,
                              ),
                            ),
                            const SizedBox(height: 8),
                            OutlinedButton.icon(
                              onPressed: settings.isDetectingLocation
                                  ? null
                                  : () => _requestLocation(settings),
                              icon: settings.isDetectingLocation
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.my_location_rounded),
                              label: Text(settings.isDetectingLocation
                                  ? 'جارٍ التحديد عبر GPS…'
                                  : 'استخدم GPS فقط'),
                            ),
                            TextButton.icon(
                              onPressed: () => _chooseCity(settings),
                              icon: const Icon(Icons.location_city_rounded),
                              label: const Text('اختيار مدينة يدويًا'),
                            ),
                            TextButton.icon(
                              onPressed: settings.isDetectingLocation
                                  ? null
                                  : () => _requestNetworkLocation(settings),
                              icon: const Icon(Icons.public_rounded),
                              label:
                                  const Text('تحديد عبر الشبكة بعد الموافقة'),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.info_outline_rounded,
                                  size: 18,
                                  color: scheme.primary,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'رفض إذن الموقع لا يمنع استخدام التطبيق: اختر مدينة يدويًا أو تابع بالمواقيت المؤقتة، ويمكنك تجربة GPS مجددًا في أي وقت.',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                      height: 1.4,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.notifications_none_rounded,
                                  size: 18,
                                  color: scheme.primary,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'إشعارات الصلاة اختيارية؛ لن نطلب إذنها أثناء الإعداد الأولي. يمكنك تفعيلها لاحقًا من إعدادات التنبيهات، ورفضها لا يمنعك من استخدام مواقيت الصلاة وبقية التطبيق.',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                      height: 1.4,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const Divider(height: 20),
                            Text(
                              'طريقة حساب الصلاة',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            DropdownButtonFormField<CalculationMethod>(
                              value: settings.calculationMethod,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                isDense: true,
                                helperMaxLines: 2,
                                helperText:
                                    'اختر الطريقة الأقرب لجدول مسجدك؛ ويمكنك تغييرها لاحقًا.',
                              ),
                              items: CalculationMethod.values
                                  .map(
                                    (method) => DropdownMenuItem(
                                      value: method,
                                      child: Text(
                                        PrayerReliabilityLabels.method(method),
                                      ),
                                    ),
                                  )
                                  .toList(growable: false),
                              onChanged: (value) {
                                if (value != null) {
                                  settings.setCalculationMethod(value);
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      onPressed: settings.completeFirstRunSetup,
                      icon: const Icon(Icons.arrow_forward_rounded),
                      label: const Text('ابدأ استخدام الفردوس'),
                    ),
                    TextButton(
                      onPressed: settings.completeFirstRunSetup,
                      child: const Text('المتابعة لاحقًا دون ضبط الآن'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
