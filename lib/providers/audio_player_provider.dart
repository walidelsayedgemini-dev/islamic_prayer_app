import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import '../models/islamic_audio_data.dart';
import '../services/web_update_audio_bridge.dart';
import '../utils/audio_cache_helper.dart';

enum AudioCategory {
  quran,
  ruqyah,
  ibtihalat,
}

enum AudioDownloadStatus {
  queued,
  downloading,
  complete,
  failed,
}

class AudioDownloadState {
  final AudioDownloadStatus status;
  final double? progress;
  final int receivedBytes;
  final int? totalBytes;
  final String? errorMessage;

  const AudioDownloadState({
    required this.status,
    this.progress,
    this.receivedBytes = 0,
    this.totalBytes,
    this.errorMessage,
  });

  bool get hasKnownSize => totalBytes != null && totalBytes! > 0;

  AudioDownloadState copyWith({
    AudioDownloadStatus? status,
    double? progress,
    int? receivedBytes,
    int? totalBytes,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AudioDownloadState(
      status: status ?? this.status,
      progress: progress ?? this.progress,
      receivedBytes: receivedBytes ?? this.receivedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

typedef AudioTrackDownloader = Future<String?> Function(
  String cacheKey,
  String url, {
  void Function(AudioDownloadProgress progress)? onProgress,
});

class AudioPlayerProvider extends ChangeNotifier {
  AudioPlayerProvider({AudioTrackDownloader? downloadTrack})
      : _downloadTrack = downloadTrack ?? AudioCacheHelper.downloadTrack {
    WebUpdateAudioBridge.register();
    if (!kIsWeb && AudioCacheHelper.supportsOfflineFileCache) {
      unawaited(refreshDownloadedKeys());
    }
  }

  final AudioTrackDownloader _downloadTrack;

  AudioPlayer? _player;
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration>? _durSub;
  StreamSubscription<PlayerState>? _stateSub;
  StreamSubscription<void>? _completeSub;
  bool _listenersAttached = false;

  bool _isPlaying = false;
  bool _isLoading = false;
  bool _isOfflineSource = false;
  bool _hasLoadedSource = false;
  Duration _position = Duration.zero;
  Duration _duration = const Duration(minutes: 5);

  String _currentTitle = "سورة الفاتحة";
  String _currentSubTitle = "الشيخ ناصر القطامي";
  String? _currentAudioId;
  String? _currentCacheKey;
  int? _currentSurahNumber;
  SurahAudioItem? _currentSurah;
  String? _errorMessage;

  AudioCategory _activeCategory = AudioCategory.quran;
  ReciterInfo _selectedReciter = IslamicAudioLibrary.reciters.first;
  bool _isLooping = false;
  int _playRequestToken = 0;

  final Set<String> _downloadedKeys = <String>{};
  final Map<String, AudioDownloadState> _downloadStates =
      <String, AudioDownloadState>{};
  final Map<String, String> _downloadUrls = <String, String>{};
  Future<void> Function()? _replayLastTrack;

  bool _isBatchDownloading = false;
  bool _batchCancelRequested = false;
  int _batchCompleted = 0;
  int _batchTotal = 0;
  int? _batchCurrentSurah;

  bool get isPlaying => _isPlaying;
  bool get isLoading => _isLoading;
  bool get isOfflineSource => _isOfflineSource;
  Duration get position => _position;
  Duration get duration => _duration;
  String get currentTitle => _currentTitle;
  String get currentSubTitle => _currentSubTitle;
  String? get currentAudioId => _currentAudioId;
  int? get currentSurahNumber => _currentSurahNumber;
  AudioCategory get activeCategory => _activeCategory;
  ReciterInfo get selectedReciter => _selectedReciter;
  bool get isLooping => _isLooping;
  String? get errorMessage => _errorMessage;
  bool get supportsOfflineDownload => AudioCacheHelper.supportsOfflineFileCache;
  bool get isBatchDownloading => _isBatchDownloading;
  int get batchCompleted => _batchCompleted;
  int get batchTotal => _batchTotal;
  int? get batchCurrentSurah => _batchCurrentSurah;
  int get downloadedCount => _downloadedKeys.length;

  double get progressRatio {
    if (_duration.inMilliseconds <= 0) return 0.0;
    return (_position.inMilliseconds / _duration.inMilliseconds)
        .clamp(0.0, 1.0);
  }

  bool isTrackDownloaded(String cacheKey) => _downloadedKeys.contains(cacheKey);

  bool isSurahOfflineReady(int surahNumber) {
    if (IslamicAudioLibrary.getBundledSurahAsset(
            _selectedReciter.id, surahNumber) !=
        null) {
      return true;
    }
    final key =
        IslamicAudioLibrary.surahCacheKey(_selectedReciter.id, surahNumber);
    return _downloadedKeys.contains(key);
  }

  bool isItemOfflineReady(String id, String? localAsset) {
    if (localAsset != null && localAsset.isNotEmpty) return true;
    return _downloadedKeys.contains(id);
  }

  AudioDownloadState? downloadStateFor(String cacheKey) =>
      _downloadStates[cacheKey];

  double? downloadProgressFor(String cacheKey) {
    final state = _downloadStates[cacheKey];
    if (state == null ||
        (state.status != AudioDownloadStatus.queued &&
            state.status != AudioDownloadStatus.downloading)) {
      return null;
    }
    return state.progress;
  }

  String? downloadFailureFor(String cacheKey) =>
      _downloadStates[cacheKey]?.errorMessage;

  int? downloadedBytesFor(String cacheKey) =>
      _downloadStates[cacheKey]?.receivedBytes;

  Future<void> refreshDownloadedKeys() async {
    try {
      final keys = await AudioCacheHelper.listCachedTrackKeys();
      _downloadedKeys
        ..clear()
        ..addAll(keys);
      for (final key in keys) {
        _downloadStates.putIfAbsent(
          key,
          () => const AudioDownloadState(status: AudioDownloadStatus.complete),
        );
      }
      notifyListeners();
    } catch (_) {}
  }

  void clearError() {
    if (_errorMessage != null) {
      _errorMessage = null;
      notifyListeners();
    }
  }

  AudioPlayer? _ensurePlayer() {
    try {
      _player ??= AudioPlayer();
      if (!_listenersAttached) {
        _listenersAttached = true;
        _posSub = _player!.onPositionChanged.listen((pos) {
          _position = pos;
          notifyListeners();
        });
        _durSub = _player!.onDurationChanged.listen((dur) {
          if (dur > Duration.zero) {
            _duration = dur;
            notifyListeners();
          }
        });
        _stateSub = _player!.onPlayerStateChanged.listen((state) {
          final playingNow = state == PlayerState.playing;
          if (playingNow) {
            _isLoading = false;
            _errorMessage = null;
          }
          _isPlaying = playingNow;
          WebUpdateAudioBridge.setAudioPlaying(_isPlaying);
          notifyListeners();
        });
        _completeSub = _player!.onPlayerComplete.listen((_) {
          if (!_isLooping) {
            _isPlaying = false;
            WebUpdateAudioBridge.setAudioPlaying(false);
            _position = _duration;
            notifyListeners();
          }
        });
      }
      return _player;
    } catch (e) {
      debugPrint('AudioPlayer init skipped: $e');
      return null;
    }
  }

  Future<void> selectReciter(ReciterInfo reciter) async {
    _selectedReciter = reciter;
    if (_activeCategory == AudioCategory.quran && _currentSurah != null) {
      await playSurah(_currentSurah!);
    } else {
      notifyListeners();
    }
  }

  Future<void> playSurah(SurahAudioItem surah) async {
    _activeCategory = AudioCategory.quran;
    _currentSurah = surah;
    _currentSurahNumber = surah.number;
    _currentAudioId = "surah_${surah.number}";
    _currentTitle = "سورة ${surah.nameArabic}";
    _currentSubTitle =
        "${_selectedReciter.name} • ${surah.isMakki ? 'مكية' : 'مدنية'} (${surah.versesCount} آية)";

    final cacheKey =
        IslamicAudioLibrary.surahCacheKey(_selectedReciter.id, surah.number);
    final localAsset = IslamicAudioLibrary.getBundledSurahAsset(
        _selectedReciter.id, surah.number);
    final streamUrl =
        IslamicAudioLibrary.getSurahUrl(_selectedReciter.id, surah.number);
    final estDur = _parseDuration(surah.defaultDuration);

    _replayLastTrack = () => playSurah(surah);
    await _playResolvedTrack(
      cacheKey: cacheKey,
      localAsset: localAsset,
      streamUrl: streamUrl,
      estimatedDuration: estDur,
    );
  }

  Future<void> playSurahByNumber(int surahNumber) async {
    final surah = IslamicAudioLibrary.getSurahByNumber(surahNumber);
    if (surah != null) {
      await playSurah(surah);
    }
  }

  Future<void> playRuqyah(RuqyahAudioItem ruqyah) async {
    _activeCategory = AudioCategory.ruqyah;
    _currentSurah = null;
    _currentSurahNumber = null;
    _currentAudioId = ruqyah.id;
    _currentTitle = ruqyah.title;
    _currentSubTitle = "${ruqyah.reciter} • ${ruqyah.purpose}";
    _replayLastTrack = () => playRuqyah(ruqyah);

    await _playResolvedTrack(
      cacheKey: ruqyah.id,
      localAsset: ruqyah.localAsset,
      streamUrl: ruqyah.streamUrl,
      estimatedDuration: _parseDuration(ruqyah.duration),
    );
  }

  Future<void> playIbtihal(IbtihalAudioItem ibtihal) async {
    _activeCategory = AudioCategory.ibtihalat;
    _currentSurah = null;
    _currentSurahNumber = null;
    _currentAudioId = ibtihal.id;
    _currentTitle = ibtihal.title;
    _currentSubTitle = "${ibtihal.reciter} • ${ibtihal.maqam}";
    _replayLastTrack = () => playIbtihal(ibtihal);

    await _playResolvedTrack(
      cacheKey: ibtihal.id,
      localAsset: ibtihal.localAsset,
      streamUrl: ibtihal.streamUrl,
      estimatedDuration: _parseDuration(ibtihal.duration),
    );
  }

  Future<void> _playResolvedTrack({
    required String cacheKey,
    required String? localAsset,
    required String streamUrl,
    required Duration estimatedDuration,
  }) async {
    final token = ++_playRequestToken;
    _currentCacheKey = cacheKey;
    _duration = estimatedDuration;
    _position = Duration.zero;
    _isLoading = true;
    _isPlaying = false;
    _hasLoadedSource = false;
    _errorMessage = null;
    notifyListeners();

    final player = _ensurePlayer();
    if (player == null) {
      _isLoading = false;
      _errorMessage = "مشغل الصوت غير متاح في بيئة الاختبار الحالية";
      WebUpdateAudioBridge.setAudioPlaying(false);
      notifyListeners();
      return;
    }

    try {
      await player.stop();
      await player
          .setReleaseMode(_isLooping ? ReleaseMode.loop : ReleaseMode.release);

      if (token != _playRequestToken) return;

      final cachedFilePath =
          await AudioCacheHelper.getExistingFilePath(cacheKey);
      if (token != _playRequestToken) return;

      if (cachedFilePath != null) {
        _isOfflineSource = true;
        _downloadedKeys.add(cacheKey);
        await player.play(DeviceFileSource(cachedFilePath));
        _hasLoadedSource = true;
        _isLoading = false;
        _isPlaying = true;
        WebUpdateAudioBridge.setAudioPlaying(true);
        notifyListeners();
        return;
      }

      if (localAsset != null && localAsset.isNotEmpty) {
        try {
          _isOfflineSource = true;
          await player.play(AssetSource(localAsset));
          if (token != _playRequestToken) return;
          _hasLoadedSource = true;
          _isLoading = false;
          _isPlaying = true;
          WebUpdateAudioBridge.setAudioPlaying(true);
          notifyListeners();
          return;
        } catch (assetErr) {
          debugPrint('Asset fallback to stream for $localAsset: $assetErr');
        }
      }

      _isOfflineSource = false;
      await player.play(UrlSource(streamUrl));
      if (token != _playRequestToken) return;
      _hasLoadedSource = true;
      _isLoading = false;
      _isPlaying = true;
      WebUpdateAudioBridge.setAudioPlaying(true);
      notifyListeners();
    } catch (e) {
      if (token != _playRequestToken) return;
      debugPrint('Audio playback error ($streamUrl): $e');
      _isLoading = false;
      _isPlaying = false;
      WebUpdateAudioBridge.setAudioPlaying(false);
      _hasLoadedSource = false;
      _errorMessage =
          "تعذر تشغيل الصوت حالياً — تأكد من اتصال الإنترنت أو حمّل المقطع للاستماع بدون نت.";
      notifyListeners();
    }
  }

  Future<bool> downloadTrackForOffline(String cacheKey, String url) async {
    if (!AudioCacheHelper.supportsOfflineFileCache) {
      _errorMessage = "حفظ المقاطع بدون إنترنت متاح في تطبيق الأندرويد.";
      notifyListeners();
      return false;
    }
    final current = _downloadStates[cacheKey];
    if (current?.status == AudioDownloadStatus.queued ||
        current?.status == AudioDownloadStatus.downloading) {
      return false;
    }

    _downloadUrls[cacheKey] = url;
    _downloadStates[cacheKey] = const AudioDownloadState(
      status: AudioDownloadStatus.queued,
    );
    _errorMessage = null;
    notifyListeners();

    DateTime lastEmit = DateTime.now();
    var receivedBytes = 0;
    int? totalBytes;
    double? progress;
    try {
      // Yield once so callers can observe the real accepted/queued state.
      await Future<void>.value();
      _downloadStates[cacheKey] = const AudioDownloadState(
        status: AudioDownloadStatus.downloading,
      );
      notifyListeners();

      final path = await _downloadTrack(
        cacheKey,
        url,
        onProgress: (downloadProgress) {
          receivedBytes = downloadProgress.receivedBytes;
          totalBytes = downloadProgress.totalBytes;
          progress = downloadProgress.ratio;
          final now = DateTime.now();
          if (now.difference(lastEmit).inMilliseconds >= 120 ||
              progress == 1.0) {
            lastEmit = now;
            _downloadStates[cacheKey] = AudioDownloadState(
              status: AudioDownloadStatus.downloading,
              progress: progress,
              receivedBytes: receivedBytes,
              totalBytes: totalBytes,
            );
            notifyListeners();
          }
        },
      );
      if (path != null) {
        _downloadedKeys.add(cacheKey);
        _downloadStates[cacheKey] = AudioDownloadState(
          status: AudioDownloadStatus.complete,
          progress: 1.0,
          receivedBytes: receivedBytes,
          totalBytes: totalBytes,
        );
        if (_currentCacheKey == cacheKey) {
          _isOfflineSource = true;
        }
        notifyListeners();
        return true;
      }
      _downloadStates[cacheKey] = AudioDownloadState(
        status: AudioDownloadStatus.failed,
        receivedBytes: receivedBytes,
        totalBytes: totalBytes,
        errorMessage: 'لم يُنشأ ملف صالح للتحميل.',
      );
      notifyListeners();
      return false;
    } catch (e) {
      debugPrint('Offline download error ($cacheKey): $e');
      _downloadStates[cacheKey] = AudioDownloadState(
        status: AudioDownloadStatus.failed,
        progress: progress,
        receivedBytes: receivedBytes,
        totalBytes: totalBytes,
        errorMessage:
            'تعذر التحميل: ${e.toString().replaceFirst('Exception: ', '')}',
      );
      _errorMessage = "فشل تحميل المقطع للاستماع بدون إنترنت — حاول مرة أخرى.";
      notifyListeners();
      return false;
    }
  }

  Future<bool> retryDownload(String cacheKey) {
    final url = _downloadUrls[cacheKey];
    if (url == null || url.isEmpty) return Future<bool>.value(false);
    return downloadTrackForOffline(cacheKey, url);
  }

  /// تحميل دفعة سور متتابعة للاستماع بدون إنترنت دون تضخيم حجم التطبيق الأساسي
  Future<void> downloadSurahsBatch(
    List<int> surahNumbers, {
    String? reciterId,
  }) async {
    if (!supportsOfflineDownload || _isBatchDownloading) return;
    final targetReciter = reciterId ?? _selectedReciter.id;

    final pending = <int>[];
    for (final n in surahNumbers) {
      if (IslamicAudioLibrary.getBundledSurahAsset(targetReciter, n) != null) {
        continue;
      }
      final key = IslamicAudioLibrary.surahCacheKey(targetReciter, n);
      if (!_downloadedKeys.contains(key)) {
        pending.add(n);
      }
    }
    if (pending.isEmpty) return;

    _isBatchDownloading = true;
    _batchCancelRequested = false;
    _batchCompleted = 0;
    _batchTotal = pending.length;
    notifyListeners();

    for (final num in pending) {
      if (_batchCancelRequested) break;
      _batchCurrentSurah = num;
      notifyListeners();
      final key = IslamicAudioLibrary.surahCacheKey(targetReciter, num);
      final url = IslamicAudioLibrary.getSurahUrl(targetReciter, num);
      await downloadTrackForOffline(key, url);
      _batchCompleted++;
      notifyListeners();
    }

    _isBatchDownloading = false;
    _batchCurrentSurah = null;
    notifyListeners();
  }

  Future<void> downloadJuz30({String? reciterId}) {
    return downloadSurahsBatch(
      List<int>.generate(37, (i) => 78 + i),
      reciterId: reciterId,
    );
  }

  void cancelBatchDownload() {
    _batchCancelRequested = true;
    notifyListeners();
  }

  Future<void> deleteCachedTrack(String cacheKey) async {
    await AudioCacheHelper.deleteCachedTrack(cacheKey);
    _downloadedKeys.remove(cacheKey);
    _downloadStates.remove(cacheKey);
    _downloadUrls.remove(cacheKey);
    if (_currentCacheKey == cacheKey) {
      _isOfflineSource = false;
    }
    notifyListeners();
  }

  Future<void> clearAllOfflineCache() async {
    await AudioCacheHelper.clearAllCache();
    _downloadedKeys.clear();
    _downloadStates.clear();
    _downloadUrls.clear();
    _isOfflineSource = false;
    notifyListeners();
  }

  Future<int> getOfflineCacheBytes() {
    return AudioCacheHelper.getCacheSizeBytes();
  }

  Future<void> togglePlay() async {
    if (_isLoading) return;
    if (_isPlaying) {
      await pause();
      return;
    }

    final player = _ensurePlayer();
    if (player == null) return;

    try {
      if (_hasLoadedSource && _position < _duration) {
        await player.resume();
        _isPlaying = true;
        WebUpdateAudioBridge.setAudioPlaying(true);
        _errorMessage = null;
        notifyListeners();
      } else if (_replayLastTrack != null) {
        await _replayLastTrack!();
      }
    } catch (e) {
      if (_replayLastTrack != null) {
        await _replayLastTrack!();
      } else {
        _errorMessage = "تعذر استئناف التشغيل: $e";
        notifyListeners();
      }
    }
  }

  Future<void> pause() async {
    _isPlaying = false;
    WebUpdateAudioBridge.setAudioPlaying(false);
    notifyListeners();
    try {
      await _player?.pause();
    } catch (_) {}
  }

  Future<void> seekTo(double ratio) async {
    final safeRatio = ratio.clamp(0.0, 1.0);
    final newMs = (_duration.inMilliseconds * safeRatio).round();
    final target = Duration(milliseconds: newMs);
    _position = target;
    notifyListeners();
    try {
      await _player?.seek(target);
    } catch (_) {}
  }

  Future<void> seekForward10() async {
    final next = _position + const Duration(seconds: 10);
    final target = next > _duration ? _duration : next;
    _position = target;
    notifyListeners();
    try {
      await _player?.seek(target);
    } catch (_) {}
  }

  Future<void> seekRewind10() async {
    final prev = _position - const Duration(seconds: 10);
    final target = prev < Duration.zero ? Duration.zero : prev;
    _position = target;
    notifyListeners();
    try {
      await _player?.seek(target);
    } catch (_) {}
  }

  Future<void> toggleLoop() async {
    _isLooping = !_isLooping;
    notifyListeners();
    try {
      await _player?.setReleaseMode(
        _isLooping ? ReleaseMode.loop : ReleaseMode.release,
      );
    } catch (_) {}
  }

  Future<void> closePlayer() async {
    _playRequestToken++;
    _isPlaying = false;
    WebUpdateAudioBridge.setAudioPlaying(false);
    _isLoading = false;
    _hasLoadedSource = false;
    _currentAudioId = null;
    _currentSurah = null;
    _currentSurahNumber = null;
    _errorMessage = null;
    notifyListeners();
    try {
      await _player?.stop();
    } catch (_) {}
  }

  Duration _parseDuration(String text) {
    final parts = text.split(':');
    if (parts.length == 2) {
      final min = int.tryParse(parts[0]) ?? 5;
      final sec = int.tryParse(parts[1]) ?? 0;
      return Duration(minutes: min, seconds: sec);
    } else if (parts.length == 3) {
      final hr = int.tryParse(parts[0]) ?? 0;
      final min = int.tryParse(parts[1]) ?? 30;
      final sec = int.tryParse(parts[2]) ?? 0;
      return Duration(hours: hr, minutes: min, seconds: sec);
    }
    return const Duration(minutes: 5);
  }

  String formatDuration(Duration d) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final minutes = twoDigits(d.inMinutes.remainder(60));
    final seconds = twoDigits(d.inSeconds.remainder(60));
    if (d.inHours > 0) {
      return "${twoDigits(d.inHours)}:$minutes:$seconds";
    }
    return "$minutes:$seconds";
  }

  @override
  void dispose() {
    WebUpdateAudioBridge.setAudioPlaying(false);
    _posSub?.cancel();
    _durSub?.cancel();
    _stateSub?.cancel();
    _completeSub?.cancel();
    try {
      _player?.dispose();
    } catch (_) {}
    super.dispose();
  }
}
