import 'offline_content_storage_contract.dart';
import 'offline_content_storage_stub.dart'
    if (dart.library.io) 'offline_content_storage_io.dart' as platform;

export 'offline_content_storage_contract.dart';

OfflineContentStorage createOfflineContentStorage() =>
    platform.createOfflineContentStorage();
