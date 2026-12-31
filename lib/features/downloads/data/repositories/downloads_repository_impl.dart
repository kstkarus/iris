import 'dart:async';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:path/path.dart' as path;

import 'package:iris/shared/platform/download_foreground_service_adapter.dart';
import 'package:iris/features/downloads/data/adapters/libtorrent_download_engine_adapter.dart';
import 'package:iris/features/downloads/data/adapters/online_episode_downloader.dart';
import 'package:iris/features/downloads/data/datasources/download_registry_data_source.dart';
import 'package:iris/features/downloads/domain/entities/download_failure.dart';
import 'package:iris/features/downloads/domain/entities/download_item.dart';
import 'package:iris/features/downloads/domain/entities/download_queue_order.dart';
import 'package:iris/features/downloads/domain/entities/download_status.dart';
import 'package:iris/features/downloads/domain/entities/download_storage_usage.dart';
import 'package:iris/features/downloads/domain/entities/downloadable_file.dart';
import 'package:iris/features/downloads/domain/entities/prepared_download_source.dart';
import 'package:iris/features/downloads/domain/repositories/downloads_repository.dart';
import 'package:iris/shared/online/online_source_link.dart';
import 'package:iris/shared/storage/stream_cache_storage.dart';
import 'package:iris/shared/torrent/preparation_cancelled_exception.dart';
import 'package:iris/shared/torrent/torrent_activity_registry.dart';
import 'package:iris/shared/torrent/torrent_key.dart';
import 'package:iris/shared/torrent/video_file_extensions.dart';
import 'package:iris/shared/utils/serial_queue.dart';

const _posterBatchSize = 50;

/// Downloads torrent files through libtorrent and online episodes through
/// [OnlineEpisodeDownloader], one at a time from one queue.
class DownloadsRepositoryImpl implements DownloadsRepository {
  DownloadsRepositoryImpl({
    required LibtorrentDownloadEngineAdapter engine,
    required DownloadRegistryDataSource registry,
    required Directory downloadsDirectory,
    required DownloadForegroundServiceAdapter foregroundService,
    StreamCacheStorage? streamCache,
    TorrentActivityRegistry? activityRegistry,
    OnlineEpisodeDownloader? onlineDownloader,
    Future<Map<String, String>> Function(Set<String> animeIds)? posterLookup,
    DateTime Function() now = DateTime.now,
    Future<void> Function(Directory folder)? createMetadataFolder,
  }) : _engine = engine,
       _onlineDownloader = onlineDownloader,
       _posterLookup = posterLookup,
       _streamCache = streamCache,
       _activityRegistry = activityRegistry ?? TorrentActivityRegistry(),
       _registry = registry,
       _downloadsDirectory = downloadsDirectory,
       _foregroundService = foregroundService,
       _createMetadataFolder = createMetadataFolder ?? _createFolder,
       _now = now;

  final LibtorrentDownloadEngineAdapter _engine;

  /// Null where online episodes cannot be downloaded (mock setups).
  final OnlineEpisodeDownloader? _onlineDownloader;
  final Future<Map<String, String>> Function(Set<String> animeIds)?
  _posterLookup;
  final DownloadRegistryDataSource _registry;
  final Directory _downloadsDirectory;
  final DownloadForegroundServiceAdapter _foregroundService;
  final StreamCacheStorage? _streamCache;
  final TorrentActivityRegistry _activityRegistry;
  final DateTime Function() _now;
  // Creates the folder of a metadata-only torrent; a seam for tests.
  final Future<void> Function(Directory folder) _createMetadataFolder;
  final StreamController<List<DownloadItem>> _downloadsController =
      StreamController<List<DownloadItem>>.broadcast();
  final Map<String, _PreparedRuntime> _preparedSources = {};

  /// Online releases whose episodes a selection screen shows, by token.
  final Map<String, OnlineSourceLink> _preparedReleases = {};

  /// The active download when it is an online episode.
  OnlineDownloadTask? _onlineTask;
  Future<void>? _stoppingOnline;
  final Map<String, int> _torrentIdByDownloadId = {};
  // Downloads whose files are being removed; a queued start must skip them.
  final Set<String> _deletingIds = {};
  final Set<String> _posterLookupAttemptedIds = {};
  Future<void>? _posterBackfill;
  bool _posterLookupFailed = false;
  bool _posterRetryRequested = false;

  List<DownloadItem> _downloads = const [];
  StreamSubscription<Map<int, DownloadEngineTorrent>>? _engineSubscription;
  StreamSubscription<String>? _streamingStartedSubscription;
  StreamSubscription<String>? _streamingStoppedSubscription;
  Future<void>? _initialization;

  /// The foreground service stays up between queued items; see
  /// [_stopServiceUnlessQueued].
  bool _serviceKeptForQueue = false;
  Future<void>? _restoration;
  final _engineUpdates = SerialQueue();
  Timer? _persistTimer;
  bool _closing = false;
  bool _restored = false;
  bool _pumping = false;
  bool _pumpRequested = false;
  int _sourceSequence = 0;
  String? _activeDownloadId;
  bool _activeFilePrioritized = false;
  Completer<void>? _activeStartCancellation;
  int? _lastNotificationPercent;

  @override
  Future<DownloadStorageUsage> calculateStorageUsage() async {
    final cacheBytes = await _streamCache?.sizeBytes() ?? 0;
    return DownloadStorageUsage(
      cacheBytes: cacheBytes,
      cacheInUse: _activityRegistry.hasActiveStreaming,
    );
  }

  @override
  Future<bool> clearCache() async {
    final streamCache = _streamCache;
    if (streamCache == null || _activityRegistry.hasActiveStreaming) {
      return false;
    }
    return streamCache.clear();
  }

  Future<List<DownloadItem>> currentDownloads() async {
    await restore();
    return List<DownloadItem>.unmodifiable(_downloads);
  }

  @override
  Future<bool> delete({required String id}) async =>
      (await deleteMany(ids: [id])).isEmpty;

