import 'package:flutter/material.dart';

import '../providers/settings_provider.dart';
import '../services/location_service.dart';

/// Compact location guard for prayer-time surfaces.
///
/// The home screen owns the city-picker flow; this widget only communicates
/// that provisional times are being shown and delegates the choice action.
class PrayerLocationStatus extends StatelessWidget {
  const PrayerLocationStatus({
    super.key,
    required this.settings,
    required this.onChooseCity,
  });

  final SettingsProvider settings;
  final VoidCallback onChooseCity;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: settings,
      builder: (context, _) {
        if (_hasTrustedConfirmation(settings)) {
          return const SizedBox.shrink();
        }
        return _UnconfirmedLocationCard(onChooseCity: onChooseCity);
      },
    );
  }

  bool _hasTrustedConfirmation(SettingsProvider value) {
    if (!value.hasConfirmedLocation) return false;
    if (!LocationService.areValidCoordinates(value.latitude, value.longitude)) {
      return false;
    }
    final city = value.cityName.trim();
    if (city.isEmpty || _containsAny(city, _provisionalLabels)) return false;
    final source = value.locationSourceLabel.trim();
    if (source.isEmpty || _containsAny(source, _provisionalLabels)) {
      return false;
    }
    return true;
  }

  static const _provisionalLabels = <String>[
    'لم تُحدّد',
    'لم تحدد',
    'غير مؤكدة',
    'مؤقتة',
    'جارٍ',
    'جاري',
    'تعذر',
    'فشل',
    'خطأ',
    'مرفوض',
  ];

  bool _containsAny(String value, List<String> labels) {
    return labels.any(value.contains);
  }
}

class _UnconfirmedLocationCard extends StatelessWidget {
  const _UnconfirmedLocationCard({required this.onChooseCity});
  final VoidCallback onChooseCity;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Card(
          margin: EdgeInsets.zero,
          color: scheme.surface,
          elevation: 1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: scheme.outlineVariant),
          ),
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.location_off_outlined, color: scheme.primary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'المواقيت مؤقتة حتى اختيار المدينة',
                          style: textTheme.titleMedium?.copyWith(
                            color: scheme.onSurface,
                            fontWeight: FontWeight.w700,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'اختر مدينتك لضبط المواقيت.',
                    softWrap: true,
                    style: textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                      height: 1.55,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: FilledButton.icon(
                      onPressed: onChooseCity,
                      style: FilledButton.styleFrom(
                          minimumSize: const Size(48, 48)),
                      icon: const Icon(Icons.location_city_outlined),
                      label: const Text('اختيار المدينة'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
