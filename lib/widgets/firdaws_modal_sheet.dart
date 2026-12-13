import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Reusable content for a calm, keyboard-aware modal bottom sheet.
///
/// The sheet owns its header and optional footer. Only [child] is allowed to
/// scroll when [scrollBody] is true, so the title, close action, and footer
/// remain reachable at all times.
class FirdawsModalSheet extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget child;
  final Widget? footer;
  final VoidCallback? onClose;
  final bool scrollBody;
  final double maxHeightFactor;
  final double maxWidth;

  const FirdawsModalSheet({
    super.key,
    required this.title,
    this.subtitle,
    required this.child,
    this.footer,
    this.onClose,
    this.scrollBody = true,
    this.maxHeightFactor = .86,
    this.maxWidth = 720,
  });

  double _resolvedHeightFactor() {
    if (!maxHeightFactor.isFinite) return .86;
    return maxHeightFactor.clamp(.45, .96).toDouble();
  }

  double _resolvedMaxWidth() {
    if (!maxWidth.isFinite || maxWidth <= 0) return 720;
    return maxWidth;
  }

  void _close(BuildContext context) {
    final callback = onClose;
    if (callback != null) {
      callback();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final media = MediaQuery.of(context);
    final viewInsetBottom = media.viewInsets.bottom.isFinite
        ? math.max(0.0, media.viewInsets.bottom).toDouble()
        : 0.0;
    final availableHeight =
        math.max(1.0, media.size.height - viewInsetBottom).toDouble();
    final maxHeight = availableHeight * _resolvedHeightFactor();
    final safeWidth = math
        .min(_resolvedMaxWidth(), math.max(1.0, media.size.width))
        .toDouble();
    final footerBottom = math.max(12.0, media.padding.bottom).toDouble();

    return Padding(
      padding: EdgeInsets.only(bottom: viewInsetBottom),
      child: SafeArea(
        top: true,
        bottom: false,
        left: true,
        right: true,
        child: Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: maxHeight,
              maxWidth: safeWidth,
              minWidth: 0,
            ),
            child: SizedBox(
              width: double.infinity,
              child: Material(
                color: scheme.surface,
                elevation: 10,
                shadowColor: scheme.shadow.withOpacity(.22),
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(28),
                  ),
                  side: BorderSide(color: scheme.outlineVariant),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _FirdawsModalHeader(
                      title: title,
                      subtitle: subtitle,
                      onClose: () => _close(context),
                    ),
                    Flexible(
                      fit: FlexFit.loose,
                      child: ClipRect(
                        child: scrollBody
                            ? SingleChildScrollView(
                                padding: const EdgeInsetsDirectional.fromSTEB(
                                  20,
                                  4,
                                  20,
                                  20,
                                ),
                                child: child,
                              )
                            : Padding(
                                padding: const EdgeInsetsDirectional.fromSTEB(
                                  20,
                                  4,
                                  20,
                                  20,
                                ),
                                child: child,
                              ),
                      ),
                    ),
                    if (footer != null)
                      _FirdawsModalFooter(
                        footer: footer!,
                        bottomPadding: footerBottom,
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

class _FirdawsModalHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final VoidCallback onClose;

  const _FirdawsModalHeader({
    required this.title,
    required this.subtitle,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(20, 10, 8, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsetsDirectional.only(top: 4, end: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      softWrap: true,
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: scheme.onSurface,
                        fontWeight: FontWeight.w700,
                        height: 1.28,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        subtitle!,
                        softWrap: true,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            SizedBox(
              width: 48,
              height: 48,
              child: IconButton(
                tooltip: 'إغلاق',
                onPressed: onClose,
                icon: const Icon(Icons.close_rounded),
                color: scheme.onSurfaceVariant,
                padding: EdgeInsets.zero,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FirdawsModalFooter extends StatelessWidget {
  final Widget footer;
  final double bottomPadding;

  const _FirdawsModalFooter({
    required this.footer,
    required this.bottomPadding,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Divider(height: 1, thickness: 1, color: scheme.outlineVariant),
        Padding(
          padding: EdgeInsetsDirectional.fromSTEB(20, 10, 20, bottomPadding),
          child: footer,
        ),
      ],
    );
  }
}
