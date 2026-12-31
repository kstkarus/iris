import 'package:iris/features/downloads/domain/entities/download_item.dart';
import 'package:iris/features/downloads/domain/entities/download_storage_usage.dart';
import 'package:iris/features/downloads/domain/entities/downloadable_file.dart';
import 'package:iris/features/downloads/domain/entities/prepared_download_source.dart';

abstract interface class DownloadsRepository {
  /// [cancelled] completes when the caller no longer wants the source; the
  /// preparation then stops and releases what it holds.
  Future<PreparedDownloadSource> prepareSource({
    required String magnet,
    Future<void>? cancelled,
  });

  Future<void> disposePreparedSource({required String sourceToken});

  /// Downloadable picture heights for an online [source], tallest first;
  /// empty for torrents or when the release offers no downloadable streams.
  Future<List<int>> loadDownloadQualities({
    required PreparedDownloadSource source,
    Future<void>? cancelled,
  });

  /// [quality] caps the picture height of an online episode (null: the
  /// best); a torrent file ignores it. The source stays prepared, so more
  /// of its files can be queued until it is disposed.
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
  });

  Stream<List<DownloadItem>> watchDownloads();

  /// The downloads of the torrent or online release [magnet], by file
  /// index, now and on every change.
  Stream<Map<int, DownloadItem>> watchSourceDownloads({required String magnet});

  Future<void> pause({required String id});

  Future<void> resume({required String id});

  Future<void> retry({required String id});

  /// Moves a queued file ahead of the other waiting files, without
  /// interrupting the current download. The order survives a restart.
  Future<void> downloadNext({required String id});

  /// Orders the waiting files without interrupting the active download.
  /// Missing or no longer queued ids are ignored; new arrivals follow them.
  /// The order is saved in the existing download registry.
  Future<void> reorderQueue({required List<String> ids});

  /// Returns false when the files could not be removed; the record is then
  /// kept, stopped if it was loading.
  Future<bool> delete({required String id});

  /// Removes these copies, keeping all of them out of the download queue
  /// until the operation finishes. Returns the ids that could not be removed.
  Future<Set<String>> deleteMany({required Iterable<String> ids});

  Future<DownloadItem?> findCompletedById({required String id});

  Future<DownloadStorageUsage> calculateStorageUsage();

  /// Removes temporary streaming data. Returns false when nothing could be
  /// cleared because a torrent is being streamed right now.
  Future<bool> clearCache();
}
