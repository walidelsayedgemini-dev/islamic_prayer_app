import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:islamic_prayer_app/providers/audio_player_provider.dart';
import 'package:islamic_prayer_app/providers/settings_provider.dart';
import 'package:islamic_prayer_app/utils/audio_cache_helper.dart';
import 'package:islamic_prayer_app/widgets/audio_download_manager_sheet.dart';

class _TestAudioPlayer extends AudioPlayerProvider {
  _TestAudioPlayer({required super.downloadTrack});

  @override
  Future<int> getOfflineCacheBytes() async => 4096;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('download state reports queued, unknown-size progress, and complete',
      () async {
    final states = <AudioDownloadStatus>[];
    final player = AudioPlayerProvider(
      downloadTrack: (key, url, {onProgress}) async {
        await Future<void>.delayed(const Duration(milliseconds: 130));
        onProgress?.call(const AudioDownloadProgress(
          receivedBytes: 512,
          totalBytes: null,
        ));
        await Future<void>.delayed(const Duration(milliseconds: 130));
        onProgress?.call(const AudioDownloadProgress(
          receivedBytes: 1024,
          totalBytes: null,
        ));
        return '/tmp/$key.mp3';
      },
    );
    addTearDown(player.dispose);
    player.addListener(() {
      final state = player.downloadStateFor('track_unknown');
      if (state != null && (states.isEmpty || states.last != state.status)) {
        states.add(state.status);
      }
    });

    final future = player.downloadTrackForOffline(
      'track_unknown',
      'https://example.invalid/audio.mp3',
    );
    expect(
      player.downloadStateFor('track_unknown')?.status,
      AudioDownloadStatus.queued,
    );
    await future;

    expect(
        states,
        containsAllInOrder([
          AudioDownloadStatus.queued,
          AudioDownloadStatus.downloading,
          AudioDownloadStatus.complete,
        ]));
    final state = player.downloadStateFor('track_unknown');
    expect(state?.status, AudioDownloadStatus.complete);
    expect(state?.totalBytes, isNull);
    expect(state?.receivedBytes, 1024);
    expect(player.isTrackDownloaded('track_unknown'), isTrue);
  });

  test('failed download keeps an error and retry uses the original URL',
      () async {
    var attempts = 0;
    String? requestedUrl;
    final player = AudioPlayerProvider(
      downloadTrack: (key, url, {onProgress}) async {
        attempts++;
        requestedUrl = url;
        if (attempts == 1) throw StateError('offline in test');
        onProgress?.call(const AudioDownloadProgress(
          receivedBytes: 2048,
          totalBytes: 2048,
        ));
        return '/tmp/$key.mp3';
      },
    );
    addTearDown(player.dispose);

    final firstResult = await player.downloadTrackForOffline(
      'track_retry',
      'https://example.invalid/retry.mp3',
    );
    expect(firstResult, isFalse);
    expect(player.downloadStateFor('track_retry')?.status,
        AudioDownloadStatus.failed);
    expect(
        player.downloadFailureFor('track_retry'), contains('offline in test'));

    final retryResult = await player.retryDownload('track_retry');
    expect(retryResult, isTrue);
    expect(attempts, 2);
    expect(requestedUrl, 'https://example.invalid/retry.mp3');
    expect(player.downloadStateFor('track_retry')?.status,
        AudioDownloadStatus.complete);
  });

  testWidgets(
      'single-file delete asks for confirmation and cancellation is safe',
      (tester) async {
    final player = _TestAudioPlayer(
      downloadTrack: (key, url, {onProgress}) async {
        onProgress?.call(const AudioDownloadProgress(
          receivedBytes: 4096,
          totalBytes: 4096,
        ));
        return '/tmp/$key.mp3';
      },
    );
    addTearDown(player.dispose);
    await player.downloadTrackForOffline(
      'surah_qatami_002',
      'https://example.invalid/002.mp3',
    );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AudioPlayerProvider>.value(value: player),
          ChangeNotifierProvider(create: (_) => SettingsProvider()),
        ],
        child: MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => showAudioDownloadManagerSheet(context),
                    child: const Text('فتح'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('فتح'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('مركز التحميل بدون إنترنت ⬇️'), findsOneWidget);
    expect(find.text('مساعدة التنزيلات'), findsOneWidget);
    await tester.tap(find.text('تخطي'));
    await tester.pump(const Duration(milliseconds: 100));
    final delete = find.byTooltip('حذف هذا الملف');
    expect(delete, findsOneWidget);
    await tester.tap(delete);
    await tester.pump();
    expect(find.text('حذف الملف؟'), findsOneWidget);

    await tester.tap(find.text('إلغاء'));
    await tester.pump();
    expect(find.text('حذف الملف؟'), findsNothing);
    expect(player.isTrackDownloaded('surah_qatami_002'), isTrue);
    expect(player.downloadStateFor('surah_qatami_002')?.status,
        AudioDownloadStatus.complete);
    expect(tester.takeException(), isNull);
  });
}
