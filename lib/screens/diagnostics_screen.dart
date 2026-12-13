import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../services/notification_capabilities.dart';
import '../services/notification_service.dart';
import '../theme/firdaws_design.dart';
import '../widgets/calm_ui.dart';

enum DiagnosticsStatus { granted, denied, notDetermined, unknown, unsupported }

class DiagnosticsValue {
  const DiagnosticsValue(this.status, {this.detail});

  final DiagnosticsStatus status;
  final String? detail;

  String get label {
    switch (status) {
      case DiagnosticsStatus.granted:
        return 'ممنوح';
      case DiagnosticsStatus.denied:
        return 'مرفوض';
      case DiagnosticsStatus.notDetermined:
        return 'غير محدد';
      case DiagnosticsStatus.unknown:
        return 'غير معروف';
      case DiagnosticsStatus.unsupported:
        return 'غير مدعوم';
    }
  }
}

class AppRuntimeInfo {
  const AppRuntimeInfo({
    required this.version,
    required this.buildNumber,
    required this.platform,
  });

  final String version;
  final String buildNumber;
  final String platform;
}

class LocationDiagnostics {
  const LocationDiagnostics({
    required this.service,
    required this.permission,
    this.note,
  });

  final DiagnosticsValue service;
  final DiagnosticsValue permission;
  final String? note;
}

class NotificationDiagnostics {
  const NotificationDiagnostics({
    required this.capabilities,
    required this.permission,
    required this.note,
  });

  final NotificationPlatformCapabilities capabilities;
  final DiagnosticsValue permission;
  final String note;
}

/// Read-only runtime probes used by [DiagnosticsScreen].
///
/// Keeping these operations behind an interface makes the screen deterministic
/// in tests and prevents presentation code from ever requesting a permission.
abstract interface class DiagnosticsProbe {
  Future<AppRuntimeInfo> readAppRuntime();
  Future<LocationDiagnostics> readLocation();
  Future<NotificationDiagnostics> readNotifications();
}

class PlatformDiagnosticsProbe implements DiagnosticsProbe {
  const PlatformDiagnosticsProbe({
    this.packageInfoLoader,
    this.locationServiceLoader,
    this.locationPermissionLoader,
    this.notificationLoader,
    this.isWeb = kIsWeb,
    this.targetPlatform,
  });

  final Future<PackageInfo> Function()? packageInfoLoader;
  final Future<bool> Function()? locationServiceLoader;
  final Future<LocationPermission> Function()? locationPermissionLoader;
  final Future<ReminderNotificationAvailability> Function()? notificationLoader;
  final bool? isWeb;
  final TargetPlatform? targetPlatform;

  @override
  Future<AppRuntimeInfo> readAppRuntime() async {
    final web = isWeb ?? kIsWeb;
    final platform = targetPlatform ?? defaultTargetPlatform;
    final package = await (packageInfoLoader ?? PackageInfo.fromPlatform)();
    return AppRuntimeInfo(
      version: package.version,
      buildNumber: package.buildNumber,
      platform: _platformLabel(web, platform),
    );
  }

