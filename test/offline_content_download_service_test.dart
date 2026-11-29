import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_prayer_app/services/offline_content_download_service.dart';
import 'package:islamic_prayer_app/services/offline_content_storage_io.dart';
import 'package:islamic_prayer_app/services/offline_content_storage_contract.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FailNextManifestStore extends FileOfflineContentStorage {
  _FailNextManifestStore({required super.rootDirectory});

  bool failNextWrite = false;

  @override
  Future<void> writeManifest(Map<String, OfflineContentRecord> entries) {
    if (failNextWrite) {
      failNextWrite = false;
      throw StateError('simulated manifest failure');
    }
    return super.writeManifest(entries);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory temporaryDirectory;
  late SharedPreferences preferences;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
    temporaryDirectory =
        await Directory.systemTemp.createTemp('firdaws-offline-');
  });

  tearDown(() async {
    if (await temporaryDirectory.exists()) {
      await temporaryDirectory.delete(recursive: true);
    }
  });

  OfflineContentDownloadService createService({int? maxBytes}) {
    final storage =
        FileOfflineContentStorage(rootDirectory: temporaryDirectory);
    return OfflineContentDownloadService.forTesting(
      storage: storage,
      preferencesProvider: () async => preferences,
      maxBytes: maxBytes ?? OfflineContentDownloadService.maxDownloadedBytes,
    );
  }

  Map<String, dynamic> bundle(String title) => {
        'title': title,
        'chapters': [
          {'text': 'نص عربي للتخزين دون اتصال'},
        ],
      };

  test('writes a versioned file and verifies its round-trip payload', () async {
    final service = createService();

    expect(
      await service.downloadContent(
          id: 'book_test', offlineBundleJson: bundle('كتاب')),
      isTrue,
    );
    expect(service.isDownloaded('book_test'), isTrue);
    expect(service.totalDownloadedBytes, greaterThan(0));

    final stored = await service.readOfflineBundle('book_test');
    expect(stored?['title'], 'كتاب');
    expect(stored?['offlineReady'], isTrue);
    expect(stored?['chapters'], isNotEmpty);

    final manifest = await FileOfflineContentStorage(
      rootDirectory: temporaryDirectory,
    ).loadManifest();
    expect(manifest['book_test']?.sha256, matches(RegExp(r'^[a-f0-9]{64}$')));
    expect(manifest['book_test']?.fileName, endsWith('.json'));
    service.dispose();
  });

  test('migrates legacy preference content before deleting old keys', () async {
    final legacyJson = jsonEncode(bundle('كتاب قديم'));
    SharedPreferences.setMockInitialValues({
      'firdaws_offline_downloads_index_v1': jsonEncode({
        'book_legacy': utf8.encode(legacyJson).length,
      }),
      'firdaws_offline_payload_v1_book_legacy': legacyJson,
    });
    preferences = await SharedPreferences.getInstance();
    final service = createService();

    await service.init();

    expect(service.isDownloaded('book_legacy'), isTrue);
    expect((await service.readOfflineBundle('book_legacy'))?['title'],
        'كتاب قديم');
    expect(
      preferences.getString('firdaws_offline_payload_v1_book_legacy'),
      isNull,
    );
    expect(
      preferences.getString('firdaws_offline_downloads_index_v1'),
      isNull,
    );
    service.dispose();
  });

  test('corrupt payload is not advertised as a valid download', () async {
    final service = createService();
    await service.downloadContent(
      id: 'story_integrity',
      offlineBundleJson: bundle('قصة'),
    );
    final manifest = await FileOfflineContentStorage(
      rootDirectory: temporaryDirectory,
    ).loadManifest();
    final record = manifest['story_integrity']!;
    await File('${temporaryDirectory.path}/${record.fileName}')
        .writeAsString('{broken');

    expect(await service.readOfflineBundle('story_integrity'), isNull);
    expect(service.isDownloaded('story_integrity'), isFalse);
    service.dispose();
  });

  test('quota rejects an item without removing existing selections', () async {
    final service = createService(maxBytes: 120);
    final first = await service.downloadContent(
      id: 'book_one',
      offlineBundleJson: {'title': 'قصير'},
    );
    final second = await service.downloadContent(
      id: 'book_two',
      offlineBundleJson: bundle('محتوى أطول يتجاوز الحد'),
    );

    expect(first, isTrue);
    expect(second, isFalse);
    expect(service.isDownloaded('book_one'), isTrue);
    expect(service.isDownloaded('book_two'), isFalse);
    service.dispose();
  });

  test('concurrent downloads preserve both manifest entries', () async {
    final service = createService();
    final results = await Future.wait([
      service.downloadContent(
        id: 'book_alpha',
        offlineBundleJson: bundle('الأول'),
      ),
      service.downloadContent(
        id: 'story_beta',
        offlineBundleJson: bundle('الثاني'),
      ),
    ]);

    expect(results, everyElement(isTrue));
    expect(service.downloadedIds, containsAll(['book_alpha', 'story_beta']));
    expect((await service.readOfflineBundle('book_alpha'))?['title'], 'الأول');
    expect((await service.readOfflineBundle('story_beta'))?['title'], 'الثاني');
    service.dispose();
  });

  test('removal updates the index and deletes the payload', () async {
    final service = createService();
    await service.downloadContent(
      id: 'book_remove',
      offlineBundleJson: bundle('إزالة'),
    );
    final before = await FileOfflineContentStorage(
      rootDirectory: temporaryDirectory,
    ).loadManifest();
    final fileName = before['book_remove']!.fileName;

    await service.removeDownload('book_remove');

    expect(service.isDownloaded('book_remove'), isFalse);
    expect(
        await File('${temporaryDirectory.path}/$fileName').exists(), isFalse);
    service.dispose();
  });

  test('failed replacement manifest keeps the previous valid copy', () async {
    final storage = _FailNextManifestStore(rootDirectory: temporaryDirectory);
    final service = OfflineContentDownloadService.forTesting(
      storage: storage,
      preferencesProvider: () async => preferences,
    );
    expect(
      await service.downloadContent(
        id: 'book_stable',
        offlineBundleJson: {'title': 'النسخة القديمة'},
      ),
      isTrue,
    );

    storage.failNextWrite = true;
    expect(
      await service.downloadContent(
        id: 'book_stable',
        offlineBundleJson: {'title': 'النسخة الجديدة ذات المحتوى الأطول'},
      ),
      isFalse,
    );
    expect(
      (await service.readOfflineBundle('book_stable'))?['title'],
      'النسخة القديمة',
    );
    service.dispose();
  });
}
