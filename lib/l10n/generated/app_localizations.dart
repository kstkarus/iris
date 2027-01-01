import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_ru.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('ru'),
  ];

  /// No description provided for @downloadFilesButton.
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get downloadFilesButton;

  /// No description provided for @downloadFilesTitle.
  ///
  /// In en, this message translates to:
  /// **'Free up space'**
  String get downloadFilesTitle;

  /// No description provided for @downloadFilesTemporary.
  ///
  /// In en, this message translates to:
  /// **'Temporary files'**
  String get downloadFilesTemporary;

  /// No description provided for @downloadFilesTemporaryHint.
  ///
  /// In en, this message translates to:
  /// **'Your downloaded episodes will be kept.'**
  String get downloadFilesTemporaryHint;

  /// No description provided for @downloadFilesTemporaryBusy.
  ///
  /// In en, this message translates to:
  /// **'Stop playback to clear these files.'**
  String get downloadFilesTemporaryBusy;

  /// No description provided for @downloadFilesClearTemporary.
  ///
  /// In en, this message translates to:
  /// **'Clear temporary files'**
  String get downloadFilesClearTemporary;

  /// No description provided for @downloadFilesClearingTemporary.
  ///
  /// In en, this message translates to:
  /// **'Clearing temporary files'**
  String get downloadFilesClearingTemporary;

  /// No description provided for @downloadFilesTemporaryCleared.
  ///
  /// In en, this message translates to:
  /// **'Temporary files deleted'**
  String get downloadFilesTemporaryCleared;

  /// No description provided for @downloadFilesClearFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t delete temporary files.'**
  String get downloadFilesClearFailed;

  /// No description provided for @downloadFilesSaved.
  ///
  /// In en, this message translates to:
  /// **'Downloaded episodes'**
  String get downloadFilesSaved;

  /// No description provided for @downloadFilesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No downloaded episodes yet.'**
  String get downloadFilesEmpty;

  /// No description provided for @downloadFilesUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Unable to check temporary file size.'**
  String get downloadFilesUnavailable;

  /// No description provided for @downloadQueueButton.
  ///
  /// In en, this message translates to:
  /// **'Queue'**
  String get downloadQueueButton;

  /// No description provided for @downloadQueueCurrent.
  ///
  /// In en, this message translates to:
  /// **'Downloading now'**
  String get downloadQueueCurrent;

  /// No description provided for @downloadQueueWaiting.
  ///
  /// In en, this message translates to:
  /// **'Up next'**
  String get downloadQueueWaiting;

  /// No description provided for @downloadQueueMoveUp.
  ///
  /// In en, this message translates to:
  /// **'Move up'**
  String get downloadQueueMoveUp;

  /// No description provided for @downloadQueueMoveDown.
  ///
  /// In en, this message translates to:
  /// **'Move down'**
  String get downloadQueueMoveDown;

  /// No description provided for @downloadQueueMove.
  ///
  /// In en, this message translates to:
  /// **'Move episode'**
  String get downloadQueueMove;

  /// No description provided for @downloadQueueChanged.
  ///
  /// In en, this message translates to:
  /// **'Download order changed'**
  String get downloadQueueChanged;

  /// No description provided for @downloadQueueReorderFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t reorder the queue.'**
  String get downloadQueueReorderFailed;

  /// No description provided for @downloadQueuePaused.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get downloadQueuePaused;

  /// No description provided for @downloadQueueAttention.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get downloadQueueAttention;

  /// No description provided for @downloadQueueFinished.
  ///
  /// In en, this message translates to:
  /// **'All downloads finished.'**
  String get downloadQueueFinished;

  /// No description provided for @downloadQueueNoWaiting.
  ///
  /// In en, this message translates to:
  /// **'No episodes waiting.'**
  String get downloadQueueNoWaiting;

  /// No description provided for @downloadBytesProgress.
  ///
  /// In en, this message translates to:
  /// **'{downloaded} of {total}'**
  String downloadBytesProgress(String downloaded, String total);

  /// No description provided for @downloadBytesDownloaded.
  ///
  /// In en, this message translates to:
  /// **'{size} downloaded'**
  String downloadBytesDownloaded(String size);

  /// No description provided for @appName.
  ///
  /// In en, this message translates to:
  /// **'Iris'**
  String get appName;

  /// No description provided for @commonRetry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get commonRetry;

  /// No description provided for @commonCopyLogs.
  ///
  /// In en, this message translates to:
  /// **'Copy logs'**
  String get commonCopyLogs;

  /// No description provided for @commonLogsCopied.
  ///
  /// In en, this message translates to:
  /// **'Logs copied'**
  String get commonLogsCopied;

  /// No description provided for @commonSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get commonSignIn;

  /// No description provided for @commonCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get commonCancel;

  /// No description provided for @commonSignOut.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get commonSignOut;

  /// No description provided for @navigationCatalog.
  ///
  /// In en, this message translates to:
  /// **'Catalog'**
  String get navigationCatalog;

  /// No description provided for @navigationDownloads.
  ///
  /// In en, this message translates to:
  /// **'Downloads'**
  String get navigationDownloads;

  /// No description provided for @navigationDownloadsActive.
  ///
  /// In en, this message translates to:
  /// **'downloading'**
  String get navigationDownloadsActive;

  /// No description provided for @downloadsOpenButton.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get downloadsOpenButton;

  /// No description provided for @downloadsEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No downloads yet'**
  String get downloadsEmptyTitle;

  /// No description provided for @downloadsEmpty.
  ///
  /// In en, this message translates to:
  /// **'Download episodes from an anime’s page to watch offline.'**
  String get downloadsEmpty;

  /// No description provided for @downloadSelectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Download files'**
  String get downloadSelectionTitle;

  /// No description provided for @downloadUnableToQueue.
  ///
  /// In en, this message translates to:
  /// **'Unable to add this file to the download queue.'**
  String get downloadUnableToQueue;

  /// No description provided for @downloadFileButton.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get downloadFileButton;

  /// No description provided for @downloadAddingToQueue.
  ///
  /// In en, this message translates to:
  /// **'Adding to queue'**
  String get downloadAddingToQueue;

  /// No description provided for @downloadSelectionLoading.
  ///
  /// In en, this message translates to:
  /// **'Downloading · {percent}%'**
  String downloadSelectionLoading(int percent);

  /// No description provided for @downloadManagerUnableToLoad.
  ///
  /// In en, this message translates to:
  /// **'Unable to load downloads.'**
  String get downloadManagerUnableToLoad;

  /// No description provided for @downloadStatusQueued.
  ///
  /// In en, this message translates to:
  /// **'Queued'**
  String get downloadStatusQueued;

  /// No description provided for @downloadStatusDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading'**
  String get downloadStatusDownloading;

  /// No description provided for @downloadStatusPaused.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get downloadStatusPaused;

  /// No description provided for @downloadStatusCompleted.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get downloadStatusCompleted;

  /// No description provided for @downloadStatusFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get downloadStatusFailed;

  /// No description provided for @downloadNotificationTitle.
  ///
  /// In en, this message translates to:
  /// **'Downloading'**
  String get downloadNotificationTitle;

  /// No description provided for @downloadNotificationChannelName.
  ///
  /// In en, this message translates to:
  /// **'Downloads'**
  String get downloadNotificationChannelName;

  /// No description provided for @downloadNotificationChannelDescription.
  ///
  /// In en, this message translates to:
  /// **'Download progress for episodes and app updates'**
  String get downloadNotificationChannelDescription;

  /// No description provided for @downloadFailedMessage.
  ///
  /// In en, this message translates to:
  /// **'Download failed'**
  String get downloadFailedMessage;

  /// No description provided for @downloadWatchButton.
  ///
  /// In en, this message translates to:
  /// **'Watch'**
  String get downloadWatchButton;

  /// No description provided for @downloadPauseButton.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get downloadPauseButton;

  /// No description provided for @downloadResumeButton.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get downloadResumeButton;

  /// No description provided for @downloadDeleteButton.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get downloadDeleteButton;

  /// No description provided for @downloadCancelButton.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get downloadCancelButton;

  /// No description provided for @downloadDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete download?'**
  String get downloadDeleteTitle;

  /// No description provided for @downloadDeleteMessage.
  ///
  /// In en, this message translates to:
  /// **'“{name}” will be removed from this device.'**
  String downloadDeleteMessage(String name);

  /// No description provided for @animeKindTv.
  ///
  /// In en, this message translates to:
  /// **'TV'**
  String get animeKindTv;

  /// No description provided for @animeKindMovie.
  ///
  /// In en, this message translates to:
  /// **'Movie'**
  String get animeKindMovie;

  /// No description provided for @animeKindOva.
  ///
  /// In en, this message translates to:
  /// **'OVA'**
  String get animeKindOva;

  /// No description provided for @animeKindOna.
  ///
  /// In en, this message translates to:
  /// **'ONA'**
  String get animeKindOna;

  /// No description provided for @animeStatusReleased.
  ///
  /// In en, this message translates to:
  /// **'Released'**
  String get animeStatusReleased;

  /// No description provided for @animeStatusOngoing.
  ///
  /// In en, this message translates to:
  /// **'Ongoing'**
  String get animeStatusOngoing;

  /// No description provided for @animeStatusAnnounced.
  ///
  /// In en, this message translates to:
  /// **'Announced'**
  String get animeStatusAnnounced;

  /// No description provided for @animeScoreLabel.
  ///
  /// In en, this message translates to:
  /// **'Score {value}'**
  String animeScoreLabel(String value);

  /// No description provided for @animeEpisodeProgress.
  ///
  /// In en, this message translates to:
  /// **'{aired}/{total} {count, plural, =1{episode} other{episodes}}'**
  String animeEpisodeProgress(String aired, String total, int count);

  /// No description provided for @animeListLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading anime list'**
  String get animeListLoading;

  /// No description provided for @animeListLoadError.
  ///
  /// In en, this message translates to:
  /// **'Unable to load anime list.'**
  String get animeListLoadError;

  /// No description provided for @animeListLoadMoreError.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t load more.'**
  String get animeListLoadMoreError;

  /// No description provided for @animeListSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search anime'**
  String get animeListSearchHint;

  /// No description provided for @animeListFilterSortButton.
  ///
  /// In en, this message translates to:
  /// **'Filter & sort'**
  String get animeListFilterSortButton;

  /// No description provided for @animeListSortSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Sort'**
  String get animeListSortSectionTitle;

  /// No description provided for @animeListTypeSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get animeListTypeSectionTitle;

  /// No description provided for @animeListStatusSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get animeListStatusSectionTitle;

  /// No description provided for @animeListSortPopularity.
  ///
  /// In en, this message translates to:
  /// **'Popularity'**
  String get animeListSortPopularity;

  /// No description provided for @animeListSortScore.
  ///
  /// In en, this message translates to:
  /// **'Score'**
  String get animeListSortScore;

  /// No description provided for @animeListSortAiredOn.
  ///
  /// In en, this message translates to:
  /// **'Release date'**
  String get animeListSortAiredOn;

  /// No description provided for @animeListResetButton.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get animeListResetButton;

  /// No description provided for @animeListEmpty.
  ///
  /// In en, this message translates to:
  /// **'No anime available right now.'**
  String get animeListEmpty;

  /// No description provided for @animeListSearchEmpty.
  ///
  /// In en, this message translates to:
  /// **'No anime found for your search.'**
  String get animeListSearchEmpty;

  /// No description provided for @animeListCriteriaEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing matches these filters.'**
  String get animeListCriteriaEmpty;

  /// No description provided for @animeDetailsLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading anime'**
  String get animeDetailsLoading;

  /// No description provided for @animeDetailsLoadError.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t load anime.'**
  String get animeDetailsLoadError;

  /// No description provided for @watchSourcesTitle.
  ///
  /// In en, this message translates to:
  /// **'Watch sources'**
  String get watchSourcesTitle;

  /// No description provided for @watchSourcesLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading sources'**
  String get watchSourcesLoading;

  /// No description provided for @watchSourcesLoadError.
  ///
  /// In en, this message translates to:
  /// **'Unable to load sources.'**
  String get watchSourcesLoadError;

  /// No description provided for @watchSourcesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No sources found.'**
  String get watchSourcesEmpty;

  /// No description provided for @watchSourcesOnlineSection.
  ///
  /// In en, this message translates to:
  /// **'Online'**
  String get watchSourcesOnlineSection;

  /// No description provided for @watchSourcesTorrentsSection.
  ///
  /// In en, this message translates to:
  /// **'Torrents'**
  String get watchSourcesTorrentsSection;

  /// No description provided for @watchSourcesOnlineLoading.
  ///
  /// In en, this message translates to:
  /// **'Looking for online sources'**
  String get watchSourcesOnlineLoading;

  /// No description provided for @watchSourcesOnlineLoadError.
  ///
  /// In en, this message translates to:
  /// **'Online sources did not respond.'**
  String get watchSourcesOnlineLoadError;

  /// No description provided for @watchSourcesOnlineNetworkError.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t connect to online sources. Check your network or VPN.'**
  String get watchSourcesOnlineNetworkError;

  /// No description provided for @watchSourcesOnlineTimeoutError.
  ///
  /// In en, this message translates to:
  /// **'Online sources took too long to respond.'**
  String get watchSourcesOnlineTimeoutError;

  /// No description provided for @watchSourcesOnlineBlockedError.
  ///
  /// In en, this message translates to:
  /// **'Online sources refused access. Try using or switching your VPN.'**
  String get watchSourcesOnlineBlockedError;

  /// No description provided for @watchSourcesOnlineServerError.
  ///
  /// In en, this message translates to:
  /// **'Online sources are temporarily unavailable.'**
  String get watchSourcesOnlineServerError;

  /// No description provided for @onlineQualityTitle.
  ///
  /// In en, this message translates to:
  /// **'Quality'**
  String get onlineQualityTitle;

  /// No description provided for @onlineQualityAuto.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get onlineQualityAuto;

  /// A picture height to choose, as in 720p.
  ///
  /// In en, this message translates to:
  /// **'{height}p'**
  String onlineQualityHeight(int height);

  /// No description provided for @watchSourcesOnlineBestQuality.
  ///
  /// In en, this message translates to:
  /// **'up to {quality}p'**
  String watchSourcesOnlineBestQuality(int quality);

  /// No description provided for @watchSourcesSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search sources'**
  String get watchSourcesSearchHint;

  /// No description provided for @watchSourcesSearchEmpty.
  ///
  /// In en, this message translates to:
  /// **'No matching sources.'**
  String get watchSourcesSearchEmpty;

  /// No description provided for @watchSourcesSortButton.
  ///
  /// In en, this message translates to:
  /// **'Sort'**
  String get watchSourcesSortButton;

  /// No description provided for @watchSourcesSortSheetTitle.
  ///
  /// In en, this message translates to:
  /// **'Sort'**
  String get watchSourcesSortSheetTitle;

  /// No description provided for @watchSourcesSortApplyButton.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get watchSourcesSortApplyButton;

  /// No description provided for @watchSourcesSortSeeders.
  ///
  /// In en, this message translates to:
  /// **'Seeders'**
  String get watchSourcesSortSeeders;

  /// No description provided for @watchSourcesSortPublishedAt.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get watchSourcesSortPublishedAt;

  /// No description provided for @watchSourcesSortDownloads.
  ///
  /// In en, this message translates to:
  /// **'Downloads'**
  String get watchSourcesSortDownloads;

  /// No description provided for @watchSourcesSortSize.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get watchSourcesSortSize;

  /// No description provided for @watchSourcesSortTitle.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get watchSourcesSortTitle;

  /// No description provided for @playerSourceTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose file'**
  String get playerSourceTitle;

  /// No description provided for @playerSourcePreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing torrent files'**
  String get playerSourcePreparing;

  /// No description provided for @playerSourceUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Unsupported source.'**
  String get playerSourceUnsupported;

  /// No description provided for @playerSourceUnableToPrepare.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t open this source.'**
  String get playerSourceUnableToPrepare;

  /// No description provided for @playerSourceUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This release is no longer available.'**
  String get playerSourceUnavailable;

  /// No description provided for @playerSourceEpisodesTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose an episode'**
  String get playerSourceEpisodesTitle;

  /// No description provided for @playerSourceEpisodesPreparing.
  ///
  /// In en, this message translates to:
  /// **'Loading episodes'**
  String get playerSourceEpisodesPreparing;

  /// No description provided for @playerEpisodeMinutes.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min'**
  String playerEpisodeMinutes(int minutes);

  /// No description provided for @playerPreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing video'**
  String get playerPreparing;

  /// No description provided for @playerBuffering.
  ///
  /// In en, this message translates to:
  /// **'Buffering'**
  String get playerBuffering;

  /// No description provided for @playerSwitchingBackupServer.
  ///
  /// In en, this message translates to:
  /// **'Switching to backup server'**
  String get playerSwitchingBackupServer;

  /// No description provided for @playerWaitNoPeers.
  ///
  /// In en, this message translates to:
  /// **'No peers yet'**
  String get playerWaitNoPeers;

  /// No description provided for @playerWaitSlowGeneric.
  ///
  /// In en, this message translates to:
  /// **'Server is responding slowly'**
  String get playerWaitSlowGeneric;

  /// No description provided for @playerWaitSlowServer.
  ///
  /// In en, this message translates to:
  /// **'{server} is responding slowly'**
  String playerWaitSlowServer(String server);

  /// No description provided for @playerWaitSlowServerSwitchHint.
  ///
  /// In en, this message translates to:
  /// **'{server} is responding slowly. You can choose another server in Settings.'**
  String playerWaitSlowServerSwitchHint(String server);

  /// No description provided for @playerWaitPeers.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 peer} other{{count} peers}}'**
  String playerWaitPeers(int count);

  /// No description provided for @playerRuntimeStatsSpeed.
  ///
  /// In en, this message translates to:
  /// **'Speed {value}'**
  String playerRuntimeStatsSpeed(String value);

  /// No description provided for @playerRuntimeStatsMemory.
  ///
  /// In en, this message translates to:
  /// **'Memory {value}'**
  String playerRuntimeStatsMemory(String value);

  /// No description provided for @playerRuntimeStatsPeers.
  ///
  /// In en, this message translates to:
  /// **'Peers {value}'**
  String playerRuntimeStatsPeers(String value);

  /// No description provided for @playerRuntimeStatsVideoCodec.
  ///
  /// In en, this message translates to:
  /// **'Video {value}'**
  String playerRuntimeStatsVideoCodec(String value);

  /// No description provided for @playerRuntimeStatsAudioCodec.
  ///
  /// In en, this message translates to:
  /// **'Audio {value}'**
  String playerRuntimeStatsAudioCodec(String value);

  /// No description provided for @playerUnableToStart.
  ///
  /// In en, this message translates to:
  /// **'Unable to start playback.'**
  String get playerUnableToStart;

  /// No description provided for @playerEpisodeNotFound.
  ///
  /// In en, this message translates to:
  /// **'Episode not found in this release.'**
  String get playerEpisodeNotFound;

  /// No description provided for @playerErrorNetwork.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t connect to the video server. Check your network or VPN.'**
  String get playerErrorNetwork;

  /// No description provided for @playerErrorTimeout.
  ///
  /// In en, this message translates to:
  /// **'The video server took too long to respond.'**
  String get playerErrorTimeout;

  /// No description provided for @playerErrorBlocked.
  ///
  /// In en, this message translates to:
  /// **'The video server refused access. Try another server or VPN.'**
  String get playerErrorBlocked;

  /// No description provided for @playerErrorServer.
  ///
  /// In en, this message translates to:
  /// **'The video server is temporarily unavailable.'**
  String get playerErrorServer;

  /// No description provided for @playerErrorNoStreams.
  ///
  /// In en, this message translates to:
  /// **'No video is available for this episode right now.'**
  String get playerErrorNoStreams;

  /// No description provided for @playerErrorUnsupportedFormat.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t recognize the video stream.'**
  String get playerErrorUnsupportedFormat;

  /// No description provided for @playerChooseEpisodeButton.
  ///
  /// In en, this message translates to:
  /// **'Choose episode'**
  String get playerChooseEpisodeButton;

  /// No description provided for @playerUnableToPrepareFirstFrame.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t display video.'**
  String get playerUnableToPrepareFirstFrame;

  /// No description provided for @playerAudioTracksTitle.
  ///
  /// In en, this message translates to:
  /// **'Audio'**
  String get playerAudioTracksTitle;

  /// No description provided for @playerSubtitleTracksTitle.
  ///
  /// In en, this message translates to:
  /// **'Subtitles'**
  String get playerSubtitleTracksTitle;

  /// No description provided for @playerSettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get playerSettingsTitle;

  /// Button: the player stops taking touches until unlocked; playback goes on.
  ///
  /// In en, this message translates to:
  /// **'Lock screen'**
  String get playerLockScreen;

  /// The plate a tap on a locked player shows.
  ///
  /// In en, this message translates to:
  /// **'Unlock'**
  String get playerUnlockScreen;

  /// Read out over a locked player.
  ///
  /// In en, this message translates to:
  /// **'Screen locked. Tap to unlock'**
  String get playerScreenLocked;

  /// Label of the player slider that sets the screen brightness.
  ///
  /// In en, this message translates to:
  /// **'Brightness'**
  String get playerBrightness;

  /// Label of the player slider that sets the playback volume.
  ///
  /// In en, this message translates to:
  /// **'Volume'**
  String get playerVolume;

  /// No description provided for @playerDecoderSettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Decoder'**
  String get playerDecoderSettingsTitle;

  /// No description provided for @playerDecoderSettingsDescription.
  ///
  /// In en, this message translates to:
  /// **'Only change if video stutters or glitches.'**
  String get playerDecoderSettingsDescription;

  /// No description provided for @playerDecoderAutoSafe.
  ///
  /// In en, this message translates to:
  /// **'Auto (recommended)'**
  String get playerDecoderAutoSafe;

  /// No description provided for @playerDecoderMediacodec.
  ///
  /// In en, this message translates to:
  /// **'MediaCodec'**
  String get playerDecoderMediacodec;

  /// No description provided for @playerDecoderMediacodecCopy.
  ///
  /// In en, this message translates to:
  /// **'MediaCodec (copy-back)'**
  String get playerDecoderMediacodecCopy;

  /// No description provided for @playerDecoderSoftwareOnly.
  ///
  /// In en, this message translates to:
  /// **'Software only'**
  String get playerDecoderSoftwareOnly;

  /// No description provided for @playerDebandTitle.
  ///
  /// In en, this message translates to:
  /// **'Debanding'**
  String get playerDebandTitle;

  /// No description provided for @playerDebandDescription.
  ///
  /// In en, this message translates to:
  /// **'Smooths color banding in dark scenes.'**
  String get playerDebandDescription;

  /// No description provided for @playerPlaybackSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Playback'**
  String get playerPlaybackSectionTitle;

  /// No description provided for @playerPlaybackSpeedTitle.
  ///
  /// In en, this message translates to:
  /// **'Playback speed'**
  String get playerPlaybackSpeedTitle;

  /// No description provided for @playerStreamServerTitle.
  ///
  /// In en, this message translates to:
  /// **'Server'**
  String get playerStreamServerTitle;

  /// No description provided for @playerQualitySwitchFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t switch quality.'**
  String get playerQualitySwitchFailed;

  /// No description provided for @playerServerSwitchFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t switch server.'**
  String get playerServerSwitchFailed;

  /// No description provided for @playerVideoFitTitle.
  ///
  /// In en, this message translates to:
  /// **'Video fit'**
  String get playerVideoFitTitle;

  /// A playback speed, as 1.5×.
  ///
  /// In en, this message translates to:
  /// **'{rate}×'**
  String playerPlaybackRate(double rate);

  /// No description provided for @playerSubtitleAppearanceTitle.
  ///
  /// In en, this message translates to:
  /// **'Subtitle appearance'**
  String get playerSubtitleAppearanceTitle;

  /// No description provided for @playerSubtitleLibassLabel.
  ///
  /// In en, this message translates to:
  /// **'Improved ASS/SSA rendering'**
  String get playerSubtitleLibassLabel;

  /// No description provided for @playerSubtitleLibassDescription.
  ///
  /// In en, this message translates to:
  /// **'Preserves ASS/SSA fonts, styles, and positioned signs.'**
  String get playerSubtitleLibassDescription;

  /// No description provided for @playerSubtitleSizeLabel.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get playerSubtitleSizeLabel;

  /// No description provided for @playerSubtitleColorLabel.
  ///
  /// In en, this message translates to:
  /// **'Text color'**
  String get playerSubtitleColorLabel;

  /// No description provided for @playerSubtitleBackgroundLabel.
  ///
  /// In en, this message translates to:
  /// **'Background'**
  String get playerSubtitleBackgroundLabel;

  /// No description provided for @playerSubtitlePositionLabel.
  ///
  /// In en, this message translates to:
  /// **'Position'**
  String get playerSubtitlePositionLabel;

  /// No description provided for @playerSubtitleResetAction.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get playerSubtitleResetAction;

  /// No description provided for @playerSubtitleSizeSample.
  ///
  /// In en, this message translates to:
  /// **'Aa'**
  String get playerSubtitleSizeSample;

  /// No description provided for @playerSubtitleSizeSmaller.
  ///
  /// In en, this message translates to:
  /// **'Smaller'**
  String get playerSubtitleSizeSmaller;

  /// No description provided for @playerSubtitleSizeNormal.
  ///
  /// In en, this message translates to:
  /// **'Normal'**
  String get playerSubtitleSizeNormal;

  /// No description provided for @playerSubtitleSizeLarger.
  ///
  /// In en, this message translates to:
  /// **'Larger'**
  String get playerSubtitleSizeLarger;

  /// No description provided for @playerSubtitleSizeLargest.
  ///
  /// In en, this message translates to:
  /// **'Largest'**
  String get playerSubtitleSizeLargest;

  /// No description provided for @playerSubtitleOverrideHint.
  ///
  /// In en, this message translates to:
  /// **'A custom color, background, or position replaces the release’s styling: styled signs become plain text.'**
  String get playerSubtitleOverrideHint;

  /// No description provided for @playerAdvancedTitle.
  ///
  /// In en, this message translates to:
  /// **'Advanced'**
  String get playerAdvancedTitle;

  /// No description provided for @playerAdvancedSummary.
  ///
  /// In en, this message translates to:
  /// **'Decoder: {decoder} · ASS rendering: {ass}'**
  String playerAdvancedSummary(String decoder, String ass);

  /// No description provided for @playerSettingOn.
  ///
  /// In en, this message translates to:
  /// **'on'**
  String get playerSettingOn;

  /// No description provided for @playerSettingOff.
  ///
  /// In en, this message translates to:
  /// **'off'**
  String get playerSettingOff;

  /// No description provided for @playerDecoderAutoShort.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get playerDecoderAutoShort;

  /// No description provided for @playerRestartHint.
  ///
  /// In en, this message translates to:
  /// **'Changing the decoder or ASS rendering restarts playback at the current position.'**
  String get playerRestartHint;

  /// No description provided for @playerDecoderRestartHint.
  ///
  /// In en, this message translates to:
  /// **'Changing the decoder restarts the video at the current position.'**
  String get playerDecoderRestartHint;

  /// No description provided for @playerSubtitleColorWhite.
  ///
  /// In en, this message translates to:
  /// **'White'**
  String get playerSubtitleColorWhite;

  /// No description provided for @playerSubtitleColorYellow.
  ///
  /// In en, this message translates to:
  /// **'Yellow'**
  String get playerSubtitleColorYellow;

  /// No description provided for @playerSubtitleColorCyan.
  ///
  /// In en, this message translates to:
  /// **'Cyan'**
  String get playerSubtitleColorCyan;

  /// No description provided for @playerSubtitleBackgroundNone.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get playerSubtitleBackgroundNone;

  /// No description provided for @playerSubtitleBackgroundTranslucent.
  ///
  /// In en, this message translates to:
  /// **'Translucent'**
  String get playerSubtitleBackgroundTranslucent;

  /// No description provided for @playerSubtitleBackgroundSolid.
  ///
  /// In en, this message translates to:
  /// **'Solid'**
  String get playerSubtitleBackgroundSolid;

  /// No description provided for @playerSubtitlePositionLow.
  ///
  /// In en, this message translates to:
  /// **'Lower'**
  String get playerSubtitlePositionLow;

  /// No description provided for @playerSubtitlePositionStandard.
  ///
  /// In en, this message translates to:
  /// **'Standard'**
  String get playerSubtitlePositionStandard;

  /// No description provided for @playerSubtitlePositionHigh.
  ///
  /// In en, this message translates to:
  /// **'Higher'**
  String get playerSubtitlePositionHigh;

  /// No description provided for @playerTrackAuto.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get playerTrackAuto;

  /// No description provided for @playerTrackOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get playerTrackOff;

  /// A track with no title, known language or codec.
  ///
  /// In en, this message translates to:
  /// **'Track'**
  String get playerTrackUnnamed;

  /// No description provided for @playerTrackLanguageEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get playerTrackLanguageEnglish;

  /// No description provided for @playerTrackLanguageJapanese.
  ///
  /// In en, this message translates to:
  /// **'Japanese'**
  String get playerTrackLanguageJapanese;

  /// No description provided for @playerTrackLanguageRussian.
  ///
  /// In en, this message translates to:
  /// **'Russian'**
  String get playerTrackLanguageRussian;

  /// No description provided for @playerTracksUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Not available'**
  String get playerTracksUnavailable;

  /// No description provided for @invalidRouteArgumentsMessage.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t open this screen.'**
  String get invalidRouteArgumentsMessage;

  /// No description provided for @playerPlayButton.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get playerPlayButton;

  /// No description provided for @playerPauseButton.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get playerPauseButton;

  /// No description provided for @savedTorrentsAddButton.
  ///
  /// In en, this message translates to:
  /// **'Add torrent'**
  String get savedTorrentsAddButton;

  /// No description provided for @savedTorrentsAddTitle.
  ///
  /// In en, this message translates to:
  /// **'Add torrent'**
  String get savedTorrentsAddTitle;

  /// No description provided for @savedTorrentsMagnetLabel.
  ///
  /// In en, this message translates to:
  /// **'Magnet link'**
  String get savedTorrentsMagnetLabel;

  /// No description provided for @savedTorrentsPasteTooltip.
  ///
  /// In en, this message translates to:
  /// **'Paste from clipboard'**
  String get savedTorrentsPasteTooltip;

  /// No description provided for @savedTorrentsNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get savedTorrentsNameLabel;

  /// No description provided for @savedTorrentsInvalidMagnet.
  ///
  /// In en, this message translates to:
  /// **'Not a magnet link with a torrent hash (xt=urn:btih:…).'**
  String get savedTorrentsInvalidMagnet;

  /// No description provided for @savedTorrentsSaveButton.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get savedTorrentsSaveButton;

  /// No description provided for @savedTorrentsDuplicate.
  ///
  /// In en, this message translates to:
  /// **'Already added as “{title}”'**
  String savedTorrentsDuplicate(String title);

  /// No description provided for @commonMoreActions.
  ///
  /// In en, this message translates to:
  /// **'More actions'**
  String get commonMoreActions;

  /// No description provided for @savedTorrentsRename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get savedTorrentsRename;

  /// No description provided for @savedTorrentsCopyLink.
  ///
  /// In en, this message translates to:
  /// **'Copy link'**
  String get savedTorrentsCopyLink;

  /// No description provided for @savedTorrentsLinkCopied.
  ///
  /// In en, this message translates to:
  /// **'Link copied'**
  String get savedTorrentsLinkCopied;

  /// No description provided for @savedTorrentsDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get savedTorrentsDelete;

  /// No description provided for @savedTorrentsAddedOn.
  ///
  /// In en, this message translates to:
  /// **'Added {date}'**
  String savedTorrentsAddedOn(String date);

  /// No description provided for @savedTorrentsOpenedOn.
  ///
  /// In en, this message translates to:
  /// **'Opened {date}'**
  String savedTorrentsOpenedOn(String date);

  /// No description provided for @downloadStorageClearCache.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get downloadStorageClearCache;

  /// No description provided for @downloadsLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading downloaded files'**
  String get downloadsLoading;

  /// No description provided for @downloadDeleteFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t delete the files. One may still be open.'**
  String get downloadDeleteFailed;

  /// No description provided for @playerResumedFrom.
  ///
  /// In en, this message translates to:
  /// **'Resumed from {position}'**
  String playerResumedFrom(String position);

  /// No description provided for @playerStartOver.
  ///
  /// In en, this message translates to:
  /// **'Start over'**
  String get playerStartOver;

  /// No description provided for @playerResumingFrom.
  ///
  /// In en, this message translates to:
  /// **'Picking up at {position}'**
  String playerResumingFrom(String position);

  /// No description provided for @playerStartingOver.
  ///
  /// In en, this message translates to:
  /// **'Starting from the beginning'**
  String get playerStartingOver;

  /// No description provided for @playerStartedOver.
  ///
  /// In en, this message translates to:
  /// **'Playing from the beginning'**
  String get playerStartedOver;

  /// No description provided for @playerResumeFromAction.
  ///
  /// In en, this message translates to:
  /// **'From {position}'**
  String playerResumeFromAction(String position);

  /// No description provided for @playerPlayNext.
  ///
  /// In en, this message translates to:
  /// **'Next episode'**
  String get playerPlayNext;

  /// A part of the player timeline, named over the time while seeking: Opening · 1:32
  ///
  /// In en, this message translates to:
  /// **'Opening'**
  String get playerPartOpening;

  /// No description provided for @playerPartEnding.
  ///
  /// In en, this message translates to:
  /// **'Ending'**
  String get playerPartEnding;

  /// No description provided for @playerPartRecap.
  ///
  /// In en, this message translates to:
  /// **'Recap'**
  String get playerPartRecap;

  /// No description provided for @playerSkipOpening.
  ///
  /// In en, this message translates to:
  /// **'Skip opening'**
  String get playerSkipOpening;

  /// No description provided for @playerSkipRecap.
  ///
  /// In en, this message translates to:
  /// **'Skip recap'**
  String get playerSkipRecap;

  /// No description provided for @playerSkipForward.
  ///
  /// In en, this message translates to:
  /// **'+{seconds} s'**
  String playerSkipForward(int seconds);

  /// No description provided for @playerSkipForwardTooltip.
  ///
  /// In en, this message translates to:
  /// **'Skip {seconds} seconds'**
  String playerSkipForwardTooltip(int seconds);

  /// No description provided for @watchProgressWatched.
  ///
  /// In en, this message translates to:
  /// **'Watched'**
  String get watchProgressWatched;

  /// No description provided for @watchProgressStoppedAt.
  ///
  /// In en, this message translates to:
  /// **'Stopped at {position} of {duration}'**
  String watchProgressStoppedAt(String position, String duration);

  /// No description provided for @watchProgressContinueButton.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get watchProgressContinueButton;

  /// No description provided for @watchProgressPlayNextButton.
  ///
  /// In en, this message translates to:
  /// **'Play next'**
  String get watchProgressPlayNextButton;

  /// No description provided for @watchProgressWatchButton.
  ///
  /// In en, this message translates to:
  /// **'Watch'**
  String get watchProgressWatchButton;

  /// No description provided for @watchProgressLastFile.
  ///
  /// In en, this message translates to:
  /// **'Last watched: {fileName}'**
  String watchProgressLastFile(String fileName);

  /// No description provided for @continueWatchingTitle.
  ///
  /// In en, this message translates to:
  /// **'Continue watching'**
  String get continueWatchingTitle;

  /// No description provided for @continueWatchingRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove from list'**
  String get continueWatchingRemove;

  /// No description provided for @animeListHeadingPopularity.
  ///
  /// In en, this message translates to:
  /// **'Popular'**
  String get animeListHeadingPopularity;

  /// No description provided for @animeListHeadingScore.
  ///
  /// In en, this message translates to:
  /// **'Top rated'**
  String get animeListHeadingScore;

  /// No description provided for @animeListHeadingAiredOn.
  ///
  /// In en, this message translates to:
  /// **'Latest'**
  String get animeListHeadingAiredOn;

  /// No description provided for @recentlyWatchedTitle.
  ///
  /// In en, this message translates to:
  /// **'Recently watched'**
  String get recentlyWatchedTitle;

  /// No description provided for @watchSourceUsedBadge.
  ///
  /// In en, this message translates to:
  /// **'Watched'**
  String get watchSourceUsedBadge;

  /// No description provided for @playerEpisodesTitle.
  ///
  /// In en, this message translates to:
  /// **'Episodes'**
  String get playerEpisodesTitle;

  /// No description provided for @playerNowPlaying.
  ///
  /// In en, this message translates to:
  /// **'Now playing'**
  String get playerNowPlaying;

  /// No description provided for @playerDetailedStats.
  ///
  /// In en, this message translates to:
  /// **'Technical details'**
  String get playerDetailedStats;

  /// No description provided for @playerDetailedStatsHint.
  ///
  /// In en, this message translates to:
  /// **'Peers, decoder and codecs over the video'**
  String get playerDetailedStatsHint;

  /// No description provided for @playerBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get playerBack;

  /// No description provided for @playerEpisodeNumber.
  ///
  /// In en, this message translates to:
  /// **'Episode {number}'**
  String playerEpisodeNumber(int number);

  /// No description provided for @playerEpisodePosition.
  ///
  /// In en, this message translates to:
  /// **'{position} of {total}'**
  String playerEpisodePosition(int position, int total);

  /// No description provided for @playerEpisodeOfTotal.
  ///
  /// In en, this message translates to:
  /// **'of {total}'**
  String playerEpisodeOfTotal(int total);

  /// No description provided for @playerTimeLeft.
  ///
  /// In en, this message translates to:
  /// **'{time} left'**
  String playerTimeLeft(String time);

  /// No description provided for @playerMute.
  ///
  /// In en, this message translates to:
  /// **'Mute'**
  String get playerMute;

  /// No description provided for @playerUnmute.
  ///
  /// In en, this message translates to:
  /// **'Unmute'**
  String get playerUnmute;

  /// No description provided for @playerAudioAndSubtitles.
  ///
  /// In en, this message translates to:
  /// **'Audio & subtitles'**
  String get playerAudioAndSubtitles;

  /// No description provided for @playerPictureInPicture.
  ///
  /// In en, this message translates to:
  /// **'Picture in picture'**
  String get playerPictureInPicture;

  /// No description provided for @playerPictureInPictureOff.
  ///
  /// In en, this message translates to:
  /// **'Picture in picture is turned off for Iris in system settings.'**
  String get playerPictureInPictureOff;

  /// No description provided for @playerPictureInPictureFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t open the mini player.'**
  String get playerPictureInPictureFailed;

  /// No description provided for @playerRestoreFromPictureInPicture.
  ///
  /// In en, this message translates to:
  /// **'Restore player'**
  String get playerRestoreFromPictureInPicture;

  /// No description provided for @playerPlayingInPictureInPicture.
  ///
  /// In en, this message translates to:
  /// **'Playing in picture in picture'**
  String get playerPlayingInPictureInPicture;

  /// No description provided for @playerClosePictureInPicture.
  ///
  /// In en, this message translates to:
  /// **'Close mini player'**
  String get playerClosePictureInPicture;

  /// No description provided for @playerEnterFullscreen.
  ///
  /// In en, this message translates to:
  /// **'Full screen'**
  String get playerEnterFullscreen;

  /// No description provided for @playerExitFullscreen.
  ///
  /// In en, this message translates to:
  /// **'Exit full screen'**
  String get playerExitFullscreen;

  /// No description provided for @playerCloseEpisodes.
  ///
  /// In en, this message translates to:
  /// **'Close episodes'**
  String get playerCloseEpisodes;

  /// Shown briefly after a pinch makes the video fill the screen, cropping its edges.
  ///
  /// In en, this message translates to:
  /// **'Fill screen'**
  String get playerZoomFill;

  /// Shown briefly after a pinch fits the whole video back into the screen.
  ///
  /// In en, this message translates to:
  /// **'Fit to screen'**
  String get playerZoomFit;

  /// No description provided for @playerRate.
  ///
  /// In en, this message translates to:
  /// **'{value}/s'**
  String playerRate(String value);

  /// No description provided for @byteUnitB.
  ///
  /// In en, this message translates to:
  /// **'B'**
  String get byteUnitB;

  /// No description provided for @byteUnitKB.
  ///
  /// In en, this message translates to:
  /// **'KB'**
  String get byteUnitKB;

  /// No description provided for @byteUnitMB.
  ///
  /// In en, this message translates to:
  /// **'MB'**
  String get byteUnitMB;

  /// No description provided for @byteUnitGB.
  ///
  /// In en, this message translates to:
  /// **'GB'**
  String get byteUnitGB;

  /// No description provided for @playerTimePosition.
  ///
  /// In en, this message translates to:
  /// **'{position} of {duration}'**
  String playerTimePosition(String position, String duration);

  /// No description provided for @playerSeekBarLabel.
  ///
  /// In en, this message translates to:
  /// **'Playback position'**
  String get playerSeekBarLabel;

  /// No description provided for @animeDetailsChooseSourceButton.
  ///
  /// In en, this message translates to:
  /// **'Choose source'**
  String get animeDetailsChooseSourceButton;

  /// No description provided for @animeEpisodeCount.
  ///
  /// In en, this message translates to:
  /// **'{value} {count, plural, =1{episode} other{episodes}}'**
  String animeEpisodeCount(String value, int count);

  /// No description provided for @watchSourceSeeders.
  ///
  /// In en, this message translates to:
  /// **'{value} {count, plural, =1{seeder} other{seeders}}'**
  String watchSourceSeeders(String value, int count);

  /// No description provided for @watchSourceDownloads.
  ///
  /// In en, this message translates to:
  /// **'{value} {count, plural, =1{download} other{downloads}}'**
  String watchSourceDownloads(String value, int count);

  /// No description provided for @searchClearTooltip.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get searchClearTooltip;

  /// No description provided for @searchCancelButton.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get searchCancelButton;

  /// No description provided for @animeDetailsFactKind.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get animeDetailsFactKind;

  /// No description provided for @animeDetailsFactStatus.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get animeDetailsFactStatus;

  /// No description provided for @animeDetailsFactEpisodes.
  ///
  /// In en, this message translates to:
  /// **'Episodes'**
  String get animeDetailsFactEpisodes;

  /// No description provided for @animeDetailsFactScore.
  ///
  /// In en, this message translates to:
  /// **'Score'**
  String get animeDetailsFactScore;

  /// No description provided for @animeDetailsFactAired.
  ///
  /// In en, this message translates to:
  /// **'Aired'**
  String get animeDetailsFactAired;

  /// No description provided for @animeDetailsEpisodesAired.
  ///
  /// In en, this message translates to:
  /// **'{aired} of {total}'**
  String animeDetailsEpisodesAired(String aired, String total);

  /// No description provided for @animeDetailsDescriptionTitle.
  ///
  /// In en, this message translates to:
  /// **'Synopsis'**
  String get animeDetailsDescriptionTitle;

  /// No description provided for @animeDetailsShowCover.
  ///
  /// In en, this message translates to:
  /// **'Show original cover'**
  String get animeDetailsShowCover;

  /// No description provided for @animeDetailsShowHalftone.
  ///
  /// In en, this message translates to:
  /// **'Show halftone'**
  String get animeDetailsShowHalftone;

  /// No description provided for @watchSourcesColumnRelease.
  ///
  /// In en, this message translates to:
  /// **'Release'**
  String get watchSourcesColumnRelease;

  /// No description provided for @watchSourcesColumnSize.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get watchSourcesColumnSize;

  /// No description provided for @watchSourcesColumnSeeders.
  ///
  /// In en, this message translates to:
  /// **'Seeders'**
  String get watchSourcesColumnSeeders;

  /// No description provided for @watchSourcesColumnDownloads.
  ///
  /// In en, this message translates to:
  /// **'Downloads'**
  String get watchSourcesColumnDownloads;

  /// No description provided for @watchSourcesColumnDate.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get watchSourcesColumnDate;

  /// Unfolds the rest of a list.
  ///
  /// In en, this message translates to:
  /// **'{count} more'**
  String commonShowMore(int count);

  /// No description provided for @commonShowLess.
  ///
  /// In en, this message translates to:
  /// **'Show less'**
  String get commonShowLess;

  /// No description provided for @animeKindSpecial.
  ///
  /// In en, this message translates to:
  /// **'Special'**
  String get animeKindSpecial;

  /// No description provided for @animeKindTvSpecial.
  ///
  /// In en, this message translates to:
  /// **'TV special'**
  String get animeKindTvSpecial;

  /// No description provided for @animeDetailsRelatedTitle.
  ///
  /// In en, this message translates to:
  /// **'Related'**
  String get animeDetailsRelatedTitle;

  /// No description provided for @animeRelationPrequel.
  ///
  /// In en, this message translates to:
  /// **'Prequel'**
  String get animeRelationPrequel;

  /// No description provided for @animeRelationSequel.
  ///
  /// In en, this message translates to:
  /// **'Sequel'**
  String get animeRelationSequel;

  /// No description provided for @animeRelationParentStory.
  ///
  /// In en, this message translates to:
  /// **'Parent story'**
  String get animeRelationParentStory;

  /// No description provided for @animeRelationFullStory.
  ///
  /// In en, this message translates to:
  /// **'Full story'**
  String get animeRelationFullStory;

  /// No description provided for @animeRelationSideStory.
  ///
  /// In en, this message translates to:
  /// **'Side story'**
  String get animeRelationSideStory;

  /// No description provided for @animeRelationAlternativeSetting.
  ///
  /// In en, this message translates to:
  /// **'Alternative setting'**
  String get animeRelationAlternativeSetting;

  /// No description provided for @animeRelationAlternativeVersion.
  ///
  /// In en, this message translates to:
  /// **'Alternative version'**
  String get animeRelationAlternativeVersion;

  /// No description provided for @animeRelationSpinOff.
  ///
  /// In en, this message translates to:
  /// **'Spin-off'**
  String get animeRelationSpinOff;

  /// No description provided for @animeRelationSummary.
  ///
  /// In en, this message translates to:
  /// **'Summary'**
  String get animeRelationSummary;

  /// No description provided for @animeRelationCharacter.
  ///
  /// In en, this message translates to:
  /// **'Shared characters'**
  String get animeRelationCharacter;

  /// No description provided for @animeRelationOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get animeRelationOther;

  /// No description provided for @navigationProfile.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get navigationProfile;

  /// No description provided for @profileSignInTitle.
  ///
  /// In en, this message translates to:
  /// **'Shikimori account'**
  String get profileSignInTitle;

  /// No description provided for @profileSignInMessage.
  ///
  /// In en, this message translates to:
  /// **'Sync your lists, episode progress, and friends from Shikimori'**
  String get profileSignInMessage;

  /// No description provided for @profileSignInUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Sign-in is not set up in this build'**
  String get profileSignInUnavailable;

  /// No description provided for @profileSigningIn.
  ///
  /// In en, this message translates to:
  /// **'Waiting for Shikimori'**
  String get profileSigningIn;

  /// No description provided for @profileSignInNetworkError.
  ///
  /// In en, this message translates to:
  /// **'No response from Shikimori.'**
  String get profileSignInNetworkError;

  /// No description provided for @profileSignInRejected.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t sign in.'**
  String get profileSignInRejected;

  /// No description provided for @profileSessionExpired.
  ///
  /// In en, this message translates to:
  /// **'Session expired. Sign in again.'**
  String get profileSessionExpired;

  /// No description provided for @userRateTitle.
  ///
  /// In en, this message translates to:
  /// **'My list'**
  String get userRateTitle;

  /// No description provided for @userRateAdd.
  ///
  /// In en, this message translates to:
  /// **'Add to list'**
  String get userRateAdd;

  /// No description provided for @userRateRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove from list'**
  String get userRateRemove;

  /// No description provided for @userRateStatusPlanned.
  ///
  /// In en, this message translates to:
  /// **'Planned'**
  String get userRateStatusPlanned;

  /// No description provided for @userRateStatusWatching.
  ///
  /// In en, this message translates to:
  /// **'Watching'**
  String get userRateStatusWatching;

  /// No description provided for @userRateStatusRewatching.
  ///
  /// In en, this message translates to:
  /// **'Rewatching'**
  String get userRateStatusRewatching;

  /// No description provided for @userRateStatusCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get userRateStatusCompleted;

  /// No description provided for @userRateStatusOnHold.
  ///
  /// In en, this message translates to:
  /// **'On hold'**
  String get userRateStatusOnHold;

  /// No description provided for @userRateStatusDropped.
  ///
  /// In en, this message translates to:
  /// **'Dropped'**
  String get userRateStatusDropped;

  /// No description provided for @userRateEpisodeLess.
  ///
  /// In en, this message translates to:
  /// **'One episode less'**
  String get userRateEpisodeLess;

  /// No description provided for @userRateEpisodeMore.
  ///
  /// In en, this message translates to:
  /// **'One more episode'**
  String get userRateEpisodeMore;

  /// No description provided for @userRateEpisodesWatched.
  ///
  /// In en, this message translates to:
  /// **'Episodes watched: {count}'**
  String userRateEpisodesWatched(String count);

  /// No description provided for @userRateLoadError.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t load list.'**
  String get userRateLoadError;

  /// No description provided for @userRateSaveError.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t save to Shikimori.'**
  String get userRateSaveError;

  /// No description provided for @userRateScore.
  ///
  /// In en, this message translates to:
  /// **'Score: {score}'**
  String userRateScore(int score);

  /// No description provided for @userRateRate.
  ///
  /// In en, this message translates to:
  /// **'Rate'**
  String get userRateRate;

  /// No description provided for @userRateNoScore.
  ///
  /// In en, this message translates to:
  /// **'No score'**
  String get userRateNoScore;

  /// No description provided for @animeListHideCompleted.
  ///
  /// In en, this message translates to:
  /// **'Not completed'**
  String get animeListHideCompleted;

  /// No description provided for @animeListGenresSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Genres'**
  String get animeListGenresSectionTitle;

  /// No description provided for @animeListSeasonSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Season'**
  String get animeListSeasonSectionTitle;

  /// No description provided for @animeSeasonWinter.
  ///
  /// In en, this message translates to:
  /// **'Winter {year}'**
  String animeSeasonWinter(String year);

  /// No description provided for @animeSeasonSpring.
  ///
  /// In en, this message translates to:
  /// **'Spring {year}'**
  String animeSeasonSpring(String year);

  /// No description provided for @animeSeasonSummer.
  ///
  /// In en, this message translates to:
  /// **'Summer {year}'**
  String animeSeasonSummer(String year);

  /// No description provided for @animeSeasonFall.
  ///
  /// In en, this message translates to:
  /// **'Fall {year}'**
  String animeSeasonFall(String year);

  /// No description provided for @animeListDecade.
  ///
  /// In en, this message translates to:
  /// **'{decade}s'**
  String animeListDecade(String decade);

  /// No description provided for @animeListBefore2000.
  ///
  /// In en, this message translates to:
  /// **'Before 2000'**
  String get animeListBefore2000;

  /// No description provided for @animeListRatingSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Age rating'**
  String get animeListRatingSectionTitle;

  /// No description provided for @animeListDurationSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Episode length'**
  String get animeListDurationSectionTitle;

  /// No description provided for @animeDurationShort.
  ///
  /// In en, this message translates to:
  /// **'Under 10 min'**
  String get animeDurationShort;

  /// No description provided for @animeDurationStandard.
  ///
  /// In en, this message translates to:
  /// **'Under 30 min'**
  String get animeDurationStandard;

  /// No description provided for @animeDurationLong.
  ///
  /// In en, this message translates to:
  /// **'Over 30 min'**
  String get animeDurationLong;

  /// No description provided for @animeNextEpisodeToday.
  ///
  /// In en, this message translates to:
  /// **'today at {time}'**
  String animeNextEpisodeToday(String time);

  /// No description provided for @animeNextEpisodeTomorrow.
  ///
  /// In en, this message translates to:
  /// **'tomorrow at {time}'**
  String animeNextEpisodeTomorrow(String time);

  /// No description provided for @animeNextEpisodeInDays.
  ///
  /// In en, this message translates to:
  /// **'in {count, plural, one{{count} day} other{{count} days}}'**
  String animeNextEpisodeInDays(int count);

  /// No description provided for @animeNextEpisode.
  ///
  /// In en, this message translates to:
  /// **'Episode {episode} {when}'**
  String animeNextEpisode(int episode, String when);

  /// No description provided for @profileListEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing in “{status}”'**
  String profileListEmpty(String status);

  /// No description provided for @profileListLoadError.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t load list.'**
  String get profileListLoadError;

  /// No description provided for @profileListLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading list'**
  String get profileListLoading;

  /// No description provided for @profileFriendsTab.
  ///
  /// In en, this message translates to:
  /// **'Friends'**
  String get profileFriendsTab;

  /// No description provided for @profileFriendsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No friends on Shikimori yet.'**
  String get profileFriendsEmpty;

  /// No description provided for @profileFriendsLoadError.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t load friends.'**
  String get profileFriendsLoadError;

  /// No description provided for @profileFriendsLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading friends'**
  String get profileFriendsLoading;

  /// No description provided for @animeDetailsFriendsTitle.
  ///
  /// In en, this message translates to:
  /// **'Friends'**
  String get animeDetailsFriendsTitle;

  /// No description provided for @appUpdateDownload.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get appUpdateDownload;

  /// No description provided for @appUpdateLater.
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get appUpdateLater;

  /// No description provided for @appUpdateOpenFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t open the download link.'**
  String get appUpdateOpenFailed;

  /// No description provided for @appUpdateNotificationTitle.
  ///
  /// In en, this message translates to:
  /// **'Iris update'**
  String get appUpdateNotificationTitle;

  /// No description provided for @appUpdateNoticeAvailable.
  ///
  /// In en, this message translates to:
  /// **'Version {version} available'**
  String appUpdateNoticeAvailable(String version);

  /// No description provided for @appUpdateNoticeDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading'**
  String get appUpdateNoticeDownloading;

  /// No description provided for @appUpdateNoticeDownloadingVersion.
  ///
  /// In en, this message translates to:
  /// **'Downloading {version}'**
  String appUpdateNoticeDownloadingVersion(String version);

  /// No description provided for @appUpdateNoticeReady.
  ///
  /// In en, this message translates to:
  /// **'Update ready'**
  String get appUpdateNoticeReady;

  /// No description provided for @appUpdateNoticeRestartReady.
  ///
  /// In en, this message translates to:
  /// **'Ready to restart'**
  String get appUpdateNoticeRestartReady;

  /// No description provided for @appUpdateNoticePermissionNeeded.
  ///
  /// In en, this message translates to:
  /// **'Permission needed'**
  String get appUpdateNoticePermissionNeeded;

  /// No description provided for @appUpdateNoticeInstallFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t install'**
  String get appUpdateNoticeInstallFailed;

  /// No description provided for @appUpdateNoticeFailed.
  ///
  /// In en, this message translates to:
  /// **'Download failed'**
  String get appUpdateNoticeFailed;

  /// No description provided for @appUpdateNoticeVerifying.
  ///
  /// In en, this message translates to:
  /// **'Verifying file'**
  String get appUpdateNoticeVerifying;

  /// No description provided for @appUpdateNoticeInstalling.
  ///
  /// In en, this message translates to:
  /// **'Opening installer'**
  String get appUpdateNoticeInstalling;

  /// No description provided for @appUpdateNoticeRestarting.
  ///
  /// In en, this message translates to:
  /// **'Restarting Iris'**
  String get appUpdateNoticeRestarting;

  /// No description provided for @appUpdateWhatsNew.
  ///
  /// In en, this message translates to:
  /// **'What’s new'**
  String get appUpdateWhatsNew;

  /// No description provided for @appUpdateNoNotes.
  ///
  /// In en, this message translates to:
  /// **'No release notes.'**
  String get appUpdateNoNotes;

  /// No description provided for @appUpdateCancelDownload.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get appUpdateCancelDownload;

  /// No description provided for @appUpdateInstall.
  ///
  /// In en, this message translates to:
  /// **'Install'**
  String get appUpdateInstall;

  /// No description provided for @appUpdateRetryInstall.
  ///
  /// In en, this message translates to:
  /// **'Retry install'**
  String get appUpdateRetryInstall;

  /// No description provided for @appUpdateRestart.
  ///
  /// In en, this message translates to:
  /// **'Restart'**
  String get appUpdateRestart;

  /// No description provided for @appUpdateRestartAndUpdate.
  ///
  /// In en, this message translates to:
  /// **'Restart and update'**
  String get appUpdateRestartAndUpdate;

  /// No description provided for @appUpdateDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading'**
  String get appUpdateDownloading;

  /// No description provided for @appUpdateRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get appUpdateRetry;

  /// No description provided for @appUpdateDownloadAgain.
  ///
  /// In en, this message translates to:
  /// **'Download again'**
  String get appUpdateDownloadAgain;

  /// No description provided for @appUpdateProgress.
  ///
  /// In en, this message translates to:
  /// **'{received} / {total}'**
  String appUpdateProgress(String received, String total);

  /// No description provided for @appUpdateFailureNetwork.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t download the update. Network error.'**
  String get appUpdateFailureNetwork;

  /// No description provided for @appUpdateFailureInvalidFile.
  ///
  /// In en, this message translates to:
  /// **'File damaged'**
  String get appUpdateFailureInvalidFile;

  /// No description provided for @appUpdateFailureStorage.
  ///
  /// In en, this message translates to:
  /// **'Not enough storage for the update.'**
  String get appUpdateFailureStorage;

  /// No description provided for @appUpdateFailureInstall.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t open the installer.'**
  String get appUpdateFailureInstall;

  /// No description provided for @appUpdateFailurePermission.
  ///
  /// In en, this message translates to:
  /// **'Allow Iris to install apps in Android settings.'**
  String get appUpdateFailurePermission;

  /// No description provided for @charactersTitle.
  ///
  /// In en, this message translates to:
  /// **'Characters'**
  String get charactersTitle;

  /// Opens the page of all of an anime's characters.
  ///
  /// In en, this message translates to:
  /// **'All {count}'**
  String charactersAll(int count);

  /// No description provided for @charactersMainTitle.
  ///
  /// In en, this message translates to:
  /// **'Main'**
  String get charactersMainTitle;

  /// No description provided for @charactersSupportingTitle.
  ///
  /// In en, this message translates to:
  /// **'Supporting'**
  String get charactersSupportingTitle;

  /// No description provided for @charactersLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading characters'**
  String get charactersLoading;

  /// No description provided for @charactersLoadError.
  ///
  /// In en, this message translates to:
  /// **'Unable to load the characters.'**
  String get charactersLoadError;

  /// No description provided for @charactersEmpty.
  ///
  /// In en, this message translates to:
  /// **'No characters are listed.'**
  String get charactersEmpty;

  /// No description provided for @characterLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading character'**
  String get characterLoading;

  /// No description provided for @characterLoadError.
  ///
  /// In en, this message translates to:
  /// **'Unable to load the character.'**
  String get characterLoadError;

  /// No description provided for @characterDescriptionTitle.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get characterDescriptionTitle;

  /// No description provided for @characterAnimeTitle.
  ///
  /// In en, this message translates to:
  /// **'Anime'**
  String get characterAnimeTitle;

  /// No description provided for @characterFactJapanese.
  ///
  /// In en, this message translates to:
  /// **'Japanese'**
  String get characterFactJapanese;

  /// No description provided for @characterFactAltNames.
  ///
  /// In en, this message translates to:
  /// **'Other names'**
  String get characterFactAltNames;

  /// No description provided for @characterRoleMain.
  ///
  /// In en, this message translates to:
  /// **'Main role'**
  String get characterRoleMain;

  /// No description provided for @characterRoleSupporting.
  ///
  /// In en, this message translates to:
  /// **'Supporting role'**
  String get characterRoleSupporting;

  /// No description provided for @animeDetailsFactNextEpisode.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get animeDetailsFactNextEpisode;

  /// No description provided for @animeDetailsFactStudio.
  ///
  /// In en, this message translates to:
  /// **'Studio'**
  String get animeDetailsFactStudio;

  /// No description provided for @animeDetailsFactGenres.
  ///
  /// In en, this message translates to:
  /// **'Genres'**
  String get animeDetailsFactGenres;

  /// No description provided for @animeDetailsFactRating.
  ///
  /// In en, this message translates to:
  /// **'Rated'**
  String get animeDetailsFactRating;

  /// No description provided for @playerMarked.
  ///
  /// In en, this message translates to:
  /// **'Episode {episode} marked'**
  String playerMarked(int episode);

  /// No description provided for @playerMarkOffer.
  ///
  /// In en, this message translates to:
  /// **'Mark episode {episode} on Shikimori?'**
  String playerMarkOffer(int episode);

  /// No description provided for @playerMarkAction.
  ///
  /// In en, this message translates to:
  /// **'Mark'**
  String get playerMarkAction;

  /// No description provided for @playerMarkFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not mark episode {episode}'**
  String playerMarkFailed(int episode);

  /// No description provided for @playerUnmarkFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not undo'**
  String get playerUnmarkFailed;

  /// No description provided for @playerRestoreFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not restore'**
  String get playerRestoreFailed;

  /// No description provided for @playerMarkUnset.
  ///
  /// In en, this message translates to:
  /// **'Episode {episode} not marked'**
  String playerMarkUnset(int episode);

  /// No description provided for @playerMarkWaiting.
  ///
  /// In en, this message translates to:
  /// **'Episode {episode} waiting to sync'**
  String playerMarkWaiting(int episode);

  /// No description provided for @playerMarkSyncFailed.
  ///
  /// In en, this message translates to:
  /// **'Episode {episode} · sync failed'**
  String playerMarkSyncFailed(int episode);

  /// No description provided for @playerMarkConflict.
  ///
  /// In en, this message translates to:
  /// **'List entry changed elsewhere'**
  String get playerMarkConflict;

  /// No description provided for @playerMarkSaving.
  ///
  /// In en, this message translates to:
  /// **'Marking'**
  String get playerMarkSaving;

  /// No description provided for @playerUnmarkSaving.
  ///
  /// In en, this message translates to:
  /// **'Undoing'**
  String get playerUnmarkSaving;

  /// No description provided for @playerRestoreSaving.
  ///
  /// In en, this message translates to:
  /// **'Restoring mark'**
  String get playerRestoreSaving;

  /// No description provided for @playerMarkShortMarked.
  ///
  /// In en, this message translates to:
  /// **'Marked'**
  String get playerMarkShortMarked;

  /// No description provided for @playerMarkShortUnset.
  ///
  /// In en, this message translates to:
  /// **'Not marked'**
  String get playerMarkShortUnset;

  /// No description provided for @playerMarkShortFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not mark'**
  String get playerMarkShortFailed;

  /// No description provided for @playerMarkShortWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting to sync'**
  String get playerMarkShortWaiting;

  /// No description provided for @playerMarkShortSyncFailed.
  ///
  /// In en, this message translates to:
  /// **'Sync failed'**
  String get playerMarkShortSyncFailed;

  /// No description provided for @playerMarkShortConflict.
  ///
  /// In en, this message translates to:
  /// **'Entry changed'**
  String get playerMarkShortConflict;

  /// No description provided for @playerMarkShortRestoreSaving.
  ///
  /// In en, this message translates to:
  /// **'Restoring'**
  String get playerMarkShortRestoreSaving;

  /// No description provided for @playerMarkRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get playerMarkRestore;

  /// No description provided for @playerMarkExpand.
  ///
  /// In en, this message translates to:
  /// **'Show mark actions'**
  String get playerMarkExpand;

  /// No description provided for @playerMarkCollapse.
  ///
  /// In en, this message translates to:
  /// **'Hide mark actions'**
  String get playerMarkCollapse;

  /// No description provided for @playerMarkDismiss.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get playerMarkDismiss;

  /// No description provided for @playerMarkPreviously.
  ///
  /// In en, this message translates to:
  /// **'Previously: {status}'**
  String playerMarkPreviously(String status);

  /// No description provided for @playerMarkNextPending.
  ///
  /// In en, this message translates to:
  /// **'Next mark: {current} of {total}'**
  String playerMarkNextPending(int current, int total);

  /// No description provided for @profileSigningInHint.
  ///
  /// In en, this message translates to:
  /// **'Complete sign-in in your browser. Returning early cancels it.'**
  String get profileSigningInHint;

  /// No description provided for @profileSignInPortBusy.
  ///
  /// In en, this message translates to:
  /// **'Port 43821 is in use by another app.'**
  String get profileSignInPortBusy;

  /// No description provided for @profileListTab.
  ///
  /// In en, this message translates to:
  /// **'List'**
  String get profileListTab;

  /// No description provided for @profileListEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'Set a status from an anime’s page.'**
  String get profileListEmptyHint;

  /// No description provided for @profileListProgress.
  ///
  /// In en, this message translates to:
  /// **'{watched} of {total} ep.'**
  String profileListProgress(int watched, int total);

  /// No description provided for @profileListWatched.
  ///
  /// In en, this message translates to:
  /// **'{watched} ep.'**
  String profileListWatched(int watched);

  /// No description provided for @commonBrowseCatalog.
  ///
  /// In en, this message translates to:
  /// **'Browse the catalog'**
  String get commonBrowseCatalog;

  /// No description provided for @savedTorrentsAddConfirm.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get savedTorrentsAddConfirm;

  /// No description provided for @savedTorrentsAdding.
  ///
  /// In en, this message translates to:
  /// **'Adding torrent'**
  String get savedTorrentsAdding;

  /// No description provided for @savedTorrentsSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t save the torrent.'**
  String get savedTorrentsSaveFailed;

  /// No description provided for @savedTorrentsDeleted.
  ///
  /// In en, this message translates to:
  /// **'Torrent deleted'**
  String get savedTorrentsDeleted;

  /// No description provided for @savedTorrentsEpisodeWatched.
  ///
  /// In en, this message translates to:
  /// **'Episode {number} watched'**
  String savedTorrentsEpisodeWatched(int number);

  /// No description provided for @savedTorrentsFileWatched.
  ///
  /// In en, this message translates to:
  /// **'Watched: {fileName}'**
  String savedTorrentsFileWatched(String fileName);

  /// No description provided for @commonUndo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get commonUndo;

  /// No description provided for @userRateLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading list'**
  String get userRateLoading;

  /// No description provided for @downloadNoPeers.
  ///
  /// In en, this message translates to:
  /// **'no peers yet'**
  String get downloadNoPeers;

  /// No description provided for @downloadTimeLeftUnderMinute.
  ///
  /// In en, this message translates to:
  /// **'< 1 min left'**
  String get downloadTimeLeftUnderMinute;

  /// No description provided for @downloadTimeLeftMinutes.
  ///
  /// In en, this message translates to:
  /// **'~{minutes} min left'**
  String downloadTimeLeftMinutes(int minutes);

  /// No description provided for @downloadTimeLeftHours.
  ///
  /// In en, this message translates to:
  /// **'~{hours} h {minutes} min left'**
  String downloadTimeLeftHours(int hours, int minutes);

  /// No description provided for @downloadFailedNoSpace.
  ///
  /// In en, this message translates to:
  /// **'Out of storage space'**
  String get downloadFailedNoSpace;

  /// No description provided for @downloadFailedNoAccess.
  ///
  /// In en, this message translates to:
  /// **'Can’t write to downloads folder'**
  String get downloadFailedNoAccess;

  /// No description provided for @downloadFailedFileMissing.
  ///
  /// In en, this message translates to:
  /// **'File not found'**
  String get downloadFailedFileMissing;

  /// No description provided for @downloadFailedCouldNotStart.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t start download'**
  String get downloadFailedCouldNotStart;

  /// No description provided for @downloadSelectionEpisodeTitle.
  ///
  /// In en, this message translates to:
  /// **'Download episodes'**
  String get downloadSelectionEpisodeTitle;

  /// No description provided for @downloadFailedConnectionLost.
  ///
  /// In en, this message translates to:
  /// **'Connection to server lost'**
  String get downloadFailedConnectionLost;

  /// No description provided for @downloadFailedNotDownloadable.
  ///
  /// In en, this message translates to:
  /// **'Streaming only'**
  String get downloadFailedNotDownloadable;

  /// No description provided for @downloadDeleteProgressLost.
  ///
  /// In en, this message translates to:
  /// **'{size} already downloaded will be deleted.'**
  String downloadDeleteProgressLost(String size);

  /// No description provided for @downloadAnnounceCompleted.
  ///
  /// In en, this message translates to:
  /// **'Downloaded: {name}'**
  String downloadAnnounceCompleted(String name);

  /// No description provided for @downloadAnnounceFailed.
  ///
  /// In en, this message translates to:
  /// **'Download failed: {name}'**
  String downloadAnnounceFailed(String name);

  /// No description provided for @watchSourcesMineSection.
  ///
  /// In en, this message translates to:
  /// **'Mine'**
  String get watchSourcesMineSection;

  /// No description provided for @watchSourcesAddOwnTorrent.
  ///
  /// In en, this message translates to:
  /// **'Add your own torrent'**
  String get watchSourcesAddOwnTorrent;

  /// No description provided for @savedTorrentsAddWithShortcut.
  ///
  /// In en, this message translates to:
  /// **'Add torrent ({shortcut})'**
  String savedTorrentsAddWithShortcut(String shortcut);

  /// No description provided for @savedTorrentsOr.
  ///
  /// In en, this message translates to:
  /// **'or'**
  String get savedTorrentsOr;

  /// No description provided for @savedTorrentsChooseFile.
  ///
  /// In en, this message translates to:
  /// **'Choose a .torrent file'**
  String get savedTorrentsChooseFile;

  /// No description provided for @savedTorrentsNotTorrentFile.
  ///
  /// In en, this message translates to:
  /// **'This file is not a torrent.'**
  String get savedTorrentsNotTorrentFile;

  /// No description provided for @savedTorrentsFileTooLarge.
  ///
  /// In en, this message translates to:
  /// **'This file is too large to be a torrent.'**
  String get savedTorrentsFileTooLarge;

  /// No description provided for @savedTorrentsFileReadFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t read the file.'**
  String get savedTorrentsFileReadFailed;

  /// No description provided for @savedTorrentsFromFile.
  ///
  /// In en, this message translates to:
  /// **'from a file'**
  String get savedTorrentsFromFile;

  /// No description provided for @savedTorrentsFromLink.
  ///
  /// In en, this message translates to:
  /// **'from a link'**
  String get savedTorrentsFromLink;

  /// No description provided for @savedTorrentsFileCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 file} other{{count} files}}'**
  String savedTorrentsFileCount(int count);

  /// No description provided for @savedTorrentsClearDraft.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get savedTorrentsClearDraft;

  /// No description provided for @downloadTitleReady.
  ///
  /// In en, this message translates to:
  /// **'{ready} of {total} ready'**
  String downloadTitleReady(int ready, int total);

  /// No description provided for @downloadTitleEmpty.
  ///
  /// In en, this message translates to:
  /// **'No episodes remain on this device.'**
  String get downloadTitleEmpty;

  /// No description provided for @downloadEpisodeLabel.
  ///
  /// In en, this message translates to:
  /// **'Episode {number}'**
  String downloadEpisodeLabel(String number);

  /// No description provided for @downloadOpenAnime.
  ///
  /// In en, this message translates to:
  /// **'Open anime'**
  String get downloadOpenAnime;

  /// No description provided for @downloadStatusDetails.
  ///
  /// In en, this message translates to:
  /// **'Download status'**
  String get downloadStatusDetails;

  /// No description provided for @downloadTitleEpisodeCount.
  ///
  /// In en, this message translates to:
  /// **'{ready} of {total} {total, plural, one{episode} other{episodes}}'**
  String downloadTitleEpisodeCount(int ready, int total);

  /// No description provided for @downloadDeleteAll.
  ///
  /// In en, this message translates to:
  /// **'Delete all episodes'**
  String get downloadDeleteAll;

  /// No description provided for @animeListDemographicsSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Audience'**
  String get animeListDemographicsSectionTitle;

  /// No description provided for @animeListThemesSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Themes'**
  String get animeListThemesSectionTitle;

  /// No description provided for @animeListCollapse.
  ///
  /// In en, this message translates to:
  /// **'Show less'**
  String get animeListCollapse;

  /// No description provided for @animeListShowResults.
  ///
  /// In en, this message translates to:
  /// **'Show results'**
  String get animeListShowResults;

  /// No description provided for @animeListShowCount.
  ///
  /// In en, this message translates to:
  /// **'Show {count}'**
  String animeListShowCount(String count);

  /// No description provided for @searchRecentEmpty.
  ///
  /// In en, this message translates to:
  /// **'No recent searches yet.'**
  String get searchRecentEmpty;

  /// No description provided for @searchRecentClear.
  ///
  /// In en, this message translates to:
  /// **'Clear history'**
  String get searchRecentClear;

  /// No description provided for @searchRecentRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove “{query}”'**
  String searchRecentRemove(String query);

  /// No description provided for @animeListRemoveFilter.
  ///
  /// In en, this message translates to:
  /// **'Remove “{filter}” filter'**
  String animeListRemoveFilter(String filter);

  /// No description provided for @animeListFiltersTitle.
  ///
  /// In en, this message translates to:
  /// **'Filters'**
  String get animeListFiltersTitle;

  /// No description provided for @animeListResetFilters.
  ///
  /// In en, this message translates to:
  /// **'Reset filters'**
  String get animeListResetFilters;

  /// No description provided for @animeListShowMore.
  ///
  /// In en, this message translates to:
  /// **'More ({count})'**
  String animeListShowMore(int count);

  /// No description provided for @downloadSelect.
  ///
  /// In en, this message translates to:
  /// **'Select'**
  String get downloadSelect;

  /// No description provided for @downloadDeleteSelected.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Delete} other{Delete {count}}}'**
  String downloadDeleteSelected(int count);

  /// No description provided for @downloadDeleteSelectedTitle.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{Delete {count} download?} other{Delete {count} downloads?}}'**
  String downloadDeleteSelectedTitle(int count);

  /// No description provided for @downloadDeleteSpace.
  ///
  /// In en, this message translates to:
  /// **'About {size} will be freed.'**
  String downloadDeleteSpace(String size);

  /// No description provided for @downloadDeleteUnfinished.
  ///
  /// In en, this message translates to:
  /// **'Unfinished downloads will be canceled.'**
  String get downloadDeleteUnfinished;

  /// No description provided for @downloadDeleting.
  ///
  /// In en, this message translates to:
  /// **'Deleting'**
  String get downloadDeleting;

  /// No description provided for @downloadDeleteSelectionFailed.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{Couldn’t delete {count} download.} other{Couldn’t delete {count} downloads.}}'**
  String downloadDeleteSelectionFailed(int count);

  /// No description provided for @downloadSelectEpisodes.
  ///
  /// In en, this message translates to:
  /// **'Select episodes'**
  String get downloadSelectEpisodes;

  /// No description provided for @downloadSelectFiles.
  ///
  /// In en, this message translates to:
  /// **'Select files'**
  String get downloadSelectFiles;

  /// No description provided for @downloadSelectAll.
  ///
  /// In en, this message translates to:
  /// **'Select all'**
  String get downloadSelectAll;

  /// No description provided for @downloadDeselectAll.
  ///
  /// In en, this message translates to:
  /// **'Deselect all'**
  String get downloadDeselectAll;

  /// No description provided for @playerSourceSelectedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} selected'**
  String playerSourceSelectedCount(int count);

  /// No description provided for @playerSourceNextEpisodes.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{Next episode} other{Next {count} episodes}}'**
  String playerSourceNextEpisodes(int count);

  /// No description provided for @playerSourceNextFiles.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{Next file} other{Next {count} files}}'**
  String playerSourceNextFiles(int count);

  /// No description provided for @playerSourceAllUnwatched.
  ///
  /// In en, this message translates to:
  /// **'Unwatched'**
  String get playerSourceAllUnwatched;

  /// No description provided for @playerSourceDownloadQuality.
  ///
  /// In en, this message translates to:
  /// **'Download quality'**
  String get playerSourceDownloadQuality;

  /// No description provided for @playerSourceDownloaded.
  ///
  /// In en, this message translates to:
  /// **'Downloaded'**
  String get playerSourceDownloaded;

  /// No description provided for @playerSourceDownloadedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} downloaded'**
  String playerSourceDownloadedCount(int count);

  /// No description provided for @playerSourceQueueFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t add to the queue.'**
  String get playerSourceQueueFailed;

  /// No description provided for @playerSourceUnwatched.
  ///
  /// In en, this message translates to:
  /// **'Unwatched'**
  String get playerSourceUnwatched;

  /// No description provided for @playerSourceEpisodeLabel.
  ///
  /// In en, this message translates to:
  /// **'Episode {number}'**
  String playerSourceEpisodeLabel(String number);

  /// No description provided for @playerSourceFileLabel.
  ///
  /// In en, this message translates to:
  /// **'File {number}'**
  String playerSourceFileLabel(String number);

  /// No description provided for @playerEpisodeFiller.
  ///
  /// In en, this message translates to:
  /// **'Filler'**
  String get playerEpisodeFiller;

  /// No description provided for @playerEpisodeRecap.
  ///
  /// In en, this message translates to:
  /// **'Recap'**
  String get playerEpisodeRecap;

  /// No description provided for @downloadSelectedEpisodes.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Download} one{Download {count} episode} other{Download {count} episodes}}'**
  String downloadSelectedEpisodes(int count);

  /// No description provided for @downloadSelectedFiles.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Download} one{Download {count} file} other{Download {count} files}}'**
  String downloadSelectedFiles(int count);

  /// No description provided for @downloadQueueTitle.
  ///
  /// In en, this message translates to:
  /// **'Download queue'**
  String get downloadQueueTitle;

  /// No description provided for @downloadQueueCount.
  ///
  /// In en, this message translates to:
  /// **'Queue · {count}'**
  String downloadQueueCount(int count);

  /// No description provided for @downloadNext.
  ///
  /// In en, this message translates to:
  /// **'Move to front'**
  String get downloadNext;

  /// No description provided for @downloadMore.
  ///
  /// In en, this message translates to:
  /// **'Download more'**
  String get downloadMore;

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// No description provided for @settingsShortcutTooltip.
  ///
  /// In en, this message translates to:
  /// **'Settings · Ctrl+,'**
  String get settingsShortcutTooltip;

  /// No description provided for @settingsSectionAccounts.
  ///
  /// In en, this message translates to:
  /// **'Accounts'**
  String get settingsSectionAccounts;

  /// No description provided for @settingsSectionPlayback.
  ///
  /// In en, this message translates to:
  /// **'Playback'**
  String get settingsSectionPlayback;

  /// No description provided for @settingsSectionAppearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get settingsSectionAppearance;

  /// No description provided for @settingsSectionAbout.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get settingsSectionAbout;

  /// No description provided for @settingsAccountSignedOut.
  ///
  /// In en, this message translates to:
  /// **'Not connected'**
  String get settingsAccountSignedOut;

  /// No description provided for @settingsCheckingSession.
  ///
  /// In en, this message translates to:
  /// **'Checking session'**
  String get settingsCheckingSession;

  /// No description provided for @settingsSigningIn.
  ///
  /// In en, this message translates to:
  /// **'Signing in'**
  String get settingsSigningIn;

  /// No description provided for @settingsAnimejoySignedIn.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get settingsAnimejoySignedIn;

  /// No description provided for @settingsAnimejoyUnverified.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t verify session'**
  String get settingsAnimejoyUnverified;

  /// No description provided for @settingsAnimejoyExpired.
  ///
  /// In en, this message translates to:
  /// **'Session expired. Sign in again.'**
  String get settingsAnimejoyExpired;

  /// No description provided for @settingsAnimejoyVerify.
  ///
  /// In en, this message translates to:
  /// **'Verify'**
  String get settingsAnimejoyVerify;

  /// No description provided for @settingsAnimejoySignInTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign in to AnimeJoy'**
  String get settingsAnimejoySignInTitle;

  /// No description provided for @settingsAnimejoyLoginLabel.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get settingsAnimejoyLoginLabel;

  /// No description provided for @settingsAnimejoyPasswordLabel.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get settingsAnimejoyPasswordLabel;

  /// No description provided for @settingsAnimejoyShowPassword.
  ///
  /// In en, this message translates to:
  /// **'Show password'**
  String get settingsAnimejoyShowPassword;

  /// No description provided for @settingsAnimejoyHidePassword.
  ///
  /// In en, this message translates to:
  /// **'Hide password'**
  String get settingsAnimejoyHidePassword;

  /// No description provided for @settingsAnimejoyLoginRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter username'**
  String get settingsAnimejoyLoginRequired;

  /// No description provided for @settingsAnimejoyPasswordRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter password'**
  String get settingsAnimejoyPasswordRequired;

  /// No description provided for @settingsAnimejoyErrorInvalidCredentials.
  ///
  /// In en, this message translates to:
  /// **'Wrong username or password'**
  String get settingsAnimejoyErrorInvalidCredentials;

  /// No description provided for @settingsAnimejoyErrorNetwork.
  ///
  /// In en, this message translates to:
  /// **'No response from AnimeJoy.'**
  String get settingsAnimejoyErrorNetwork;

  /// No description provided for @settingsAnimejoyErrorUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Sign-in unavailable'**
  String get settingsAnimejoyErrorUnavailable;

  /// No description provided for @settingsDefaultAudioLabel.
  ///
  /// In en, this message translates to:
  /// **'Audio'**
  String get settingsDefaultAudioLabel;

  /// No description provided for @settingsDefaultSubtitlesLabel.
  ///
  /// In en, this message translates to:
  /// **'Subtitles'**
  String get settingsDefaultSubtitlesLabel;

  /// No description provided for @settingsTrackAuto.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get settingsTrackAuto;

  /// No description provided for @settingsAudioJapanese.
  ///
  /// In en, this message translates to:
  /// **'Japanese'**
  String get settingsAudioJapanese;

  /// No description provided for @settingsAudioRussian.
  ///
  /// In en, this message translates to:
  /// **'Russian'**
  String get settingsAudioRussian;

  /// No description provided for @settingsAudioEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get settingsAudioEnglish;

  /// No description provided for @settingsSubtitlesRussian.
  ///
  /// In en, this message translates to:
  /// **'Russian'**
  String get settingsSubtitlesRussian;

  /// No description provided for @settingsSubtitlesEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get settingsSubtitlesEnglish;

  /// No description provided for @settingsSubtitlesOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get settingsSubtitlesOff;

  /// No description provided for @settingsThemeLabel.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get settingsThemeLabel;

  /// No description provided for @settingsThemeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get settingsThemeSystem;

  /// No description provided for @settingsThemeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get settingsThemeLight;

  /// No description provided for @settingsThemeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get settingsThemeDark;

  /// No description provided for @settingsLanguageLabel.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get settingsLanguageLabel;

  /// No description provided for @settingsLanguageSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get settingsLanguageSystem;

  /// No description provided for @settingsLanguageRussian.
  ///
  /// In en, this message translates to:
  /// **'Русский'**
  String get settingsLanguageRussian;

  /// No description provided for @settingsLanguageEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get settingsLanguageEnglish;

  /// No description provided for @settingsAnimeTitleLanguageLabel.
  ///
  /// In en, this message translates to:
  /// **'Anime titles'**
  String get settingsAnimeTitleLanguageLabel;

  /// No description provided for @settingsAnimeTitleLanguageAuto.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get settingsAnimeTitleLanguageAuto;

  /// No description provided for @settingsAnimeTitleLanguageRussian.
  ///
  /// In en, this message translates to:
  /// **'Russian'**
  String get settingsAnimeTitleLanguageRussian;

  /// No description provided for @settingsAnimeTitleLanguageRomaji.
  ///
  /// In en, this message translates to:
  /// **'Romaji'**
  String get settingsAnimeTitleLanguageRomaji;

  /// No description provided for @settingsAnimeTitleLanguageEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get settingsAnimeTitleLanguageEnglish;

  /// No description provided for @settingsEpisodeListLayoutLabel.
  ///
  /// In en, this message translates to:
  /// **'Episodes view'**
  String get settingsEpisodeListLayoutLabel;

  /// No description provided for @settingsEpisodeListLayoutAuto.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get settingsEpisodeListLayoutAuto;

  /// No description provided for @settingsEpisodeListLayoutList.
  ///
  /// In en, this message translates to:
  /// **'List'**
  String get settingsEpisodeListLayoutList;

  /// No description provided for @settingsEpisodeListLayoutGrid.
  ///
  /// In en, this message translates to:
  /// **'Grid'**
  String get settingsEpisodeListLayoutGrid;

  /// No description provided for @settingsAppVersion.
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get settingsAppVersion;

  /// No description provided for @settingsAppVersionUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get settingsAppVersionUnknown;

  /// No description provided for @settingsDiagnosticsLabel.
  ///
  /// In en, this message translates to:
  /// **'Diagnostics'**
  String get settingsDiagnosticsLabel;

  /// No description provided for @settingsCheckUpdates.
  ///
  /// In en, this message translates to:
  /// **'Check'**
  String get settingsCheckUpdates;

  /// No description provided for @settingsUpdateChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking'**
  String get settingsUpdateChecking;

  /// No description provided for @settingsUpdateUpToDate.
  ///
  /// In en, this message translates to:
  /// **'Up to date'**
  String get settingsUpdateUpToDate;

  /// No description provided for @settingsUpdateCheckFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t check'**
  String get settingsUpdateCheckFailed;

  /// No description provided for @settingsUpdateOpen.
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get settingsUpdateOpen;

  /// No description provided for @settingsUpdateOpenDetails.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get settingsUpdateOpenDetails;

  /// No description provided for @settingsUpdateAvailableHint.
  ///
  /// In en, this message translates to:
  /// **'Update available'**
  String get settingsUpdateAvailableHint;

  /// No description provided for @animeDetailsBackToDescriptionButton.
  ///
  /// In en, this message translates to:
  /// **'Back to details'**
  String get animeDetailsBackToDescriptionButton;

  /// No description provided for @animeDetailsBackToSourcesButton.
  ///
  /// In en, this message translates to:
  /// **'Back to sources'**
  String get animeDetailsBackToSourcesButton;

  /// No description provided for @animeDetailsSimilarTitle.
  ///
  /// In en, this message translates to:
  /// **'Similar'**
  String get animeDetailsSimilarTitle;

  /// No description provided for @animeKindTv13.
  ///
  /// In en, this message translates to:
  /// **'TV (up to 13 ep.)'**
  String get animeKindTv13;

  /// No description provided for @animeListHideInList.
  ///
  /// In en, this message translates to:
  /// **'Not in my list'**
  String get animeListHideInList;

  /// No description provided for @animeListScoreSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Score'**
  String get animeListScoreSectionTitle;

  /// No description provided for @animeListMinScore.
  ///
  /// In en, this message translates to:
  /// **'{score}+'**
  String animeListMinScore(int score);

  /// No description provided for @animeListOriginSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Source'**
  String get animeListOriginSectionTitle;

  /// No description provided for @animeOriginOriginal.
  ///
  /// In en, this message translates to:
  /// **'Original'**
  String get animeOriginOriginal;

  /// No description provided for @animeOriginManga.
  ///
  /// In en, this message translates to:
  /// **'Manga'**
  String get animeOriginManga;

  /// No description provided for @animeOriginLightNovel.
  ///
  /// In en, this message translates to:
  /// **'Light novel'**
  String get animeOriginLightNovel;

  /// No description provided for @animeOriginVisualNovel.
  ///
  /// In en, this message translates to:
  /// **'Visual novel'**
  String get animeOriginVisualNovel;

  /// No description provided for @animeOriginGame.
  ///
  /// In en, this message translates to:
  /// **'Game'**
  String get animeOriginGame;

  /// No description provided for @catalogShowcaseError.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t load the catalog.'**
  String get catalogShowcaseError;

  /// No description provided for @catalogShelfFromPlanned.
  ///
  /// In en, this message translates to:
  /// **'From Planned'**
  String get catalogShelfFromPlanned;

  /// No description provided for @catalogShelfThisSeason.
  ///
  /// In en, this message translates to:
  /// **'This season'**
  String get catalogShelfThisSeason;

  /// No description provided for @catalogShelfLastSeason.
  ///
  /// In en, this message translates to:
  /// **'Last season'**
  String get catalogShelfLastSeason;

  /// No description provided for @catalogShelfFriends.
  ///
  /// In en, this message translates to:
  /// **'From friends'**
  String get catalogShelfFriends;

  /// No description provided for @catalogShelfSimilarTo.
  ///
  /// In en, this message translates to:
  /// **'Similar to “{title}”'**
  String catalogShelfSimilarTo(String title);

  /// No description provided for @catalogShelfAnother.
  ///
  /// In en, this message translates to:
  /// **'Another'**
  String get catalogShelfAnother;

  /// No description provided for @catalogShelfDiscover.
  ///
  /// In en, this message translates to:
  /// **'Random picks'**
  String get catalogShelfDiscover;

  /// No description provided for @catalogShelfUpcoming.
  ///
  /// In en, this message translates to:
  /// **'Coming soon'**
  String get catalogShelfUpcoming;

  /// No description provided for @catalogShelfShuffle.
  ///
  /// In en, this message translates to:
  /// **'Shuffle'**
  String get catalogShelfShuffle;

  /// No description provided for @catalogShelfScrollLeft.
  ///
  /// In en, this message translates to:
  /// **'Scroll left'**
  String get catalogShelfScrollLeft;

  /// No description provided for @catalogShelfScrollRight.
  ///
  /// In en, this message translates to:
  /// **'Scroll right'**
  String get catalogShelfScrollRight;

  /// No description provided for @catalogPresetAll.
  ///
  /// In en, this message translates to:
  /// **'Full catalog'**
  String get catalogPresetAll;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'ru'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'ru':
      return AppLocalizationsRu();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