  @override
  Future<LocationDiagnostics> readLocation() async {
    final web = isWeb ?? kIsWeb;
    final platform = targetPlatform ?? defaultTargetPlatform;
    final locationSupported = web ||
        platform == TargetPlatform.android ||
        platform == TargetPlatform.iOS;
    if (!locationSupported) {
      return const LocationDiagnostics(
        service: DiagnosticsValue(DiagnosticsStatus.unsupported),
        permission: DiagnosticsValue(DiagnosticsStatus.unsupported),
        note: 'لا يملك تكامل التطبيق الحالي فحصاً للموقع على هذه المنصة.',
      );
    }

    try {
      final enabled =
          await (locationServiceLoader ?? Geolocator.isLocationServiceEnabled)()
              .timeout(
        const Duration(seconds: 3),
        onTimeout: () => throw TimeoutException('location service check'),
      );
      final permission =
          await (locationPermissionLoader ?? Geolocator.checkPermission)()
              .timeout(
        const Duration(seconds: 3),
        onTimeout: () => throw TimeoutException('location permission check'),
      );
      return LocationDiagnostics(
        service: DiagnosticsValue(
          enabled ? DiagnosticsStatus.granted : DiagnosticsStatus.denied,
          detail:
              enabled ? 'خدمة الموقع مفعّلة' : 'خدمة الموقع مغلقة من الجهاز',
        ),
        permission: _locationPermissionValue(permission),
        note: permission == LocationPermission.denied
            ? 'تعيد واجهة النظام حالة واحدة قبل طلب الإذن وبعد رفضه؛ لذلك تظهر هنا كغير محدد بدلاً من افتراض أنها ممنوحة.'
            : 'لم يُطلب إذن جديد؛ هذه قراءة للحالة الحالية فقط.',
      );
    } catch (_) {
      return const LocationDiagnostics(
        service: DiagnosticsValue(DiagnosticsStatus.unknown),
        permission: DiagnosticsValue(DiagnosticsStatus.unknown),
        note:
            'تعذر قراءة حالة الموقع من المنصة. لم يُطلب إذن ولم يُحصل على موقع.',
      );
    }
  }

  @override
  Future<NotificationDiagnostics> readNotifications() async {
    final web = isWeb ?? kIsWeb;
    final platform = targetPlatform ?? defaultTargetPlatform;
    final capabilities = NotificationPlatformCapabilities.forTarget(
      isWeb: web,
      targetPlatform: platform,
    );
    if (!capabilities.canCheckNotificationPermission) {
      return NotificationDiagnostics(
        capabilities: capabilities,
        permission: const DiagnosticsValue(DiagnosticsStatus.unsupported),
        note: capabilities.userNotice,
      );
    }

    try {
      final availability = await (notificationLoader ??
          NotificationService().checkReminderNotificationAvailability)();
      final permission = switch (availability) {
        ReminderNotificationAvailability.available => const DiagnosticsValue(
            DiagnosticsStatus.granted,
          ),
        ReminderNotificationAvailability.permissionDenied =>
          const DiagnosticsValue(DiagnosticsStatus.denied),
        ReminderNotificationAvailability.unsupportedWeb ||
        ReminderNotificationAvailability.unsupportedPlatform =>
          const DiagnosticsValue(DiagnosticsStatus.unsupported),
        ReminderNotificationAvailability.unknown => const DiagnosticsValue(
            DiagnosticsStatus.unknown,
          ),
      };
      return NotificationDiagnostics(
        capabilities: capabilities,
        permission: permission,
        note: capabilities.userNotice,
      );
    } catch (_) {
      return NotificationDiagnostics(
        capabilities: capabilities,
        permission: const DiagnosticsValue(DiagnosticsStatus.unknown),
        note: 'تعذر قراءة صلاحية الإشعارات. لم يُطلب إذن جديد.',
      );
    }
  }

  static DiagnosticsValue _locationPermissionValue(LocationPermission value) {
    switch (value) {
      case LocationPermission.always:
      case LocationPermission.whileInUse:
        return const DiagnosticsValue(DiagnosticsStatus.granted);
      case LocationPermission.deniedForever:
        return const DiagnosticsValue(DiagnosticsStatus.denied);
      case LocationPermission.denied:
        return const DiagnosticsValue(DiagnosticsStatus.notDetermined);
      case LocationPermission.unableToDetermine:
        return const DiagnosticsValue(DiagnosticsStatus.unknown);
    }
  }

  static String _platformLabel(bool web, TargetPlatform platform) {
    if (web) return 'الويب';
    switch (platform) {
      case TargetPlatform.android:
        return 'Android';
      case TargetPlatform.iOS:
        return 'iOS';
      case TargetPlatform.macOS:
        return 'macOS';
      case TargetPlatform.windows:
        return 'Windows';
      case TargetPlatform.linux:
        return 'Linux';
      case TargetPlatform.fuchsia:
        return 'Fuchsia';
    }
  }
}