  @override
  Future<Set<String>> deleteMany({required Iterable<String> ids}) async {
    final pending = ids.toSet();
    if (pending.isEmpty) return {};
    await restore();
    final failed = pending.intersection(_deletingIds);
    pending.removeAll(failed);
    // Reserve the whole batch before stopping an active transfer can wake
    // the queue. A later selected episode must never start in between.
    _deletingIds.addAll(pending);
    try {
      for (final id in pending) {
        final item = _find(id);
        if (item == null) continue;
        if (!await _deleteFiles(item)) failed.add(id);
        await _commit();
      }
    } finally {
      _deletingIds.removeAll(pending);
      unawaited(_pumpQueue());
    }
    return failed;
  }

  Future<bool> _deleteFiles(DownloadItem item) async {
    final id = item.id;
    try {
      // The task must let go of its files before they can be removed.
      await _stopOnline(id);
      if (_releaseTorrent(id, deleteFiles: true)) {
        await _foregroundService.stop();
      }

      final directory = _downloadDirectory(id);
      if (await directory.exists() && _isInsideDownloadsRoot(directory.path)) {
        await directory.delete(recursive: true);
      }
      _downloads = _downloads.where((download) => download.id != id).toList();
      return true;
    } catch (error, stackTrace) {
      developer.log(
        'Unable to delete downloaded files.',
        name: 'iris.downloads.repository',
        error: error,
        stackTrace: stackTrace,
      );
      final current = _find(id) ?? item;
      // Keep failed copies available for another attempt, without leaving
      // a file in a loading state after its transfer was stopped.
      _replace(
        current.stopped(switch (current.status) {
          DownloadStatus.downloading ||
          DownloadStatus.queued => DownloadStatus.paused,
          final status => status,
        }),
      );
      return false;
    }
  }

  @override
  Future<void> disposePreparedSource({required String sourceToken}) async {
    if (_preparedReleases.remove(sourceToken) != null) return;
    final releasing = _releaseMetadataTorrent(sourceToken);
    // Drop the borrower before yielding: an owner must not transfer to it
    // while this disposal is waiting to resume.
    _preparedSources.remove(sourceToken);
    await releasing;
  }

  @override
  Future<void> downloadNext({required String id}) async {
    await restore();
    final item = _find(id);
    if (item == null ||
        item.status != DownloadStatus.queued ||
        _deletingIds.contains(id)) {
      return;
    }
    _downloads = [item, ..._downloads.where((other) => other.id != id)];
    await _commit();
    unawaited(_pumpQueue());
  }

  @override
  Future<void> reorderQueue({required List<String> ids}) async {
    await restore();
    _downloads = reorderQueuedDownloads(
      _downloads,
      ids,
      deletingIds: _deletingIds,
    );
    await _commit();
    unawaited(_pumpQueue());
  }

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
    await restore();
    final release = _preparedReleases[source.sourceToken];
    if (release != null) {
      return _enqueueEpisode(
        source: source,
        release: release,
        file: file,
        animeId: animeId,
        animeTitle: animeTitle,
        animeRussian: animeRussian,
        animeEnglish: animeEnglish,
        sourceTitle: sourceTitle,
        posterUrl: posterUrl,
        quality: quality,
      );
    }
    final runtime = _preparedSources[source.sourceToken];
    if (runtime == null) {
      throw StateError('Prepared download source is no longer available.');
    }
    if (!source.files.contains(file)) {
      throw ArgumentError.value(file, 'file', 'File is not in the source.');
    }

    final id = _createDownloadId(runtime.magnet, file.index);
    // By torrent and file, not id: an item queued before the hex and base32
    // keys were unified has a base32 id.
    final existing = _findFile(runtime.torrentKey, file.index);
    if (existing != null) {
      return _updatePoster(existing, posterUrl);
    }

    // The source stays with its selection screen, which may queue more of
    // its files; it holds no torrent by now, so they start at once.
    final directory = _downloadDirectory(id);
    await directory.create(recursive: true);
    final localPath = path.normalize(
      path.join(directory.path, file.relativePath),
    );
    if (!_isWithin(directory.path, localPath)) {
      throw const FileSystemException(
        'Torrent file path leaves its directory.',
      );
    }

