import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/data_saver_provider.dart';

/// Opt-in control for suppressing automatic optional remote art/media requests.
/// The parent settings screen owns placement; this tile owns only its preference.
class DataSaverSettingsTile extends StatefulWidget {
  const DataSaverSettingsTile({super.key, this.provider});

  /// Supplying a provider is useful for small embedded surfaces and tests. In
  /// the app, the provider is normally resolved from the widget tree.
  final DataSaverProvider? provider;

  @override
  State<DataSaverSettingsTile> createState() => _DataSaverSettingsTileState();
}

class _DataSaverSettingsTileState extends State<DataSaverSettingsTile> {
  bool _saving = false;

  Future<void> _setEnabled(DataSaverProvider provider, bool enabled) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await provider.setEnabled(enabled);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = widget.provider;
    final enabled = provider == null
        ? context.watch<DataSaverProvider>().isEnabled
        : provider.isEnabled;
    return Semantics(
      container: true,
      label: 'توفير البيانات، ${enabled ? 'مفعّل' : 'متوقف'}',
      child: SwitchListTile.adaptive(
        contentPadding: EdgeInsets.zero,
        title: const Text('توفير البيانات'),
        subtitle: const Text(
          'يمنع تحميل الصور الفنية الكبيرة تلقائياً ويستخدم البدائل المحلية. '
          'لا يوقف قراءة القرآن أو الصوت المحفوظ، ولا يمنع التشغيل أو التنزيل الذي تبدأه بنفسك.',
          softWrap: true,
        ),
        value: enabled,
        onChanged: _saving
            ? null
            : (value) => _setEnabled(
                provider ?? context.read<DataSaverProvider>(),
                value,
              ),
      ),
    );
  }
}