class DiagnosticsScreen extends StatefulWidget {
  const DiagnosticsScreen({super.key, this.probe});

  final DiagnosticsProbe? probe;

  @override
  State<DiagnosticsScreen> createState() => _DiagnosticsScreenState();
}

class _DiagnosticsScreenState extends State<DiagnosticsScreen> {
  late final DiagnosticsProbe _probe =
      widget.probe ?? const PlatformDiagnosticsProbe();

  AppRuntimeInfo? _appRuntime;
  LocationDiagnostics? _location;
  NotificationDiagnostics? _notifications;
  Object? _appError;
  Object? _locationError;
  Object? _notificationError;
  bool _loading = true;
  int _refreshToken = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
  }

  Future<void> _refresh() async {
    final token = ++_refreshToken;
    if (mounted) setState(() => _loading = true);

    Future<void> readApp() async {
      try {
        final result = await _probe.readAppRuntime();
        if (!mounted || token != _refreshToken) return;
        setState(() {
          _appRuntime = result;
          _appError = null;
        });
      } catch (error) {
        if (!mounted || token != _refreshToken) return;
        setState(() => _appError = error);
      }
    }

    Future<void> readLocation() async {
      try {
        final result = await _probe.readLocation();
        if (!mounted || token != _refreshToken) return;
        setState(() {
          _location = result;
          _locationError = null;
        });
      } catch (error) {
        if (!mounted || token != _refreshToken) return;
        setState(() => _locationError = error);
      }
    }

    Future<void> readNotifications() async {
      try {
        final result = await _probe.readNotifications();
        if (!mounted || token != _refreshToken) return;
        setState(() {
          _notifications = result;
          _notificationError = null;
        });
      } catch (error) {
        if (!mounted || token != _refreshToken) return;
        setState(() => _notificationError = error);
      }
    }

    await Future.wait<void>([readApp(), readLocation(), readNotifications()]);
    if (mounted && token == _refreshToken) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return CalmPage(
      title: 'تشخيص التطبيق',
      subtitle:
          'قراءة آمنة لحالة النسخة والمنصة والصلاحيات، دون طلب إذن أو تحديد موقع.',
      actions: [
        FilledButton.icon(
          key: const ValueKey('diagnostics-refresh'),
          onPressed: _loading ? null : _refresh,
          icon: _loading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.refresh_rounded),
          label: const Text('تحديث'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildAppCard(context),
          const SizedBox(height: FirdawsSpace.lg),
          _buildLocationCard(context),
          const SizedBox(height: FirdawsSpace.lg),
          _buildNotificationCard(context),
          const SizedBox(height: FirdawsSpace.lg),
          _buildPrivacyNote(context),
        ],
      ),
    );
  }

  Widget _buildAppCard(BuildContext context) {
    final info = _appRuntime;
    return _DiagnosticCard(
      icon: Icons.info_outline_rounded,
      title: 'نسخة التطبيق والمنصة',
      child: info == null
          ? _buildLoadingOrError(
              context,
              _appError,
              'تعذر قراءة معلومات النسخة من النظام.',
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _DiagnosticRow(label: 'الإصدار', value: info.version),
                _DiagnosticRow(label: 'رقم البناء', value: info.buildNumber),
                _DiagnosticRow(label: 'المنصة', value: info.platform),
                if (_appError != null)
                  _buildInlineError(
                    context,
                    'تعذر تحديث معلومات النسخة حالياً.',
                  ),
              ],
            ),
    );
  }

  Widget _buildLocationCard(BuildContext context) {
    final info = _location;
    return _DiagnosticCard(
      icon: Icons.location_on_outlined,
      title: 'خدمات الموقع والصلاحية',
      child: info == null
          ? _buildLoadingOrError(
              context,
              _locationError,
              'تعذر قراءة حالة الموقع من النظام.',
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _DiagnosticStatusRow(label: 'خدمة الموقع', value: info.service),
                _DiagnosticStatusRow(
                  label: 'صلاحية الموقع',
                  value: info.permission,
                ),
                if (info.note != null) _buildNote(context, info.note!),
                if (_locationError != null)
                  _buildInlineError(context, 'تعذر تحديث حالة الموقع حالياً.'),
              ],
            ),
    );
  }

  Widget _buildNotificationCard(BuildContext context) {
    final info = _notifications;
    return _DiagnosticCard(
      icon: Icons.notifications_none_rounded,
      title: 'الإشعارات والتنبيه المحلي',
      child: info == null
          ? _buildLoadingOrError(
              context,
              _notificationError,
              'تعذر قراءة حالة الإشعارات من النظام.',
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _DiagnosticStatusRow(
                  label: 'صلاحية الإشعارات',
                  value: info.permission,
                ),
                _SupportRow(
                  label: 'التنبيهات المحلية',
                  supported: info.capabilities.supportsLocalNotifications,
                ),
                _SupportRow(
                  label: 'منبه الأذان الأصلي',
                  supported: info.capabilities.supportsNativeAdhanAlarm,
                ),
                _SupportRow(
                  label: 'المنبه الدقيق',
                  supported: info.capabilities.supportsExactAlarms,
                ),
                _buildNote(context, info.note),
                if (_notificationError != null)
                  _buildInlineError(
                    context,
                    'تعذر تحديث حالة الإشعارات حالياً.',
                  ),
              ],
            ),
    );
  }

  Widget _buildPrivacyNote(BuildContext context) {
    return CalmCard(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 14),
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.shield_outlined,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'هذه الصفحة لا تطلب أي إذن، ولا تحصل على إحداثيات، ولا ترسل تقارير أو تحليلات أو طلبات شبكة. استخدم زر «تحديث» صراحةً لإعادة قراءة الحالات فقط.',
              softWrap: true,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    height: 1.55,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingOrError(
    BuildContext context,
    Object? error,
    String message,
  ) {
    if (_loading && error == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: LinearProgressIndicator(minHeight: 3),
      );
    }
    return _buildInlineError(context, message);
  }

  Widget _buildNote(BuildContext context, String note) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Text(
        note,
        softWrap: true,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              height: 1.55,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
      ),
    );
  }

  Widget _buildInlineError(BuildContext context, String message) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Text(
        message,
        softWrap: true,
        style: Theme.of(context)
            .textTheme
            .bodySmall
            ?.copyWith(height: 1.45, color: scheme.error),
      ),
    );
  }
}