    final item = DownloadItem(
      id: id,
      animeId: animeId,
      animeTitle: animeTitle,
      animeRussian: animeRussian,
      animeEnglish: animeEnglish,
      posterUrl: posterUrl,
      sourceTitle: sourceTitle,
      magnet: runtime.magnet,
      fileIndex: file.index,
      fileName: file.name,
      relativePath: file.relativePath,
      localPath: localPath,
      totalBytes: file.size,
      downloadedBytes: 0,
      downloadRateBytesPerSecond: 0,
      peers: 0,
      status: DownloadStatus.queued,
      createdAt: _now(),
    );
    // The same file queued twice at once: the first one stands.
    final added = _findFile(runtime.torrentKey, file.index);
    if (added != null) return _updatePoster(added, posterUrl);
    _downloads = [..._downloads, item];
    await _commit();
    unawaited(_pumpQueue());
    return item;
  }

  /// Queues episode [file] of an online [release]. Its video's name is
  /// known once its stream is: [DownloadItem.localPath] names the folder
  /// until then.
  Future<DownloadItem> _enqueueEpisode({
    required PreparedDownloadSource source,
    required OnlineSourceLink release,
    required DownloadableFile file,
    required String animeId,
    required String animeTitle,
    required String animeRussian,
    required String animeEnglish,
    required String sourceTitle,
    required String posterUrl,
    required int? quality,
  }) async {
    if (!source.files.contains(file)) {
      throw ArgumentError.value(file, 'file', 'File is not in the source.');
    }
    final id = onlineDownloadId(release, file.index);
    final existing = _find(id);
    if (existing != null) {
      return _updatePoster(existing, posterUrl);
    }

    final directory = _downloadDirectory(id);
    await directory.create(recursive: true);
    final item = DownloadItem(
      id: id,
      animeId: animeId,
      animeTitle: animeTitle,
      animeRussian: animeRussian,
      animeEnglish: animeEnglish,
      posterUrl: posterUrl,
      sourceTitle: sourceTitle,
      magnet: release.toString(),
      fileIndex: file.index,
      fileName: file.name,
      relativePath: '',
      localPath: directory.path,
      totalBytes: 0,
      downloadedBytes: 0,
      downloadRateBytesPerSecond: 0,
      peers: 0,
      status: DownloadStatus.queued,
      createdAt: _now(),
      quality: quality,
    );
    // The same episode queued twice at once: the first one stands.
    final added = _find(id);
    if (added != null) return _updatePoster(added, posterUrl);
    _downloads = [..._downloads, item];
    await _commit();
    unawaited(_pumpQueue());
    return item;
  }

  @override
  Future<DownloadItem?> findCompletedById({required String id}) async {
    await restore();
    final item = _find(id);
    if (item?.status != DownloadStatus.completed) return null;
    final file = File(item!.localPath);
    if (!await file.exists()) return null;
    return item;
  }

  @override
  Future<void> pause({required String id}) async {
    await restore();
    final item = _find(id);
    if (item == null ||
        _deletingIds.contains(id) ||
        item.status == DownloadStatus.completed ||
        item.status == DownloadStatus.failed ||
        item.status == DownloadStatus.paused) {
      return;
    }

    if (item.status != DownloadStatus.queued) {
      await _stopOnline(id);
      if (_deletingIds.contains(id)) return;
      if (_releaseTorrent(id, deleteFiles: false, pauseFirst: true)) {
        await _foregroundService.stop();
      }
    }
    final current = _find(id);
    if (current == null || current.status == DownloadStatus.completed) return;
    _replace(current.stopped(DownloadStatus.paused));
    await _commit();
    unawaited(_pumpQueue());
  }

  @override
  Future<PreparedDownloadSource> prepareSource({
    required String magnet,
    Future<void>? cancelled,
  }) async {
    if (magnet.trim().isEmpty) {
      throw ArgumentError.value(magnet, 'magnet', 'Magnet must not be empty.');
    }
    await restore();
    final token =
        'source-${++_sourceSequence}-${_now().microsecondsSinceEpoch}';
    final release = OnlineSourceLink.tryParse(magnet);
    if (release != null) return _prepareRelease(token, release, cancelled);
    await unlessCancelled(_ensureTorrentInitialized(), cancelled);
    final torrentKey = torrentKeyFromMagnet(magnet);
    // A player of the same torrent, also one that is still closing, owns the
    // native torrent and removes it with its files when it ends; an add now
    // would land on that torrent.
    await _untilNotStreaming(torrentKey, cancelled);
    // libtorrent maps a second add of the same info-hash onto the existing
    // torrent, so removing it later would kill the running download too.
    final heldTorrentId = _sharedTorrentId(torrentKey);
    final _PreparedRuntime runtime;
    if (heldTorrentId != null) {
      runtime = _PreparedRuntime.borrowed(
        torrentId: heldTorrentId,
        magnet: magnet,
        torrentKey: torrentKey,
      );
    } else {
      final directory = Directory(
        path.join(_downloadsDirectory.path, '.metadata', token),
      );
      await _createMetadataFolder(directory);
      try {
        // A player may have started on the torrent during the create.
        await _untilNotStreaming(torrentKey, cancelled);
      } catch (_) {
        await _deleteMetadataFolder(directory);
        rethrow;
      }
      // The awaits above may also have let a download of the same torrent
      // start. Nothing is awaited between this check and addMagnet.
      final lateHeldTorrentId = _sharedTorrentId(torrentKey);
      if (lateHeldTorrentId != null) {
        await _deleteMetadataFolder(directory);
        runtime = _PreparedRuntime.borrowed(
          torrentId: lateHeldTorrentId,
          magnet: magnet,
          torrentKey: torrentKey,
        );
      } else {
        final torrentId = _engine.addMagnet(
          magnet: magnet,
          savePath: directory.path,
          metadataOnly: true,
        );
        runtime = _PreparedRuntime(
          torrentId: torrentId,
          magnet: magnet,
          torrentKey: torrentKey,
          metadataDirectory: directory,
        );
      }
    }
    // Registered before the wait: a queued download of the same torrent must
    // not start while the metadata is still pending.
    _preparedSources[token] = runtime;
    try {
      await _waitForMetadata(runtime.torrentId, cancelled);
      // close() disposes the sources that are still pending.
      if (!_preparedSources.containsKey(token)) {
        throw const PreparationCancelledException();
      }
      final files = _downloadableFiles(runtime.torrentId);
      await _releaseMetadataTorrent(token);
      return PreparedDownloadSource(sourceToken: token, files: files);
    } catch (_) {
      await disposePreparedSource(sourceToken: token);
      rethrow;
    }
  }

  /// With the files read, the source has no use for its metadata torrent;
  /// held while the picker stays open, it would keep the files queued from
  /// that picker waiting until it closed (or forever, the app left on it).
  /// A picker of the same torrent still reading its files (one opened at
  /// the same time) takes it over instead, and lets it go in turn.
  Future<void> _releaseMetadataTorrent(String token) async {
    final runtime = _preparedSources[token];
    final directory = runtime?.metadataDirectory;
    if (runtime == null || directory == null) return;
    _preparedSources[token] = _PreparedRuntime.released(
      magnet: runtime.magnet,
      torrentKey: runtime.torrentKey,
    );
    for (final MapEntry(key: other, value: borrower)
        in _preparedSources.entries.toList()) {
      if (borrower.metadataDirectory == null &&
          borrower.torrentId == runtime.torrentId) {
        _preparedSources[other] = runtime;
        return;
      }
    }
    _engine.remove(runtime.torrentId, deleteFiles: true);
    await _deleteMetadataFolder(directory);
    // A queued download of the same torrent may have been waiting for it.
    unawaited(_pumpQueue());
  }

  /// The episodes of an online [release], as files to choose from.
  Future<PreparedDownloadSource> _prepareRelease(
    String token,
    OnlineSourceLink release,
    Future<void>? cancelled,
  ) async {
    final downloader = _onlineDownloader;
    if (downloader == null) {
      throw UnsupportedError('Online episodes cannot be downloaded here.');
    }
    final (:files, :qualities) = await unlessCancelled(
      downloader.episodes(release, includeQualities: false),
      cancelled,
    );
    if (files.isEmpty) {
      throw const FormatException('The release has no episodes.');
    }
    _preparedReleases[token] = release;
    return PreparedDownloadSource(
      sourceToken: token,
      files: List.unmodifiable(files),
      qualities: List.unmodifiable(qualities),
    );
  }

  @override
  Future<List<int>> loadDownloadQualities({
    required PreparedDownloadSource source,
    Future<void>? cancelled,
  }) async {
    if (source.qualities.isNotEmpty) return source.qualities;
    final downloader = _onlineDownloader;
    final release = _preparedReleases[source.sourceToken];
    if (downloader == null || release == null) return const [];
    final heights = await unlessCancelled(
      downloader.fetchQualities(release),
      cancelled,
    );
    return List.unmodifiable(heights);
  }

  Future<void> restore() {
    if (_restored) return Future<void>.value();
    // Concurrent first calls share one read of the registry.
    return _restoration ??= _restoreDownloads().whenComplete(() {
      _restoration = null;
    });
  }

  Future<void> _restoreDownloads() async {
    final restored = await _registry.readDownloads();
    final reconciled = <DownloadItem>[];
    for (final item in restored) {
      // iOS may relocate the data container on update. The relative path
      // survives, including torrent subfolders and an online item's empty
      // path while its output file is not known yet.
      final directory = _downloadDirectory(item.id).path;
      final localPath = path.normalize(path.join(directory, item.relativePath));
      if (!_isInsideDownloadsRoot(directory) ||
          !_isWithin(directory, localPath)) {
        throw const FormatException('Download path leaves its directory.');
      }
      final current = item.copyWith(localPath: localPath);
      final fileExists =
          current.status == DownloadStatus.completed &&
          await File(current.localPath).exists();
      reconciled.add(_reconcileOnRestore(current, fileExists: fileExists));
    }
    if (_closing) return;
    _streamingStartedSubscription = _activityRegistry.streamingStarted.listen(
      _yieldToStreaming,
    );
    _streamingStoppedSubscription = _activityRegistry.streamingStopped.listen(
      (_) => unawaited(_pumpQueue()),
    );
    _downloads = reconciled;
    _restored = true;
    await _commit();
    unawaited(_pumpQueue());
    unawaited(_backfillPosters());
  }

  Future<void> _backfillPosters() async {
    final current = _posterBackfill;
    if (current != null) {
      if (_posterLookupFailed) _posterRetryRequested = true;
      return current;
    }
    final work = _runPosterBackfill();
    _posterBackfill = work;
    try {
      await work;
    } finally {
      if (identical(_posterBackfill, work)) _posterBackfill = null;
      final retry = _posterRetryRequested && _posterLookupFailed && !_closing;
      _posterRetryRequested = false;
      if (retry) unawaited(_backfillPosters());
    }
  }

  Future<void> _runPosterBackfill() async {
    final lookup = _posterLookup;
    if (lookup == null) return;
    _posterLookupFailed = false;
    while (!_closing) {
      final animeIds = _downloads
          .where((item) => item.animeId.isNotEmpty && item.posterUrl.isEmpty)
          .map((item) => item.animeId)
          .where((id) => !_posterLookupAttemptedIds.contains(id))
          .toSet();
      if (animeIds.isEmpty) return;

      final ids = animeIds.toList(growable: false);
      for (var start = 0; start < ids.length; start += _posterBatchSize) {
        final batch = ids.skip(start).take(_posterBatchSize).toSet();
        _posterLookupAttemptedIds.addAll(batch);
        final posters = await _lookupPosters(lookup, batch);
        if (posters == null || _closing) return;

        var changed = false;
        for (final item in _downloads) {
          final posterUrl = posters[item.animeId];
          if (item.posterUrl.isEmpty &&
              posterUrl != null &&
              posterUrl.isNotEmpty) {
            _replace(item.copyWith(posterUrl: posterUrl));
            changed = true;
          }
        }
        if (changed && !_closing) await _commit();
      }
    }
  }

  Future<Map<String, String>?> _lookupPosters(
    Future<Map<String, String>> Function(Set<String> animeIds) lookup,
    Set<String> animeIds,
  ) async {
    try {
      return await lookup(animeIds);
    } on Object catch (error, stackTrace) {
      developer.log(
        'Unable to refresh download posters.',
        name: 'iris.downloads.repository',
        error: error,
        stackTrace: stackTrace,
      );
      _posterLookupAttemptedIds.removeAll(animeIds);
      _posterLookupFailed = true;
      return null;
    }
  }

  Future<DownloadItem> _updatePoster(
    DownloadItem item,
    String posterUrl,
  ) async {
    if (posterUrl.isEmpty || item.posterUrl.isNotEmpty) return item;
    final updated = item.copyWith(posterUrl: posterUrl);
    _replace(updated);
    await _commit();
    return updated;
  }

  @override
  Future<void> resume({required String id}) async {
    await restore();
    final item = _find(id);
    if (item?.status != DownloadStatus.paused || _deletingIds.contains(id)) {
      return;
    }
    _downloads = [
      ..._downloads.where((other) => other.id != id),
      item!.copyWith(status: DownloadStatus.queued, errorMessage: null),
    ];
    await _commit();
    unawaited(_pumpQueue());
  }

  @override
  Future<void> retry({required String id}) async {
    await restore();
    final item = _find(id);
    if (item?.status != DownloadStatus.failed || _deletingIds.contains(id)) {
      return;
    }
    _downloads = [
      ..._downloads.where((other) => other.id != id),
      item!.copyWith(
        status: DownloadStatus.queued,
        errorMessage: null,
        completedAt: null,
      ),
    ];
    await _commit();
    unawaited(_pumpQueue());
  }

  @override
  Stream<List<DownloadItem>> watchDownloads() {
    if (_posterLookupFailed) unawaited(_backfillPosters());
    return _watchDownloads();
  }

  Stream<List<DownloadItem>> _watchDownloads() => Stream.multi((controller) {
    var receivedUpdate = false;
    final subscription = _downloadsController.stream.listen(
      (downloads) {
        receivedUpdate = true;
        controller.add(downloads);
      },
      onError: controller.addError,
      onDone: controller.close,
    );
    controller.onCancel = subscription.cancel;
    unawaited(
      currentDownloads().then(
        (downloads) {
          if (!receivedUpdate && !controller.isClosed) {
            controller.add(downloads);
          }
        },
        onError: (Object error, StackTrace stackTrace) {
          if (!receivedUpdate && !controller.isClosed) {
            controller.addError(error, stackTrace);
          }
        },
      ),
    );
  });

  @override
  Stream<Map<int, DownloadItem>> watchSourceDownloads({
    required String magnet,
  }) {
    final release = OnlineSourceLink.tryParse(magnet);
    final torrentKey = release == null ? torrentKeyFromMagnet(magnet) : null;
    bool ofSource(DownloadItem item) {
      if (release == null) {
        return !item.isOnline &&
            torrentKeyFromMagnet(item.magnet) == torrentKey;
      }
      // By the id it was queued under, which names the release alone.
      return item.id == onlineDownloadId(release, item.fileIndex);
    }

    return _watchDownloads().map(
      (items) => {
        for (final item in items)
          if (ofSource(item)) item.fileIndex: item,
      },
    );
  }

  Future<void> close() async {
    _closing = true;
    _persistTimer?.cancel();
    final activeId = _activeDownloadId;
    if (activeId != null) await _stopOnline(activeId);
    _cancelActiveStart();
    await _streamingStartedSubscription?.cancel();
    await _streamingStoppedSubscription?.cancel();
    await _engineSubscription?.cancel();
    await _engineUpdates.idle;
    await _write();
    for (final sourceToken in _preparedSources.keys.toList()) {
      await disposePreparedSource(sourceToken: sourceToken);
    }
    await _foregroundService.stop();
    await _downloadsController.close();
  }

  Future<void> flushForRestart() async {
    final restoration = _restoration;
    if (restoration != null) {
      try {
        await restoration;
      } on Object {
        if (!_restored) return;
        rethrow;
      }
    }
    if (!_restored) return;
    _persistTimer?.cancel();
    _persistTimer = null;
    await _engineUpdates.idle;
    await _registry.writeDownloads(_downloads);
  }

  /// Once; a start that failed (the engine, the folder) is tried again
  /// by the next caller rather than handed back to everyone.
  Future<void> _ensureTorrentInitialized() {
    return _initialization ??= _initializeTorrent().catchError((
      Object error,
      StackTrace stackTrace,
    ) {
      _initialization = null;
      Error.throwWithStackTrace(error, stackTrace);
    });
  }

  Future<void> _initializeTorrent() async {
    await _engine.initialize();
    if (_closing) throw const PreparationCancelledException();
    _engineSubscription = _engine.torrentUpdates.listen((torrents) {
      unawaited(_engineUpdates.run(() => _handleEngineUpdates(torrents)));
    });
  }

  Future<void> _handleEngineUpdates(
    Map<int, DownloadEngineTorrent> torrents,
  ) async {
    final activeId = _activeDownloadId;
    if (activeId == null) return;
    final torrentId = _torrentIdByDownloadId[activeId];
    if (torrentId == null) return;
    final torrent = torrents[torrentId];
    final item = _find(activeId);
    if (torrent == null || item == null) return;

    if (torrent.hasError) {
      await _failActive(
        item,
        torrent.errorMessage.trim().isEmpty
            ? 'Torrent download failed.'
            : torrent.errorMessage,
      );
      return;
    }
    // Until only the selected file is wanted, progress and the finished flag
    // describe the whole torrent.
    if (!_activeFilePrioritized) return;

    // `progress` covers wanted bytes only; the torrent's raw done-bytes also
    // count neighbouring files that share boundary pieces.
    final downloadedBytes = (torrent.progress.clamp(0.0, 1.0) * item.totalBytes)
        .round();
    final updated = item.copyWith(
      downloadedBytes: downloadedBytes,
      downloadRateBytesPerSecond: torrent.downloadRateBytesPerSecond,
      peers: torrent.peers,
    );
    _replace(updated);
    _emit();
    _schedulePersist();

    final percent = (updated.progress * 100).round();
    if (_lastNotificationPercent != percent) {
      _lastNotificationPercent = percent;
      await _foregroundService.update(text: '${item.fileName}: $percent%');
      // Pause, delete or a streaming yield may have happened during the await.
      if (_activeItemOnTorrent(activeId, torrentId) == null) return;
    }

    if (torrent.isFinished) {
      final fileExists = await File(item.localPath).exists();
      // Re-read after the await: the active slot may now belong to the next
      // download, and the item may have changed.
      final current = _activeItemOnTorrent(activeId, torrentId);
      if (current == null) return;
      if (!fileExists) {
        await _failActive(current, 'Downloaded file was not created.');
        return;
      }
      _replace(
        current
            .stopped(DownloadStatus.completed)
            .copyWith(
              downloadedBytes: current.totalBytes,
              completedAt: _now(),
              errorMessage: null,
            ),
      );
      // Forgets the torrent id too: deleting the file later must not remove
      // whatever torrent the engine gives that id next.
      _releaseTorrent(current.id, deleteFiles: false);
      await _stopServiceUnlessQueued();
      await _commit();
      unawaited(_pumpQueue());
    }
  }

  Future<void> _failActive(DownloadItem item, String message) async {
    _releaseTorrent(item.id, deleteFiles: false);
    _replace(
      item.stopped(DownloadStatus.failed).copyWith(errorMessage: message),
    );
    await _stopServiceUnlessQueued();
    await _commit();
    unawaited(_pumpQueue());
  }

  /// Between queued items the service stays up: Android 12+ refuses to
  /// start it again while the app is in the background, and the next item
  /// would then download without it.
  Future<void> _stopServiceUnlessQueued() async {
    if (_nextStartableDownload() == null) {
      _serviceKeptForQueue = false;
      await _foregroundService.stop();
    } else {
      _serviceKeptForQueue = true;
    }
  }

  /// The service kept up for the next item goes when nothing starts after
  /// all: it failed to start, or was paused, deleted or streamed meanwhile.
  Future<void> _releaseKeptService() async {
    if (!_serviceKeptForQueue || _activeDownloadId != null) return;
    _serviceKeptForQueue = false;
    await _foregroundService.stop();
  }

  /// Streaming has priority: an active download of the same torrent goes back
  /// to the queue and resumes when playback ends. Runs synchronously inside
  /// [TorrentActivityRegistry.acquireStreaming] so the native torrent is gone
  /// before the player adds the magnet.
  void _yieldToStreaming(String torrentKey) {
    final activeId = _activeDownloadId;
    if (activeId == null) return;
    final item = _find(activeId);
    if (item == null || torrentKeyFromMagnet(item.magnet) != torrentKey) {
      return;
    }
    _releaseTorrent(activeId, deleteFiles: false);
    _replace(item.stopped(DownloadStatus.queued));
    unawaited(_foregroundService.stop());
    unawaited(_commit());
    unawaited(_pumpQueue());
  }

  /// Takes the torrent of [id] out of the engine and frees the active slot
  /// when [id] held it. Returns whether it did; the caller then stops the
  /// foreground service.
  bool _releaseTorrent(
    String id, {
    required bool deleteFiles,
    bool pauseFirst = false,
  }) {
    final torrentId = _torrentIdByDownloadId.remove(id);
    if (torrentId != null) {
      if (pauseFirst) _engine.pause(torrentId);
      _engine.remove(torrentId, deleteFiles: deleteFiles);
    }
    if (_activeDownloadId != id) return false;
    _clearActiveDownload();
    return true;
  }

  /// The active item while it still runs [torrentId]. Call this after every
  /// await: a pause, delete or streaming yield may have cleared the slot, and
  /// the next queued download may own it by now.
  DownloadItem? _activeItemOnTorrent(String activeId, int torrentId) {
    if (_activeDownloadId != activeId ||
        _torrentIdByDownloadId[activeId] != torrentId) {
      return null;
    }
    return _find(activeId);
  }

  void _clearActiveDownload() {
    _cancelActiveStart();
    _activeDownloadId = null;
    _activeFilePrioritized = false;
    _lastNotificationPercent = null;
  }

  void _cancelActiveStart() {
    final cancellation = _activeStartCancellation;
    _activeStartCancellation = null;
    if (cancellation != null && !cancellation.isCompleted) {
      cancellation.complete();
    }
  }

  Future<void> _pumpQueue() async {
    // Closing lets the open pickers' sources go, which would start what
    // waited for them.
    if (!_restored || _closing || _deletingIds.isNotEmpty) return;
    if (_pumping) {
      _pumpRequested = true;
      return;
    }
    if (_activeDownloadId != null) return;
    _pumping = true;
    try {
      final candidate = _nextStartableDownload();
      if (candidate == null) {
        await _releaseKeptService();
        return;
      }
      if (candidate.isOnline) {
        await _startEpisode(candidate);
        return;
      }
      final started = await _startCandidate(candidate);
      if (started == null) {
        _pumpRequested = true;
        return;
      }
      final (:item, :torrentId, :cancellation) = started;
      // A pause or delete during the commit has already stopped the service.
      if (cancellation.isCompleted) return;
      await _foregroundService.start(text: item.fileName);
      await _prioritizeWhenReady(item, torrentId, cancellation);
    } finally {
      _pumping = false;
      if (_pumpRequested) {
        _pumpRequested = false;
        unawaited(_pumpQueue());
      }
    }
  }

  /// Adds [candidate] to the engine and makes it the active download. Null
  /// when it cannot start now; the queue then pumps again.
  Future<({DownloadItem item, int torrentId, Completer<void> cancellation})?>
  _startCandidate(DownloadItem candidate) async {
    final directory = _downloadDirectory(candidate.id);
    try {
      await directory.create(recursive: true);
      await _ensureTorrentInitialized();
    } on Object catch (error, stackTrace) {
      if (_closing) return null;
      developer.log(
        'Unable to prepare a queued download.',
        name: 'iris.downloads.repository',
        error: error,
        stackTrace: stackTrace,
      );
      // Only a still queued item fails: a pause or delete during the create
      // has already moved it on.
      final failed = _find(candidate.id);
      if (failed != null && failed.status == DownloadStatus.queued) {
        _replace(
          failed.copyWith(
            status: DownloadStatus.failed,
            errorMessage: downloadCouldNotStartMessage,
          ),
        );
        await _commit();
      }
      return null;
    }
    // The queue or startability may have changed while creating the folder.
    final item = _find(candidate.id);
    if (_closing ||
        _deletingIds.isNotEmpty ||
        item == null ||
        _nextStartableDownload()?.id != item.id) {
      return null;
    }
    final int torrentId;
    try {
      // Not metadata-only: that mode makes the native layer zero all file
      // priorities and pause when metadata arrives, racing our priorities.
      torrentId = _engine.addMagnet(
        magnet: item.magnet,
        savePath: directory.path,
        metadataOnly: false,
      );
    } catch (error, stackTrace) {
      developer.log(
        'Unable to add queued download to the engine.',
        name: 'iris.downloads.repository',
        error: error,
        stackTrace: stackTrace,
      );
      _replace(
        item.copyWith(
          status: DownloadStatus.failed,
          errorMessage: downloadCouldNotStartMessage,
        ),
      );
      await _commit();
      return null;
    }
    final cancellation = Completer<void>();
    _activeStartCancellation = cancellation;
    _activeDownloadId = item.id;
    _activeFilePrioritized = false;
    _torrentIdByDownloadId[item.id] = torrentId;
    _replace(item.copyWith(status: DownloadStatus.downloading));
    await _commit();
    return (item: item, torrentId: torrentId, cancellation: cancellation);
  }

  /// Once the metadata is in, wants only the selected file of [item].
  Future<void> _prioritizeWhenReady(
    DownloadItem item,
    int torrentId,
    Completer<void> startCancellation,
  ) async {
    try {
      // Pause/delete cancel the wait so the queue is not blocked until the
      // metadata timeout of a torrent that no longer exists.
      await Future.any([
        _engine.waitForMetadata(torrentId),
        startCancellation.future,
      ]);
      if (startCancellation.isCompleted || _activeDownloadId != item.id) {
        return;
      }
      final files = _engine.getFiles(torrentId);
      final priorities = List<int>.filled(files.length, 0);
      final target = files.where((file) => file.index == item.fileIndex);
      if (target.isEmpty || item.fileIndex >= priorities.length) {
        throw StateError('Selected torrent file is unavailable.');
      }
      // Items queued with a wrong size (e.g. by an engine that reported 0)
      // heal from the metadata on every start.
      final engineSize = target.first.size;
      final current = _find(item.id);
      if (current != null &&
          engineSize > 0 &&
          current.totalBytes != engineSize) {
        _replace(current.copyWith(totalBytes: engineSize));
        await _commit();
        if (startCancellation.isCompleted || _activeDownloadId != item.id) {
          return;
        }
      }
      priorities[item.fileIndex] = 7;
      _engine.setFilePriorities(torrentId, priorities);
      _engine.resume(torrentId);
      _activeFilePrioritized = true;
      if (identical(_activeStartCancellation, startCancellation)) {
        _activeStartCancellation = null;
      }
    } catch (error, stackTrace) {
      developer.log(
        'Unable to start queued download.',
        name: 'iris.downloads.repository',
        error: error,
        stackTrace: stackTrace,
      );
      final current = _find(item.id);
      if (current != null && _activeDownloadId == item.id) {
        await _failActive(current, downloadCouldNotStartMessage);
      }
    }
  }

  /// Makes episode [candidate] the active download. Its task runs on its
  /// own; its end frees the slot and pumps the queue.
  Future<void> _startEpisode(DownloadItem candidate) async {
    final item = _find(candidate.id);
    final release = OnlineSourceLink.tryParse(candidate.magnet);
    final downloader = _onlineDownloader;
    if (_deletingIds.isNotEmpty ||
        item == null ||
        !_isStartable(item) ||
        release == null ||
        downloader == null) {
      return;
    }
    final task = downloader.start(
      link: release,
      fileIndex: item.fileIndex,
      directory: _downloadDirectory(item.id),
      maxQuality: item.quality,
    );
    _onlineTask = task;
    _activeDownloadId = item.id;
    final progress = task.progress.listen(
      (update) => unawaited(_onEpisodeProgress(item.id, task, update)),
    );
    unawaited(_awaitEpisode(item.id, task, progress));
    _replace(item.copyWith(status: DownloadStatus.downloading));
    await _commit();
    // A pause or delete during the commit has already stopped the service.
    if (!identical(_onlineTask, task)) return;
    await _foregroundService.start(text: item.fileName);
  }

  Future<void> _awaitEpisode(
    String id,
    OnlineDownloadTask task,
    StreamSubscription<OnlineDownloadProgress> progress,
  ) async {
    try {
      final file = await task.done;
      if (file != null) await _finishEpisode(id, task, file);
    } on Object catch (error) {
      await _failEpisode(id, task, _episodeFailureMessage(error));
    } finally {
      await progress.cancel();
    }
  }

  Future<void> _onEpisodeProgress(
    String id,
    OnlineDownloadTask task,
    OnlineDownloadProgress update,
  ) async {
    final item = _find(id);
    if (item == null || !identical(_onlineTask, task)) return;
    final updated = item.copyWith(
      downloadedBytes: update.downloadedBytes,
      totalBytes: update.totalBytes,
      downloadRateBytesPerSecond: update.rateBytesPerSecond,
      videoHeight: update.videoHeight,
    );
    _replace(updated);
    _emit();
    _schedulePersist();
    final percent = (updated.progressUntilCompleted * 100).round();
    if (_lastNotificationPercent != percent) {
      _lastNotificationPercent = percent;
      await _foregroundService.update(text: '${item.fileName}: $percent%');
    }
  }

  Future<void> _finishEpisode(
    String id,
    OnlineDownloadTask task,
    File file,
  ) async {
    final item = _find(id);
    if (item == null || !identical(_onlineTask, task)) return;
    final bytes = await file.length();
    // Re-read after the await: a pause or delete may have come meanwhile.
    final current = _find(id);
    if (current == null || !identical(_onlineTask, task)) return;
    _onlineTask = null;
    _replace(
      current
          .stopped(DownloadStatus.completed)
          .copyWith(
            relativePath: path.basename(file.path),
            localPath: file.path,
            totalBytes: bytes,
            downloadedBytes: bytes,
            completedAt: _now(),
            errorMessage: null,
          ),
    );
    _clearActiveDownload();
    await _stopServiceUnlessQueued();
    await _commit();
    unawaited(_pumpQueue());
  }

  Future<void> _failEpisode(
    String id,
    OnlineDownloadTask task,
    String message,
  ) async {
    final item = _find(id);
    if (item == null || !identical(_onlineTask, task)) return;
    _onlineTask = null;
    await _failActive(item, message);
  }

  /// Stops the online task of [id], if it is the active one, and waits
  /// until it has let go of its files.
  Future<void> _stopOnline(String id) async {
    if (_activeDownloadId != id) return;
    if (_stoppingOnline case final stopping?) return stopping;
    final task = _onlineTask;
    if (task == null) return;
    _onlineTask = null;
    // Keep the slot until the old task has stopped using the shared service.
    final stopping = _stoppingOnline = task.cancel().then(
      (_) => _foregroundService.stop(),
    );
    try {
      await stopping;
    } finally {
      _stoppingOnline = null;
      _clearActiveDownload();
    }
  }

  DownloadItem? _nextStartableDownload() {
    for (final item in _downloads) {
      if (_isStartable(item)) return item;
    }
    return null;
  }

  bool _isStartable(DownloadItem item) {
    if (item.status != DownloadStatus.queued) return false;
    if (_deletingIds.contains(item.id)) return false;
    // An episode shares nothing with a player or a selection screen.
    if (item.isOnline) return _onlineDownloader != null;
    final torrentKey = torrentKeyFromMagnet(item.magnet);
    // Wait until a selection screen still reading the torrent's files, or
    // a player holding it, lets it go.
    if (_ownedPreparedTorrentId(torrentKey) != null) return false;
    return !_activityRegistry.isStreaming(torrentKey);
  }

  int? _sharedTorrentId(String torrentKey) {
    final activeId = _activeDownloadId;
    if (activeId != null) {
      final active = _find(activeId);
      final torrentId = _torrentIdByDownloadId[activeId];
      if (active != null &&
          torrentId != null &&
          torrentKeyFromMagnet(active.magnet) == torrentKey) {
        return torrentId;
      }
    }
    return _ownedPreparedTorrentId(torrentKey);
  }

  int? _ownedPreparedTorrentId(String torrentKey) {
    for (final runtime in _preparedSources.values) {
      if (runtime.metadataDirectory != null &&
          runtime.torrentKey == torrentKey) {
        return runtime.torrentId;
      }
    }
    return null;
  }

  /// Waits for the metadata of [torrentId], or gives up when [cancelled]
  /// completes first.
  Future<void> _waitForMetadata(int torrentId, Future<void>? cancelled) {
    return unlessCancelled(_engine.waitForMetadata(torrentId), cancelled);
  }

  /// Waits while [torrentKey] is streamed, or gives up when [cancelled]
  /// completes first.
  Future<void> _untilNotStreaming(String torrentKey, Future<void>? cancelled) {
    if (!_activityRegistry.isStreaming(torrentKey)) return Future.value();
    final stopped = _activityRegistry.streamingStopped
        .firstWhere((key) => key == torrentKey)
        .then<void>((_) {});
    return unlessCancelled(stopped, cancelled);
  }

  List<DownloadableFile> _downloadableFiles(int torrentId) {
    final files =
        _engine
            .getFiles(torrentId)
            .where((file) => file.isStreamable && isVideoFileName(file.name))
            .map(
              (file) => DownloadableFile(
                index: file.index,
                name: file.name,
                relativePath: file.relativePath,
                size: file.size,
              ),
            )
            .toList()
          ..sort((left, right) => left.index.compareTo(right.index));
    if (files.isEmpty) {
      throw const FormatException('Torrent has no supported video files.');
    }
    return List<DownloadableFile>.unmodifiable(files);
  }

  Future<void> _commit() async {
    _persistTimer?.cancel();
    _persistTimer = null;
    _emit();
    await _write();
  }

  void _schedulePersist() {
    if (_closing || _persistTimer?.isActive == true) return;
    _persistTimer = Timer(const Duration(seconds: 2), () {
      unawaited(_write());
    });
  }

  /// A list that cannot be written (a full disk, a file another program
  /// holds) is tried again later. The list in memory is what counts, so
  /// the step that wrote it goes on: thrown here, the error would leave a
  /// started torrent wanting every file and the queue held up behind it.
  Future<void> _write() async {
    // Nothing read yet (or the read failed): an empty list would replace
    // the one on disk.
    if (!_restored) return;
    try {
      await _registry.writeDownloads(_downloads);
    } on Exception catch (error, stackTrace) {
      developer.log(
        'Unable to write the downloads list; trying again later.',
        name: 'iris.downloads.repository',
        error: error,
        stackTrace: stackTrace,
      );
      _schedulePersist();
    }
  }

  void _emit() {
    if (!_downloadsController.isClosed) {
      _downloadsController.add(List<DownloadItem>.unmodifiable(_downloads));
    }
  }

  DownloadItem? _findFile(String torrentKey, int fileIndex) {
    for (final item in _downloads) {
      if (item.fileIndex == fileIndex &&
          torrentKeyFromMagnet(item.magnet) == torrentKey) {
        return item;
      }
    }
    return null;
  }

  DownloadItem? _find(String id) {
    for (final item in _downloads) {
      if (item.id == id) return item;
    }
    return null;
  }

  void _replace(DownloadItem item) {
    _downloads = _downloads
        .map((current) => current.id == item.id ? item : current)
        .toList(growable: false);
  }

  Directory _downloadDirectory(String id) {
    return Directory(path.join(_downloadsDirectory.path, 'content', id));
  }

  /// Removes a metadata folder. One that cannot be removed is logged and left
  /// behind: its source is gone either way.
  Future<void> _deleteMetadataFolder(Directory directory) async {
    try {
      if (await directory.exists() && _isInsideDownloadsRoot(directory.path)) {
        await directory.delete(recursive: true);
      }
    } on FileSystemException catch (error, stackTrace) {
      developer.log(
        'Unable to delete a metadata folder.',
        name: 'iris.downloads.repository',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  bool _isInsideDownloadsRoot(String candidate) {
    return _isWithin(_downloadsDirectory.path, candidate);
  }

  bool _isWithin(String parent, String candidate) {
    final normalizedParent = path.canonicalize(parent);
    final normalizedCandidate = path.canonicalize(candidate);
    return normalizedCandidate == normalizedParent ||
        path.isWithin(normalizedParent, normalizedCandidate);
  }
}

class _PreparedRuntime {
  const _PreparedRuntime({
    required this.torrentId,
    required this.magnet,
    required this.torrentKey,
    required this.metadataDirectory,
  });

  /// A torrent held by the active download or another source.
  const _PreparedRuntime.borrowed({
    required this.torrentId,
    required this.magnet,
    required this.torrentKey,
  }) : metadataDirectory = null;

  /// A source whose files are read and whose own torrent is gone: it only
  /// names the torrent its files are queued from.
  const _PreparedRuntime.released({
    required this.magnet,
    required this.torrentKey,
  }) : torrentId = -1,
       metadataDirectory = null;

  /// Not to be used once the source is [_PreparedRuntime.released].
  final int torrentId;
  final String magnet;
  final String torrentKey;

  /// Null when the torrent is borrowed from the active download and must not
  /// be removed together with this source, or already removed.
  final Directory? metadataDirectory;
}

/// A download as it comes back after a restart: a loading one waits in the
/// queue again, and a completed one whose file is gone has failed.
DownloadItem _reconcileOnRestore(
  DownloadItem item, {
  required bool fileExists,
}) {
  return switch (item.status) {
    DownloadStatus.completed when !fileExists => item.copyWith(
      status: DownloadStatus.failed,
      errorMessage: downloadFileMissingMessage,
      completedAt: null,
    ),
    DownloadStatus.downloading ||
    DownloadStatus.queued => item.stopped(DownloadStatus.queued),
    _ => item,
  };
}

extension on DownloadItem {
  /// The item with nothing transferring.
  DownloadItem stopped(DownloadStatus status) =>
      copyWith(status: status, downloadRateBytesPerSecond: 0, peers: 0);
}

String _createDownloadId(String magnet, int fileIndex) {
  return '${torrentKeyFromMagnet(magnet)}-$fileIndex';
}

Future<void> _createFolder(Directory folder) {
  return folder.create(recursive: true);
}

/// `online-<provider>-<hash of the release>-<episode>`: a folder name on
/// every platform, and never read as a stream session or a release link.
String onlineDownloadId(OnlineSourceLink release, int fileIndex) {
  final key = torrentKeyFromMagnet('${release.provider}/${release.releaseId}');
  return 'online-${release.provider}-$key-$fileIndex';
}

/// The message stored for an episode that did not load.
String _episodeFailureMessage(Object error) => switch (error) {
  OnlineDownloadException(:final message) => message,
  FileSystemException(:final osError?) => osError.message,
  FileSystemException(:final message) => message,
  _ => downloadConnectionLostMessage,
};
