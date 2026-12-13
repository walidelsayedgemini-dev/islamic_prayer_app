import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import '../models/backgrounds_500_catalog.dart';
import '../providers/data_saver_provider.dart';
import '../theme/firdaws_design.dart';

/// خدمة تخزين الصور فائقة الدقة 4K في قرص الجهاز مع عرض فوري للصور المحلية الاحتياطية أثناء التحميل أو دون نت
class Firdaws4KCacheService {
  Firdaws4KCacheService._();
  static final Firdaws4KCacheService instance = Firdaws4KCacheService._();

  final Map<String, File> _resolvedFiles = {};
  final Map<String, Future<File?>> _inFlight = {};
  final Map<String, DateTime> _failedCooldown = {};
  final Set<String> _knownMissingUrls = {};
  Directory? _cacheDir;

  static const Duration _retryCooldown = Duration(minutes: 5);

  Future<Directory?> _ensureDir() async {
    if (kIsWeb) return null;
    if (_cacheDir != null) return _cacheDir;
    try {
      final base = await getApplicationSupportDirectory();
      final dir =
          Directory('${base.path}${Platform.pathSeparator}firdaws_4k_cache');
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      _cacheDir = dir;
      return dir;
    } catch (_) {
      return null;
    }
  }

  String _safeKey(String url) {
    final h1 = url.codeUnits
        .fold<int>(5381, (a, b) => ((a << 5) + a + b) & 0x7fffffff);
    final h2 = url.length * 131;
    return 'img_${h1}_$h2.jpg';
  }

  File? cachedFileSync(String url) => _resolvedFiles[url];

  bool isInFailureCooldown(String url) {
    final last = _failedCooldown[url];
    if (last == null) return false;
    if (DateTime.now().difference(last) < _retryCooldown) {
      return true;
    }
    _failedCooldown.remove(url);
    return false;
  }

  Future<File?> getOrFetch(String url) {
    if (kIsWeb || url.trim().isEmpty) return Future.value(null);
    final mem = _resolvedFiles[url];
    if (mem != null) return Future.value(mem);

    final active = _inFlight[url];
    if (active != null) return active;

    final fut = _fetchInternal(url).whenComplete(() {
      _inFlight.remove(url);
    });
    _inFlight[url] = fut;
    return fut;
  }

  Future<File?> _fetchInternal(String url) async {
    try {
      final dir = await _ensureDir();
      if (dir == null) return null;
      final file = File('${dir.path}${Platform.pathSeparator}${_safeKey(url)}');
      if (await file.exists() && await file.length() > 1500) {
        _resolvedFiles[url] = file;
        _failedCooldown.remove(url);
        return file;
      }
      if (isInFailureCooldown(url)) {
        return null;
      }
      final resp = await http.get(
        Uri.parse(url),
        headers: const {'User-Agent': 'AlFirdawsApp/1.0 (https://github.com)'},
      ).timeout(const Duration(seconds: 6));
      if (resp.statusCode == 200 && resp.bodyBytes.length > 1500) {
        await file.writeAsBytes(resp.bodyBytes, flush: true);
        _resolvedFiles[url] = file;
        _failedCooldown.remove(url);
        return file;
      }
      _failedCooldown[url] = DateTime.now();
    } catch (_) {
      _failedCooldown[url] = DateTime.now();
    }
    return null;
  }

  void markNetworkError(String url) {
    _failedCooldown[url] = DateTime.now();
    _knownMissingUrls.add(url);
  }

  bool shouldSkipNetworkFetch(String url) {
    return isInFailureCooldown(url) && _knownMissingUrls.contains(url);
  }
}

/// عارض صور 4K ذكي ومرن: يعرض الصورة الحقيقية من الإنترنت (مع تخزين محلي على الأندرويد)، ويضمن ظهور الصورة الاحتياطية بسلاسة عند انقطاع الشبكة
class FirdawsResilientImage extends StatefulWidget {
  final String? networkUrl;
  final String fallbackAsset;
  final BoxFit fit;
  final AlignmentGeometry alignment;
  final double? width;
  final double? height;
  final FilterQuality filterQuality;
  final Widget Function(BuildContext context, Widget child)? frameBuilder;

  const FirdawsResilientImage({
    super.key,
    required this.networkUrl,
    required this.fallbackAsset,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.width,
    this.height,
    this.filterQuality = FilterQuality.medium,
    this.frameBuilder,
  });

  factory FirdawsResilientImage.entry(
    Background4KEntry entry, {
    Key? key,
    BoxFit fit = BoxFit.cover,
    double? width,
    double? height,
  }) {
    return FirdawsResilientImage(
      key: key,
      networkUrl: entry.url,
      fallbackAsset: entry.fallbackAsset,
      fit: fit,
      width: width,
      height: height,
    );
  }

  @override
  State<FirdawsResilientImage> createState() => _FirdawsResilientImageState();
}

class _FirdawsResilientImageState extends State<FirdawsResilientImage> {
  File? _diskFile;
  bool _netLoaded = false;

