import 'dart:async';

import 'package:iris/features/downloads/domain/entities/download_item.dart';
import 'package:iris/features/downloads/domain/entities/download_queue_order.dart';
import 'package:iris/features/downloads/domain/entities/download_status.dart';
import 'package:iris/features/downloads/domain/entities/download_storage_usage.dart';
import 'package:iris/features/downloads/domain/entities/download_title.dart';
import 'package:iris/features/downloads/domain/entities/downloadable_file.dart';
import 'package:iris/features/downloads/domain/entities/prepared_download_source.dart';
import 'package:iris/features/downloads/domain/repositories/downloads_repository.dart';

class MockDownloadsRepository implements DownloadsRepository {
  static const _sourcePrefix = 'mock-source:';
  final StreamController<List<DownloadItem>> _controller =
      StreamController<List<DownloadItem>>.broadcast();
  final List<DownloadItem> _items = [];

  @override
  Future<DownloadStorageUsage> calculateStorageUsage() async {
    return const DownloadStorageUsage(cacheBytes: 0);
  }

  @override
  Future<bool> clearCache() async => true;

  @override
  Future<bool> delete({required String id}) async {
    _items.removeWhere((item) => item.id == id);
    _emit();
    return true;
  }

  @override
  Future<Set<String>> deleteMany({required Iterable<String> ids}) async {
    final failed = <String>{};
    for (final id in ids.toSet()) {
      if (!await delete(id: id)) failed.add(id);
    }
    return failed;
  }

  @override
  Future<void> disposePreparedSource({required String sourceToken}) async {}

  @override
  Future<List<int>> loadDownloadQualities({
    required PreparedDownloadSource source,
    Future<void>? cancelled,
  }) async => source.qualities;

  @override
  Future<DownloadItem> enqueueDownload({
    required PreparedDownloadSource source,
    required DownloadableFile file,
    required String animeId,
    required String animeTitle,
    required String sourceTitle,
    String animeRussian = '',
    String animeEnglish = '',
    String posterUrl = '',
    int? quality,
  }) async {
    final token = source.sourceToken;
    final magnet = token.startsWith(_sourcePrefix)
        ? token.substring(_sourcePrefix.length)
        : 'mock-magnet';
    final id = magnet == 'mock-magnet'
        ? 'mock-${file.index}'
        : 'mock-${downloadSourceKey(magnet)}-${file.index}';
    final existing = _items.where((item) => item.id == id).firstOrNull;
    if (existing != null) return existing;
    final item = DownloadItem(
      id: id,
      animeId: animeId,
      animeTitle: animeTitle,
      animeRussian: animeRussian,
      animeEnglish: animeEnglish,
      posterUrl: posterUrl,
      sourceTitle: sourceTitle,
      magnet: magnet,
      fileIndex: file.index,
      fileName: file.name,
      relativePath: file.relativePath,
      localPath: file.relativePath,
      totalBytes: file.size,
      downloadedBytes: file.size,
      downloadRateBytesPerSecond: 0,
      peers: 0,
      status: DownloadStatus.completed,
      createdAt: DateTime(2026),
      completedAt: DateTime(2026, 1, 2),
      quality: quality,
    );
    _items.add(item);
    _emit();
    return item;
  }

  @override
  Future<DownloadItem?> findCompletedById({required String id}) async {
    for (final item in _items) {
      if (item.id == id && item.status == DownloadStatus.completed) return item;
    }
    return null;
  }

  @override
  Future<void> pause({required String id}) =>
      _setStatus(id, DownloadStatus.paused);

  @override
  Future<PreparedDownloadSource> prepareSource({
    required String magnet,
    Future<void>? cancelled,
  }) async {
    return PreparedDownloadSource(
      sourceToken: '$_sourcePrefix$magnet',
      files: const [
        DownloadableFile(
          index: 0,
          name: 'episode-01.mkv',
          relativePath: 'episode-01.mkv',
          size: 734003200,
        ),
        DownloadableFile(
          index: 1,
          name: 'episode-02.mkv',
          relativePath: 'episode-02.mkv',
          size: 754974720,
        ),
      ],
    );
  }

  @override
  Future<void> resume({required String id}) =>
      _setStatus(id, DownloadStatus.queued);

  @override
  Future<void> retry({required String id}) =>
      _setStatus(id, DownloadStatus.queued);

  @override
  Future<void> downloadNext({required String id}) async {
    final index = _items.indexWhere(
      (item) => item.id == id && item.status == DownloadStatus.queued,
    );
    if (index < 0) return;
    _items.insert(0, _items.removeAt(index));
    _emit();
  }

  @override
  Future<void> reorderQueue({required List<String> ids}) async {
    final reordered = reorderQueuedDownloads(_items, ids);
    _items
      ..clear()
      ..addAll(reordered);
    _emit();
  }

  @override
  Stream<Map<int, DownloadItem>> watchSourceDownloads({
    required String magnet,
  }) {
    final key = downloadSourceKey(magnet);
    return watchDownloads().map(
      (items) => {
        for (final item in items)
          if (downloadSourceKey(item.magnet) == key) item.fileIndex: item,
      },
    );
  }

  @override
  Stream<List<DownloadItem>> watchDownloads() async* {
    yield List.of(_items);
    yield* _controller.stream;
  }

  Future<void> _setStatus(String id, DownloadStatus status) async {
    final index = _items.indexWhere((item) => item.id == id);
    if (index < 0) return;
    _items[index] = _items[index].copyWith(status: status);
    _emit();
  }

  void _emit() => _controller.add(List.of(_items));
}