class _DiagnosticCard extends StatelessWidget {
  const _DiagnosticCard({
    required this.icon,
    required this.title,
    required this.child,
  });

  final IconData icon;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return CalmCard(
      padding: const EdgeInsets.all(FirdawsSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CalmIconBadge(icon, size: 42),
              const SizedBox(width: FirdawsSpace.md),
              Expanded(
                child: Text(
                  title,
                  softWrap: true,
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: FirdawsSpace.md),
          child,
        ],
      ),
    );
  }
}

class _DiagnosticRow extends StatelessWidget {
  const _DiagnosticRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label, softWrap: true)),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              softWrap: true,
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

class _DiagnosticStatusRow extends StatelessWidget {
  const _DiagnosticStatusRow({required this.label, required this.value});

  final String label;
  final DiagnosticsValue value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = switch (value.status) {
      DiagnosticsStatus.granted => scheme.primary,
      DiagnosticsStatus.denied => scheme.error,
      DiagnosticsStatus.notDetermined => scheme.tertiary,
      DiagnosticsStatus.unknown => scheme.onSurfaceVariant,
      DiagnosticsStatus.unsupported => scheme.onSurfaceVariant,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label, softWrap: true)),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value.label,
              softWrap: true,
              textAlign: TextAlign.end,
              style: TextStyle(color: color, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

class _SupportRow extends StatelessWidget {
  const _SupportRow({required this.label, required this.supported});

  final String label;
  final bool supported;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label, softWrap: true)),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              supported ? 'مدعوم' : 'غير مدعوم',
              textAlign: TextAlign.end,
              softWrap: true,
              style: TextStyle(
                color: supported ? scheme.primary : scheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