  ({int? width, int? height}) _decodeSize(BuildContext context) {
    final media = MediaQuery.of(context);
    final dpr = media.devicePixelRatio;
    final width = widget.width;
    final height = widget.height;

    int pixels(double logical) =>
        math.min(2048, math.max(1, (logical * dpr).round()));

    if (width != null &&
        width.isFinite &&
        width > 0 &&
        height != null &&
        height.isFinite &&
        height > 0) {
      return width >= height
          ? (width: pixels(width), height: null)
          : (width: null, height: pixels(height));
    }
    if (width != null && width.isFinite && width > 0) {
      return (width: pixels(width), height: null);
    }
    if (height != null && height.isFinite && height > 0) {
      return (width: null, height: pixels(height));
    }

    // Full-bleed backgrounds use the viewport's longest edge, capped below 4K.
    return media.size.width >= media.size.height
        ? (width: pixels(media.size.width), height: null)
        : (width: null, height: pixels(media.size.height));
  }

  @override
  void initState() {
    super.initState();
    _prepareDiskCache();
  }

  @override
  void didUpdateWidget(covariant FirdawsResilientImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.networkUrl != widget.networkUrl) {
      _diskFile = null;
      _netLoaded = false;
      _prepareDiskCache();
    }
  }

  void _prepareDiskCache() {
    final url = widget.networkUrl?.trim();
    if (url == null || url.isEmpty || kIsWeb) return;
    if (DataSaverProvider.shouldSuppressAutomaticRemoteMedia(url)) return;
    final syncFile = Firdaws4KCacheService.instance.cachedFileSync(url);
    if (syncFile != null) {
      _diskFile = syncFile;
      return;
    }
    Firdaws4KCacheService.instance.getOrFetch(url).then((file) {
      if (mounted && file != null) {
        setState(() => _diskFile = file);
      }
    });
  }

  Widget _buildAssetFallback(BuildContext context) {
    final decodeSize = _decodeSize(context);
    return Image.asset(
      widget.fallbackAsset,
      fit: widget.fit,
      alignment: widget.alignment,
      width: widget.width,
      height: widget.height,
      cacheWidth: decodeSize.width,
      cacheHeight: decodeSize.height,
      gaplessPlayback: true,
      filterQuality: widget.filterQuality,
      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final url = widget.networkUrl?.trim();
    final decodeSize = _decodeSize(context);
    final dataSaverEnabled =
        Provider.of<DataSaverProvider?>(context)?.isEnabled ??
            DataSaverProvider.isEnabledGlobally;
    final skipNet = url != null &&
        url.isNotEmpty &&
        (dataSaverEnabled ||
            Firdaws4KCacheService.instance.shouldSkipNetworkFetch(url));
    Widget media;

    if (!kIsWeb && _diskFile != null) {
      media = Stack(
        fit: StackFit.expand,
        children: [
          _buildAssetFallback(context),
          Image.file(
            _diskFile!,
            fit: widget.fit,
            alignment: widget.alignment,
            width: widget.width,
            height: widget.height,
            cacheWidth: decodeSize.width,
            cacheHeight: decodeSize.height,
            gaplessPlayback: true,
            filterQuality: widget.filterQuality,
            errorBuilder: (_, __, ___) => _buildAssetFallback(context),
          ),
        ],
      );
    } else if (url != null && url.isNotEmpty && !skipNet) {
      media = Stack(
        fit: StackFit.expand,
        children: [
          _buildAssetFallback(context),
          Image.network(
            url,
            fit: widget.fit,
            alignment: widget.alignment,
            width: widget.width,
            height: widget.height,
            cacheWidth: decodeSize.width,
            cacheHeight: decodeSize.height,
            gaplessPlayback: true,
            filterQuality: widget.filterQuality,
            headers: kIsWeb ? null : const {'User-Agent': 'AlFirdawsApp/1.0'},
            frameBuilder: (ctx, child, frame, wasSyncLoaded) {
              if (frame != null && !_netLoaded) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) setState(() => _netLoaded = true);
                });
              }
              return AnimatedOpacity(
                opacity: (frame != null || wasSyncLoaded) ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 200),
                child: child,
              );
            },
            errorBuilder: (_, __, ___) {
              Firdaws4KCacheService.instance.markNetworkError(url);
              return const SizedBox.shrink();
            },
          ),
        ],
      );
    } else {
      media = _buildAssetFallback(context);
    }

    if (widget.frameBuilder != null) {
      return widget.frameBuilder!(context, media);
    }
    return media;
  }
}

/// غلاف بطاقة عصري يعرض خلفية 4K حقيقية مع تدرج مقروئية حافظ لتباين النصوص العربية
class Firdaws4KCardShell extends StatelessWidget {
  final Background4KEntry backdrop;
  final Widget child;
  final bool isDark;
  final Color? borderColor;
  final double borderRadius;
  final double borderWidth;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final double imageOpacity;
  final VoidCallback? onTap;

  const Firdaws4KCardShell({
    super.key,
    required this.backdrop,
    required this.child,
    required this.isDark,
    this.borderColor,
    this.borderRadius = FirdawsRadius.card,
    this.borderWidth = 0.0,
    this.padding = FirdawsSpace.cardPadding,
    this.margin,
    this.imageOpacity = 0.52,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget box = Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(borderRadius),
          side: BorderSide(color: scheme.outlineVariant)),
      clipBehavior: Clip.antiAlias,
      child:
          InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
    );
    if (margin != null) box = Padding(padding: margin!, child: box);
    return box;
  }
}
