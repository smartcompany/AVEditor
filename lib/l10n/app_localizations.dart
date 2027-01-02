import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_ja.dart';
import 'app_localizations_ko.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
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
    Locale('ja'),
    Locale('ko'),
    Locale('zh'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'EasyCut'**
  String get appTitle;

  /// No description provided for @pickFromGallery.
  ///
  /// In en, this message translates to:
  /// **'Choose from gallery'**
  String get pickFromGallery;

  /// No description provided for @addTimelineMedia.
  ///
  /// In en, this message translates to:
  /// **'Add video or photo'**
  String get addTimelineMedia;

  /// No description provided for @galleryPickerTitle.
  ///
  /// In en, this message translates to:
  /// **'Gallery'**
  String get galleryPickerTitle;

  /// No description provided for @galleryPickerHint.
  ///
  /// In en, this message translates to:
  /// **'Tap to select. Use the top-right icon to enlarge.'**
  String get galleryPickerHint;

  /// No description provided for @galleryBackgroundsHint.
  ///
  /// In en, this message translates to:
  /// **'Tap to select.'**
  String get galleryBackgroundsHint;

  /// No description provided for @galleryPurposeCaptions.
  ///
  /// In en, this message translates to:
  /// **'Pick a video and AI writes the captions'**
  String get galleryPurposeCaptions;

  /// No description provided for @galleryPurposeAllInOne.
  ///
  /// In en, this message translates to:
  /// **'Just pick videos and AI finishes the edit'**
  String get galleryPurposeAllInOne;

  /// No description provided for @galleryPurposeFirstFree.
  ///
  /// In en, this message translates to:
  /// **'First one free'**
  String get galleryPurposeFirstFree;

  /// No description provided for @galleryKindVideos.
  ///
  /// In en, this message translates to:
  /// **'Videos'**
  String get galleryKindVideos;

  /// No description provided for @galleryKindPhotos.
  ///
  /// In en, this message translates to:
  /// **'Photos'**
  String get galleryKindPhotos;

  /// No description provided for @galleryKindLivePhotos.
  ///
  /// In en, this message translates to:
  /// **'Live Photos'**
  String get galleryKindLivePhotos;

  /// No description provided for @galleryEmptyVideos.
  ///
  /// In en, this message translates to:
  /// **'No videos here.'**
  String get galleryEmptyVideos;

  /// No description provided for @galleryEmptyPhotos.
  ///
  /// In en, this message translates to:
  /// **'No photos here.'**
  String get galleryEmptyPhotos;

  /// No description provided for @galleryEmptyLivePhotos.
  ///
  /// In en, this message translates to:
  /// **'No Live Photos here.'**
  String get galleryEmptyLivePhotos;

  /// No description provided for @galleryAlbumRecents.
  ///
  /// In en, this message translates to:
  /// **'Recents'**
  String get galleryAlbumRecents;

  /// No description provided for @galleryAlbumRecentlySaved.
  ///
  /// In en, this message translates to:
  /// **'Recently Saved'**
  String get galleryAlbumRecentlySaved;

  /// No description provided for @galleryAlbumFavorites.
  ///
  /// In en, this message translates to:
  /// **'Favorites'**
  String get galleryAlbumFavorites;

  /// No description provided for @galleryAlbumSelfies.
  ///
  /// In en, this message translates to:
  /// **'Selfies'**
  String get galleryAlbumSelfies;

  /// No description provided for @galleryAlbumPortrait.
  ///
  /// In en, this message translates to:
  /// **'Portrait'**
  String get galleryAlbumPortrait;

  /// No description provided for @galleryAlbumScreenshots.
  ///
  /// In en, this message translates to:
  /// **'Screenshots'**
  String get galleryAlbumScreenshots;

  /// No description provided for @galleryAlbumScreenRecordings.
  ///
  /// In en, this message translates to:
  /// **'Screen Recordings'**
  String get galleryAlbumScreenRecordings;

  /// No description provided for @galleryAlbumPanoramas.
  ///
  /// In en, this message translates to:
  /// **'Panoramas'**
  String get galleryAlbumPanoramas;

  /// No description provided for @galleryAlbumTimelapse.
  ///
  /// In en, this message translates to:
  /// **'Time-lapse'**
  String get galleryAlbumTimelapse;

  /// No description provided for @galleryAlbumSlomo.
  ///
  /// In en, this message translates to:
  /// **'Slo-mo'**
  String get galleryAlbumSlomo;

  /// No description provided for @galleryAlbumCinematic.
  ///
  /// In en, this message translates to:
  /// **'Cinematic'**
  String get galleryAlbumCinematic;

  /// No description provided for @galleryAlbumBursts.
  ///
  /// In en, this message translates to:
  /// **'Bursts'**
  String get galleryAlbumBursts;

  /// No description provided for @galleryAlbumLongExposure.
  ///
  /// In en, this message translates to:
  /// **'Long Exposure'**
  String get galleryAlbumLongExposure;

  /// No description provided for @galleryAlbumAnimated.
  ///
  /// In en, this message translates to:
  /// **'Animated'**
  String get galleryAlbumAnimated;

  /// No description provided for @galleryAlbumSpatial.
  ///
  /// In en, this message translates to:
  /// **'Spatial'**
  String get galleryAlbumSpatial;

  /// No description provided for @gallerySelectedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} selected'**
  String gallerySelectedCount(int count);

  /// No description provided for @galleryAddSelected.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get galleryAddSelected;

  /// No description provided for @galleryAddSelectedCount.
  ///
  /// In en, this message translates to:
  /// **'Add ({count})'**
  String galleryAddSelectedCount(int count);

  /// No description provided for @gallerySelect.
  ///
  /// In en, this message translates to:
  /// **'Select'**
  String get gallerySelect;

  /// No description provided for @galleryDeselect.
  ///
  /// In en, this message translates to:
  /// **'Deselect'**
  String get galleryDeselect;

  /// No description provided for @gallerySelectToggle.
  ///
  /// In en, this message translates to:
  /// **'Toggle selection'**
  String get gallerySelectToggle;

  /// No description provided for @galleryPreviewOpen.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get galleryPreviewOpen;

  /// No description provided for @galleryPhotoPreview.
  ///
  /// In en, this message translates to:
  /// **'Photo'**
  String get galleryPhotoPreview;

  /// No description provided for @galleryVideoPreview.
  ///
  /// In en, this message translates to:
  /// **'Video'**
  String get galleryVideoPreview;

  /// No description provided for @galleryBackToGrid.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get galleryBackToGrid;

  /// No description provided for @galleryManageAccess.
  ///
  /// In en, this message translates to:
  /// **'Add media'**
  String get galleryManageAccess;

  /// No description provided for @galleryRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get galleryRetry;

  /// Button on the photo-access-denied screen: opens the system photo picker, which needs no access.
  ///
  /// In en, this message translates to:
  /// **'Choose in photo picker'**
  String get galleryPickWithoutAccess;

  /// Note under the photo picker button on the access-denied screen.
  ///
  /// In en, this message translates to:
  /// **'Works without access. Only the items you choose are shared with the app.'**
  String get galleryPickWithoutAccessHint;

  /// No description provided for @galleryTabGallery.
  ///
  /// In en, this message translates to:
  /// **'Gallery'**
  String get galleryTabGallery;

  /// No description provided for @galleryTabBackgrounds.
  ///
  /// In en, this message translates to:
  /// **'Backgrounds'**
  String get galleryTabBackgrounds;

  /// No description provided for @galleryBackgroundsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No background templates.'**
  String get galleryBackgroundsEmpty;

  /// No description provided for @galleryBackgroundsLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load backgrounds: {error}'**
  String galleryBackgroundsLoadFailed(String error);

  /// No description provided for @pickFromFiles.
  ///
  /// In en, this message translates to:
  /// **'Choose video file'**
  String get pickFromFiles;

  /// No description provided for @recordVideo.
  ///
  /// In en, this message translates to:
  /// **'Record video'**
  String get recordVideo;

  /// No description provided for @youtubeSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in with YouTube'**
  String get youtubeSignIn;

  /// No description provided for @youtubeSignedIn.
  ///
  /// In en, this message translates to:
  /// **'YouTube connected'**
  String get youtubeSignedIn;

  /// No description provided for @youtubeSignOut.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get youtubeSignOut;

  /// No description provided for @editorTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get editorTitle;

  /// No description provided for @addText.
  ///
  /// In en, this message translates to:
  /// **'Add text'**
  String get addText;

  /// No description provided for @addSticker.
  ///
  /// In en, this message translates to:
  /// **'Add sticker'**
  String get addSticker;

  /// No description provided for @stickerSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search Giphy stickers'**
  String get stickerSearchHint;

  /// No description provided for @stickerPoweredByGiphy.
  ///
  /// In en, this message translates to:
  /// **'Powered by GIPHY'**
  String get stickerPoweredByGiphy;

  /// No description provided for @stickerApiKeyMissing.
  ///
  /// In en, this message translates to:
  /// **'Giphy API key is not configured.'**
  String get stickerApiKeyMissing;

  /// No description provided for @stickerLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load stickers.'**
  String get stickerLoadFailed;

  /// No description provided for @stickerDownloadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not download this sticker.'**
  String get stickerDownloadFailed;

  /// No description provided for @stickerEmpty.
  ///
  /// In en, this message translates to:
  /// **'No stickers found.'**
  String get stickerEmpty;

  /// No description provided for @addTemplateText.
  ///
  /// In en, this message translates to:
  /// **'Add template text'**
  String get addTemplateText;

  /// No description provided for @rotateVideo.
  ///
  /// In en, this message translates to:
  /// **'Rotate video'**
  String get rotateVideo;

  /// No description provided for @export.
  ///
  /// In en, this message translates to:
  /// **'Export'**
  String get export;

  /// No description provided for @uploadShorts.
  ///
  /// In en, this message translates to:
  /// **'Upload to YouTube'**
  String get uploadShorts;

  /// No description provided for @uploadShortsAndTikTok.
  ///
  /// In en, this message translates to:
  /// **'Upload to YouTube & TikTok'**
  String get uploadShortsAndTikTok;

  /// No description provided for @crossPostAlsoTikTok.
  ///
  /// In en, this message translates to:
  /// **'Also post to TikTok'**
  String get crossPostAlsoTikTok;

  /// No description provided for @crossPostAlsoYouTube.
  ///
  /// In en, this message translates to:
  /// **'Also upload to YouTube'**
  String get crossPostAlsoYouTube;

  /// No description provided for @shareTileWithTikTok.
  ///
  /// In en, this message translates to:
  /// **'Can post with TikTok'**
  String get shareTileWithTikTok;

  /// No description provided for @shareTileWithYouTube.
  ///
  /// In en, this message translates to:
  /// **'Can post with YouTube'**
  String get shareTileWithYouTube;

  /// No description provided for @crossPostTikTokOk.
  ///
  /// In en, this message translates to:
  /// **'Also posted to TikTok'**
  String get crossPostTikTokOk;

  /// No description provided for @crossPostTikTokOkPrivate.
  ///
  /// In en, this message translates to:
  /// **'Also posted to TikTok as Only me (app pending TikTok review)'**
  String get crossPostTikTokOkPrivate;

  /// No description provided for @crossPostYouTubeOk.
  ///
  /// In en, this message translates to:
  /// **'Also uploaded to YouTube'**
  String get crossPostYouTubeOk;

  /// No description provided for @crossPostTikTokFailed.
  ///
  /// In en, this message translates to:
  /// **'YouTube uploaded, but TikTok failed: {message}'**
  String crossPostTikTokFailed(String message);

  /// No description provided for @crossPostYouTubeFailed.
  ///
  /// In en, this message translates to:
  /// **'TikTok posted, but YouTube failed: {message}'**
  String crossPostYouTubeFailed(String message);

  /// No description provided for @saveToGallery.
  ///
  /// In en, this message translates to:
  /// **'Save to gallery'**
  String get saveToGallery;

  /// No description provided for @saveToAlbum.
  ///
  /// In en, this message translates to:
  /// **'Save to album'**
  String get saveToAlbum;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @videoNotSelected.
  ///
  /// In en, this message translates to:
  /// **'No video selected.'**
  String get videoNotSelected;

  /// No description provided for @videoPickError.
  ///
  /// In en, this message translates to:
  /// **'Could not open video: {message}'**
  String videoPickError(String message);

  /// No description provided for @videoPickEmpty.
  ///
  /// In en, this message translates to:
  /// **'Could not open this video. It may still be in iCloud — download it in Photos, then try again.'**
  String get videoPickEmpty;

  /// No description provided for @permissionPhotosDenied.
  ///
  /// In en, this message translates to:
  /// **'Photo library access is off. Enable it in Settings.'**
  String get permissionPhotosDenied;

  /// No description provided for @permissionCameraDenied.
  ///
  /// In en, this message translates to:
  /// **'Camera access is off. Enable it in Settings.'**
  String get permissionCameraDenied;

  /// No description provided for @openSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get openSettings;

  /// No description provided for @comingSoon.
  ///
  /// In en, this message translates to:
  /// **'Coming soon'**
  String get comingSoon;

  /// No description provided for @youtubeUploadNeedsSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in with YouTube before uploading. Sign-in is not connected yet, so the upload was not started.'**
  String get youtubeUploadNeedsSignIn;

  /// No description provided for @trimStart.
  ///
  /// In en, this message translates to:
  /// **'Trim start'**
  String get trimStart;

  /// No description provided for @trimEnd.
  ///
  /// In en, this message translates to:
  /// **'Trim end'**
  String get trimEnd;

  /// No description provided for @textOverlayHint.
  ///
  /// In en, this message translates to:
  /// **'Tap to enter text'**
  String get textOverlayHint;

  /// No description provided for @uploadTitleHint.
  ///
  /// In en, this message translates to:
  /// **'Video title'**
  String get uploadTitleHint;

  /// No description provided for @uploadDescriptionHint.
  ///
  /// In en, this message translates to:
  /// **'Description (optional)'**
  String get uploadDescriptionHint;

  /// No description provided for @privacyPublic.
  ///
  /// In en, this message translates to:
  /// **'Public'**
  String get privacyPublic;

  /// No description provided for @privacyUnlisted.
  ///
  /// In en, this message translates to:
  /// **'Unlisted'**
  String get privacyUnlisted;

  /// No description provided for @privacyPrivate.
  ///
  /// In en, this message translates to:
  /// **'Private'**
  String get privacyPrivate;

  /// No description provided for @videoLoadError.
  ///
  /// In en, this message translates to:
  /// **'Could not load video.'**
  String get videoLoadError;

  /// No description provided for @editText.
  ///
  /// In en, this message translates to:
  /// **'Edit text'**
  String get editText;

  /// No description provided for @deleteText.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get deleteText;

  /// No description provided for @deleteTextConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete this text?'**
  String get deleteTextConfirm;

  /// No description provided for @fontSize.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get fontSize;

  /// No description provided for @textColor.
  ///
  /// In en, this message translates to:
  /// **'Color'**
  String get textColor;

  /// No description provided for @textStyle.
  ///
  /// In en, this message translates to:
  /// **'Style'**
  String get textStyle;

  /// No description provided for @textStyleCycle.
  ///
  /// In en, this message translates to:
  /// **'Cycle text style'**
  String get textStyleCycle;

  /// No description provided for @textTemplates.
  ///
  /// In en, this message translates to:
  /// **'Word Art'**
  String get textTemplates;

  /// No description provided for @textTemplatePacks.
  ///
  /// In en, this message translates to:
  /// **'Packs'**
  String get textTemplatePacks;

  /// No description provided for @textStudioTabTemplates.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get textStudioTabTemplates;

  /// No description provided for @textStudioTabTextTemplates.
  ///
  /// In en, this message translates to:
  /// **'Text templates'**
  String get textStudioTabTextTemplates;

  /// No description provided for @textStudioTabFonts.
  ///
  /// In en, this message translates to:
  /// **'Fonts'**
  String get textStudioTabFonts;

  /// No description provided for @textStudioTabStyle.
  ///
  /// In en, this message translates to:
  /// **'Style'**
  String get textStudioTabStyle;

  /// No description provided for @textStudioTabEffects.
  ///
  /// In en, this message translates to:
  /// **'Edit effects'**
  String get textStudioTabEffects;

  /// No description provided for @textStudioTabAnimation.
  ///
  /// In en, this message translates to:
  /// **'Animation'**
  String get textStudioTabAnimation;

  /// No description provided for @textStudioTabBubbles.
  ///
  /// In en, this message translates to:
  /// **'Bubbles'**
  String get textStudioTabBubbles;

  /// No description provided for @textStudioDefault.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get textStudioDefault;

  /// No description provided for @textPackSection.
  ///
  /// In en, this message translates to:
  /// **'Text template server'**
  String get textPackSection;

  /// No description provided for @textPackUrlLabel.
  ///
  /// In en, this message translates to:
  /// **'Pack base URL'**
  String get textPackUrlLabel;

  /// No description provided for @textPackUrlBody.
  ///
  /// In en, this message translates to:
  /// **'Vercel URL for Word Art packs (catalog.json + Lottie). Leave empty to use bundled packs only.'**
  String get textPackUrlBody;

  /// No description provided for @textPackUrlSaved.
  ///
  /// In en, this message translates to:
  /// **'Pack server updated.'**
  String get textPackUrlSaved;

  /// No description provided for @textPackUrlSavePartial.
  ///
  /// In en, this message translates to:
  /// **'Saved, but remote catalog could not be reached. Bundled packs still work.'**
  String get textPackUrlSavePartial;

  /// No description provided for @timelineClip.
  ///
  /// In en, this message translates to:
  /// **'Clip'**
  String get timelineClip;

  /// No description provided for @timelineText.
  ///
  /// In en, this message translates to:
  /// **'Text tracks'**
  String get timelineText;

  /// No description provided for @selectedText.
  ///
  /// In en, this message translates to:
  /// **'Selected text'**
  String get selectedText;

  /// No description provided for @noTextSelected.
  ///
  /// In en, this message translates to:
  /// **'Tap a text bar to edit timing'**
  String get noTextSelected;

  /// No description provided for @durationTotal.
  ///
  /// In en, this message translates to:
  /// **'Total {duration}'**
  String durationTotal(String duration);

  /// No description provided for @trimmedDuration.
  ///
  /// In en, this message translates to:
  /// **'Clip {duration}'**
  String trimmedDuration(String duration);

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @exporting.
  ///
  /// In en, this message translates to:
  /// **'Exporting video…'**
  String get exporting;

  /// No description provided for @exportMinutesLeft.
  ///
  /// In en, this message translates to:
  /// **'About {minutes} min left'**
  String exportMinutesLeft(int minutes);

  /// No description provided for @exportUnderMinuteLeft.
  ///
  /// In en, this message translates to:
  /// **'Less than a minute left'**
  String get exportUnderMinuteLeft;

  /// No description provided for @convertingVideo.
  ///
  /// In en, this message translates to:
  /// **'Converting video…'**
  String get convertingVideo;

  /// No description provided for @loadFailedOffline.
  ///
  /// In en, this message translates to:
  /// **'Could not load. Check your connection and try again.'**
  String get loadFailedOffline;

  /// No description provided for @openingVideo.
  ///
  /// In en, this message translates to:
  /// **'Opening video…'**
  String get openingVideo;

  /// No description provided for @exportSuccess.
  ///
  /// In en, this message translates to:
  /// **'Saved to your library.'**
  String get exportSuccess;

  /// No description provided for @exportFailed.
  ///
  /// In en, this message translates to:
  /// **'Export failed.'**
  String get exportFailed;

  /// No description provided for @exportFailedWithMessage.
  ///
  /// In en, this message translates to:
  /// **'Export failed: {message}'**
  String exportFailedWithMessage(String message);

  /// No description provided for @saveCancelled.
  ///
  /// In en, this message translates to:
  /// **'Save cancelled.'**
  String get saveCancelled;

  /// No description provided for @hideTimeline.
  ///
  /// In en, this message translates to:
  /// **'Hide timeline'**
  String get hideTimeline;

  /// No description provided for @showTimeline.
  ///
  /// In en, this message translates to:
  /// **'Show timeline'**
  String get showTimeline;

  /// No description provided for @resumeEditing.
  ///
  /// In en, this message translates to:
  /// **'Continue editing'**
  String get resumeEditing;

  /// No description provided for @resumeEditingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No text layers · updated {updated}} other{{count} text layers · updated {updated}}}'**
  String resumeEditingSubtitle(int count, String updated);

  /// No description provided for @draftBadge.
  ///
  /// In en, this message translates to:
  /// **'Draft'**
  String get draftBadge;

  /// No description provided for @startNewClip.
  ///
  /// In en, this message translates to:
  /// **'Make another'**
  String get startNewClip;

  /// No description provided for @exportShareHint.
  ///
  /// In en, this message translates to:
  /// **'Share it, then come back to make the next one.'**
  String get exportShareHint;

  /// No description provided for @pushDraftTitle.
  ///
  /// In en, this message translates to:
  /// **'Finish your clip'**
  String get pushDraftTitle;

  /// No description provided for @pushDraftBody24.
  ///
  /// In en, this message translates to:
  /// **'Your edit is still waiting. Open EasyCut to pick up where you left off.'**
  String get pushDraftBody24;

  /// No description provided for @pushDraftBody72.
  ///
  /// In en, this message translates to:
  /// **'Still unfinished — open it and export in a few taps.'**
  String get pushDraftBody72;

  /// No description provided for @pushShareTitle.
  ///
  /// In en, this message translates to:
  /// **'Ready to post?'**
  String get pushShareTitle;

  /// No description provided for @pushShareBody.
  ///
  /// In en, this message translates to:
  /// **'Your export is saved. Share it to YouTube, Instagram, or TikTok.'**
  String get pushShareBody;

  /// No description provided for @pushCatalogTitle.
  ///
  /// In en, this message translates to:
  /// **'New editing tools'**
  String get pushCatalogTitle;

  /// No description provided for @pushCatalogBody.
  ///
  /// In en, this message translates to:
  /// **'Fresh transitions and text styles just landed. Try them on your next clip.'**
  String get pushCatalogBody;

  /// No description provided for @projectsSection.
  ///
  /// In en, this message translates to:
  /// **'Projects'**
  String get projectsSection;

  /// No description provided for @projectsEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get projectsEdit;

  /// No description provided for @projectsDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get projectsDone;

  /// No description provided for @deleteSelected.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get deleteSelected;

  /// No description provided for @noProjectsYet.
  ///
  /// In en, this message translates to:
  /// **'No projects yet. Choose a video above to start.'**
  String get noProjectsYet;

  /// No description provided for @projectListSubtitle.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No text layers} other{{count} text layers}}'**
  String projectListSubtitle(int count);

  /// No description provided for @deleteProject.
  ///
  /// In en, this message translates to:
  /// **'Delete project'**
  String get deleteProject;

  /// No description provided for @deleteProjectConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete this project? This cannot be undone.'**
  String get deleteProjectConfirm;

  /// No description provided for @deleteProjectsConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete {count} projects? This cannot be undone.'**
  String deleteProjectsConfirm(int count);

  /// No description provided for @projectNotFound.
  ///
  /// In en, this message translates to:
  /// **'Saved project could not be found.'**
  String get projectNotFound;

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// No description provided for @settingsNotificationsSection.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get settingsNotificationsSection;

  /// No description provided for @settingsNotificationsMasterTitle.
  ///
  /// In en, this message translates to:
  /// **'Allow notifications'**
  String get settingsNotificationsMasterTitle;

  /// No description provided for @settingsNotificationsMasterBody.
  ///
  /// In en, this message translates to:
  /// **'Reminders from EasyCut. Turn off to stop all of them.'**
  String get settingsNotificationsMasterBody;

  /// No description provided for @settingsNotificationsDraftTitle.
  ///
  /// In en, this message translates to:
  /// **'Unfinished drafts'**
  String get settingsNotificationsDraftTitle;

  /// No description provided for @settingsNotificationsDraftBody.
  ///
  /// In en, this message translates to:
  /// **'Remind you to finish a clip you left mid-edit.'**
  String get settingsNotificationsDraftBody;

  /// No description provided for @settingsNotificationsShareTitle.
  ///
  /// In en, this message translates to:
  /// **'Share reminders'**
  String get settingsNotificationsShareTitle;

  /// No description provided for @settingsNotificationsShareBody.
  ///
  /// In en, this message translates to:
  /// **'Nudge you to post after you export a video.'**
  String get settingsNotificationsShareBody;

  /// No description provided for @settingsNotificationsCatalogTitle.
  ///
  /// In en, this message translates to:
  /// **'New content'**
  String get settingsNotificationsCatalogTitle;

  /// No description provided for @settingsNotificationsCatalogBody.
  ///
  /// In en, this message translates to:
  /// **'Let you know when new transitions or text styles arrive.'**
  String get settingsNotificationsCatalogBody;

  /// No description provided for @noticesTitle.
  ///
  /// In en, this message translates to:
  /// **'Announcements'**
  String get noticesTitle;

  /// No description provided for @noticesNewTooltip.
  ///
  /// In en, this message translates to:
  /// **'New announcements'**
  String get noticesNewTooltip;

  /// No description provided for @noticesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No news yet.'**
  String get noticesEmpty;

  /// No description provided for @noticesFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the news. Check your connection and try again.'**
  String get noticesFailed;

  /// No description provided for @settingsNotificationsNoticeTitle.
  ///
  /// In en, this message translates to:
  /// **'Announcements'**
  String get settingsNotificationsNoticeTitle;

  /// No description provided for @settingsNotificationsNoticeBody.
  ///
  /// In en, this message translates to:
  /// **'News about improvements and fixed problems.'**
  String get settingsNotificationsNoticeBody;

  /// No description provided for @notificationPrefSheetTitle.
  ///
  /// In en, this message translates to:
  /// **'Get notifications?'**
  String get notificationPrefSheetTitle;

  /// No description provided for @notificationPrefSheetBody.
  ///
  /// In en, this message translates to:
  /// **'We’ll remind you about unfinished videos and share what’s new. Choose which ones in Settings.'**
  String get notificationPrefSheetBody;

  /// No description provided for @notificationPrefSheetAllow.
  ///
  /// In en, this message translates to:
  /// **'Allow notifications'**
  String get notificationPrefSheetAllow;

  /// No description provided for @notificationPrefSheetLater.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get notificationPrefSheetLater;

  /// No description provided for @exportQualitySection.
  ///
  /// In en, this message translates to:
  /// **'Export quality'**
  String get exportQualitySection;

  /// No description provided for @exportQualityRecommendedTitle.
  ///
  /// In en, this message translates to:
  /// **'High quality'**
  String get exportQualityRecommendedTitle;

  /// No description provided for @exportQualityRecommendedBody.
  ///
  /// In en, this message translates to:
  /// **'Sharp picture · Moderate file size'**
  String get exportQualityRecommendedBody;

  /// No description provided for @exportQualityRecommendedBadge.
  ///
  /// In en, this message translates to:
  /// **'Recommended'**
  String get exportQualityRecommendedBadge;

  /// No description provided for @exportQualityHighTitle.
  ///
  /// In en, this message translates to:
  /// **'Best quality'**
  String get exportQualityHighTitle;

  /// No description provided for @exportQualityHighBody.
  ///
  /// In en, this message translates to:
  /// **'Smooth motion · Large file'**
  String get exportQualityHighBody;

  /// No description provided for @exportQualitySmallerTitle.
  ///
  /// In en, this message translates to:
  /// **'Standard'**
  String get exportQualitySmallerTitle;

  /// No description provided for @exportQualitySmallerBody.
  ///
  /// In en, this message translates to:
  /// **'Fast export · Small file'**
  String get exportQualitySmallerBody;

  /// No description provided for @addMusic.
  ///
  /// In en, this message translates to:
  /// **'Add music'**
  String get addMusic;

  /// No description provided for @recordVoice.
  ///
  /// In en, this message translates to:
  /// **'Record'**
  String get recordVoice;

  /// No description provided for @startVoiceRecording.
  ///
  /// In en, this message translates to:
  /// **'Start recording'**
  String get startVoiceRecording;

  /// No description provided for @stopVoiceRecording.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get stopVoiceRecording;

  /// No description provided for @voiceRecordingTitle.
  ///
  /// In en, this message translates to:
  /// **'Recording'**
  String get voiceRecordingTitle;

  /// No description provided for @voiceRecordPermissionDenied.
  ///
  /// In en, this message translates to:
  /// **'Microphone permission is required to record.'**
  String get voiceRecordPermissionDenied;

  /// No description provided for @voiceRecordTooShort.
  ///
  /// In en, this message translates to:
  /// **'Recording was too short.'**
  String get voiceRecordTooShort;

  /// No description provided for @voiceRecordFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save the recording.'**
  String get voiceRecordFailed;

  /// No description provided for @importMusicFile.
  ///
  /// In en, this message translates to:
  /// **'Import audio file'**
  String get importMusicFile;

  /// No description provided for @searchMusicHint.
  ///
  /// In en, this message translates to:
  /// **'Search royalty-free music'**
  String get searchMusicHint;

  /// No description provided for @searchSfxHint.
  ///
  /// In en, this message translates to:
  /// **'Search sound effects'**
  String get searchSfxHint;

  /// No description provided for @musicTabMusic.
  ///
  /// In en, this message translates to:
  /// **'Music'**
  String get musicTabMusic;

  /// No description provided for @musicTabSfx.
  ///
  /// In en, this message translates to:
  /// **'Sound effects'**
  String get musicTabSfx;

  /// No description provided for @musicGenreAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get musicGenreAll;

  /// No description provided for @musicGenreTravel.
  ///
  /// In en, this message translates to:
  /// **'Travel'**
  String get musicGenreTravel;

  /// No description provided for @musicGenreBeauty.
  ///
  /// In en, this message translates to:
  /// **'Beauty'**
  String get musicGenreBeauty;

  /// No description provided for @musicGenreFashion.
  ///
  /// In en, this message translates to:
  /// **'Fashion'**
  String get musicGenreFashion;

  /// No description provided for @musicGenreHappy.
  ///
  /// In en, this message translates to:
  /// **'Upbeat'**
  String get musicGenreHappy;

  /// No description provided for @musicGenreEnergetic.
  ///
  /// In en, this message translates to:
  /// **'Energetic'**
  String get musicGenreEnergetic;

  /// No description provided for @musicGenreChill.
  ///
  /// In en, this message translates to:
  /// **'Chill'**
  String get musicGenreChill;

  /// No description provided for @musicGenreCinematic.
  ///
  /// In en, this message translates to:
  /// **'Cinematic'**
  String get musicGenreCinematic;

  /// No description provided for @musicGenreRomantic.
  ///
  /// In en, this message translates to:
  /// **'Romantic'**
  String get musicGenreRomantic;

  /// No description provided for @musicGenreSports.
  ///
  /// In en, this message translates to:
  /// **'Sports'**
  String get musicGenreSports;

  /// No description provided for @musicGenreNature.
  ///
  /// In en, this message translates to:
  /// **'Nature'**
  String get musicGenreNature;

  /// No description provided for @musicGenreCooking.
  ///
  /// In en, this message translates to:
  /// **'Cooking'**
  String get musicGenreCooking;

  /// No description provided for @musicGenreCorporate.
  ///
  /// In en, this message translates to:
  /// **'Corporate'**
  String get musicGenreCorporate;

  /// No description provided for @musicGenreHipHop.
  ///
  /// In en, this message translates to:
  /// **'Hip Hop'**
  String get musicGenreHipHop;

  /// No description provided for @musicGenrePop.
  ///
  /// In en, this message translates to:
  /// **'Pop'**
  String get musicGenrePop;

  /// No description provided for @musicGenreKids.
  ///
  /// In en, this message translates to:
  /// **'Kids'**
  String get musicGenreKids;

  /// No description provided for @sfxGenreWhoosh.
  ///
  /// In en, this message translates to:
  /// **'Whoosh'**
  String get sfxGenreWhoosh;

  /// No description provided for @sfxGenreTransition.
  ///
  /// In en, this message translates to:
  /// **'Transition'**
  String get sfxGenreTransition;

  /// No description provided for @sfxGenreImpact.
  ///
  /// In en, this message translates to:
  /// **'Impact'**
  String get sfxGenreImpact;

  /// No description provided for @sfxGenreGlitch.
  ///
  /// In en, this message translates to:
  /// **'Glitch'**
  String get sfxGenreGlitch;

  /// No description provided for @sfxGenreNotification.
  ///
  /// In en, this message translates to:
  /// **'Notification'**
  String get sfxGenreNotification;

  /// No description provided for @sfxGenreGame.
  ///
  /// In en, this message translates to:
  /// **'Game'**
  String get sfxGenreGame;

  /// No description provided for @sfxGenreTech.
  ///
  /// In en, this message translates to:
  /// **'Tech'**
  String get sfxGenreTech;

  /// No description provided for @sfxGenreUi.
  ///
  /// In en, this message translates to:
  /// **'UI'**
  String get sfxGenreUi;

  /// No description provided for @musicCatalogAttribution.
  ///
  /// In en, this message translates to:
  /// **'Free for commercial use. Attribution not required (Pixabay / Mixkit).'**
  String get musicCatalogAttribution;

  /// No description provided for @musicCatalogUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Could not load the music list. Try again later, or import your own file.'**
  String get musicCatalogUnavailable;

  /// No description provided for @musicLocalOnlyHint.
  ///
  /// In en, this message translates to:
  /// **'Import an MP3, M4A, or WAV file from your device.'**
  String get musicLocalOnlyHint;

  /// No description provided for @musicNoResults.
  ///
  /// In en, this message translates to:
  /// **'No tracks found.'**
  String get musicNoResults;

  /// No description provided for @musicImportFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not add music: {message}'**
  String musicImportFailed(String message);

  /// No description provided for @useMusicTrack.
  ///
  /// In en, this message translates to:
  /// **'Use'**
  String get useMusicTrack;

  /// No description provided for @musicPreviewFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not preview this track.'**
  String get musicPreviewFailed;

  /// No description provided for @removeMusic.
  ///
  /// In en, this message translates to:
  /// **'Remove music'**
  String get removeMusic;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @musicCatalogSection.
  ///
  /// In en, this message translates to:
  /// **'Music catalog'**
  String get musicCatalogSection;

  /// No description provided for @musicCatalogReady.
  ///
  /// In en, this message translates to:
  /// **'Pixabay Music'**
  String get musicCatalogReady;

  /// No description provided for @musicCatalogBody.
  ///
  /// In en, this message translates to:
  /// **'Free for commercial use. Attribution not required (Pixabay / Mixkit).'**
  String get musicCatalogBody;

  /// No description provided for @splitVideo.
  ///
  /// In en, this message translates to:
  /// **'Split clip'**
  String get splitVideo;

  /// No description provided for @transition.
  ///
  /// In en, this message translates to:
  /// **'Transition'**
  String get transition;

  /// No description provided for @transitionSheetTitle.
  ///
  /// In en, this message translates to:
  /// **'Transitions'**
  String get transitionSheetTitle;

  /// No description provided for @transitionSheetSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Applied to the cut nearest the playhead.'**
  String get transitionSheetSubtitle;

  /// No description provided for @transitionNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get transitionNone;

  /// No description provided for @transitionCatalogUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Could not load transitions.'**
  String get transitionCatalogUnavailable;

  /// No description provided for @transitionApplied.
  ///
  /// In en, this message translates to:
  /// **'Transition applied.'**
  String get transitionApplied;

  /// No description provided for @transitionNeedsCuts.
  ///
  /// In en, this message translates to:
  /// **'Split the clip first to add a transition.'**
  String get transitionNeedsCuts;

  /// No description provided for @transitionDuration.
  ///
  /// In en, this message translates to:
  /// **'Duration'**
  String get transitionDuration;

  /// No description provided for @splitOutOfRange.
  ///
  /// In en, this message translates to:
  /// **'Move the playhead inside the clip to split.'**
  String get splitOutOfRange;

  /// No description provided for @splitTooShort.
  ///
  /// In en, this message translates to:
  /// **'Each part must be at least 1 second.'**
  String get splitTooShort;

  /// No description provided for @splitFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not split the clip.'**
  String get splitFailed;

  /// No description provided for @onboardingSkip.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get onboardingSkip;

  /// No description provided for @onboardingNext.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get onboardingNext;

  /// No description provided for @onboardingDone.
  ///
  /// In en, this message translates to:
  /// **'Got it'**
  String get onboardingDone;

  /// No description provided for @onboardingSplitTitle.
  ///
  /// In en, this message translates to:
  /// **'Split at the playhead'**
  String get onboardingSplitTitle;

  /// No description provided for @onboardingSplitBody.
  ///
  /// In en, this message translates to:
  /// **'Scrub to the moment you want, then tap Split to divide the clip.'**
  String get onboardingSplitBody;

  /// No description provided for @onboardingTransitionTitle.
  ///
  /// In en, this message translates to:
  /// **'Transitions live between clips'**
  String get onboardingTransitionTitle;

  /// No description provided for @onboardingTransitionBody.
  ///
  /// In en, this message translates to:
  /// **'After a split, tap the marker between clips on the timeline to add a transition.'**
  String get onboardingTransitionBody;

  /// No description provided for @onboardingTextTitle.
  ///
  /// In en, this message translates to:
  /// **'Move text on the video'**
  String get onboardingTextTitle;

  /// No description provided for @onboardingTextBody.
  ///
  /// In en, this message translates to:
  /// **'Add text, then drag it on the preview. Pinch to resize — timing is edited on the timeline strip.'**
  String get onboardingTextBody;

  /// No description provided for @onboardingDockTitle.
  ///
  /// In en, this message translates to:
  /// **'Pull the handle for a bigger preview'**
  String get onboardingDockTitle;

  /// No description provided for @onboardingDockBody.
  ///
  /// In en, this message translates to:
  /// **'Drag the bar between the video and timeline up or down to hide tools or make the preview full-screen.'**
  String get onboardingDockBody;

  /// No description provided for @onboardingReorderTitle.
  ///
  /// In en, this message translates to:
  /// **'Long-press to rearrange'**
  String get onboardingReorderTitle;

  /// No description provided for @onboardingReorderBody.
  ///
  /// In en, this message translates to:
  /// **'Hold a cut clip on the timeline, then drag to change its order in the video.'**
  String get onboardingReorderBody;

  /// No description provided for @onboardingCutTransitionTitle.
  ///
  /// In en, this message translates to:
  /// **'Try a transition'**
  String get onboardingCutTransitionTitle;

  /// No description provided for @onboardingCutTransitionBody.
  ///
  /// In en, this message translates to:
  /// **'Tap the transition button on the timeline to add an effect between your clips.'**
  String get onboardingCutTransitionBody;

  /// No description provided for @onboardingTextDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get onboardingTextDeleteTitle;

  /// No description provided for @onboardingTextDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'The red ✕ removes this text from the video.'**
  String get onboardingTextDeleteBody;

  /// No description provided for @onboardingTextEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit style'**
  String get onboardingTextEditTitle;

  /// No description provided for @onboardingTextEditBody.
  ///
  /// In en, this message translates to:
  /// **'The pencil opens templates, colors, and effects for this text.'**
  String get onboardingTextEditBody;

  /// No description provided for @onboardingTextDuplicateTitle.
  ///
  /// In en, this message translates to:
  /// **'Duplicate'**
  String get onboardingTextDuplicateTitle;

  /// No description provided for @onboardingTextDuplicateBody.
  ///
  /// In en, this message translates to:
  /// **'Copies this text so you can place another one quickly.'**
  String get onboardingTextDuplicateBody;

  /// No description provided for @onboardingTextResizeTitle.
  ///
  /// In en, this message translates to:
  /// **'Resize & rotate'**
  String get onboardingTextResizeTitle;

  /// No description provided for @onboardingTextResizeBody.
  ///
  /// In en, this message translates to:
  /// **'Drag the corner handle to scale and rotate the text.'**
  String get onboardingTextResizeBody;

  /// No description provided for @onboardingTextStudioTextTitle.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get onboardingTextStudioTextTitle;

  /// No description provided for @onboardingTextStudioTextBody.
  ///
  /// In en, this message translates to:
  /// **'Choose a plain look or a styled effect for your text.'**
  String get onboardingTextStudioTextBody;

  /// No description provided for @onboardingTextStudioTemplatesTitle.
  ///
  /// In en, this message translates to:
  /// **'Text templates'**
  String get onboardingTextStudioTemplatesTitle;

  /// No description provided for @onboardingTextStudioTemplatesBody.
  ///
  /// In en, this message translates to:
  /// **'Apply a ready-made layout with design and animation in one tap.'**
  String get onboardingTextStudioTemplatesBody;

  /// No description provided for @splitSuccess.
  ///
  /// In en, this message translates to:
  /// **'Split at {time}'**
  String splitSuccess(String time);

  /// No description provided for @cannotDeleteLastSegment.
  ///
  /// In en, this message translates to:
  /// **'At least one clip segment must remain.'**
  String get cannotDeleteLastSegment;

  /// No description provided for @undo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get undo;

  /// No description provided for @redo.
  ///
  /// In en, this message translates to:
  /// **'Redo'**
  String get redo;

  /// No description provided for @uploadVisibility.
  ///
  /// In en, this message translates to:
  /// **'Visibility'**
  String get uploadVisibility;

  /// No description provided for @uploadThumbnail.
  ///
  /// In en, this message translates to:
  /// **'Thumbnail'**
  String get uploadThumbnail;

  /// No description provided for @uploadThumbnailSelect.
  ///
  /// In en, this message translates to:
  /// **'Select thumbnail'**
  String get uploadThumbnailSelect;

  /// No description provided for @uploadThumbnailEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit thumbnail'**
  String get uploadThumbnailEdit;

  /// No description provided for @uploadThumbnailAuto.
  ///
  /// In en, this message translates to:
  /// **'Automatic'**
  String get uploadThumbnailAuto;

  /// No description provided for @uploadThumbnailFromPhoto.
  ///
  /// In en, this message translates to:
  /// **'Choose photo'**
  String get uploadThumbnailFromPhoto;

  /// No description provided for @thumbnailText.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get thumbnailText;

  /// No description provided for @thumbnailLayout.
  ///
  /// In en, this message translates to:
  /// **'Layout'**
  String get thumbnailLayout;

  /// No description provided for @thumbnailFilter.
  ///
  /// In en, this message translates to:
  /// **'Filter'**
  String get thumbnailFilter;

  /// No description provided for @thumbnailMyPhoto.
  ///
  /// In en, this message translates to:
  /// **'Photo'**
  String get thumbnailMyPhoto;

  /// No description provided for @thumbnailPhotoFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t open the photo.'**
  String get thumbnailPhotoFailed;

  /// No description provided for @thumbnailTextTitle.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get thumbnailTextTitle;

  /// No description provided for @thumbnailTextAccent.
  ///
  /// In en, this message translates to:
  /// **'Accent'**
  String get thumbnailTextAccent;

  /// No description provided for @thumbnailTextCaption.
  ///
  /// In en, this message translates to:
  /// **'Caption'**
  String get thumbnailTextCaption;

  /// No description provided for @thumbnailTextBox.
  ///
  /// In en, this message translates to:
  /// **'Box'**
  String get thumbnailTextBox;

  /// No description provided for @thumbnailLayoutFill.
  ///
  /// In en, this message translates to:
  /// **'Fill'**
  String get thumbnailLayoutFill;

  /// No description provided for @thumbnailLayoutWhole.
  ///
  /// In en, this message translates to:
  /// **'Whole picture'**
  String get thumbnailLayoutWhole;

  /// No description provided for @thumbnailLayoutTitleBand.
  ///
  /// In en, this message translates to:
  /// **'Title on top'**
  String get thumbnailLayoutTitleBand;

  /// No description provided for @uploadPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Playlist'**
  String get uploadPlaylist;

  /// No description provided for @uploadPlaylistNone.
  ///
  /// In en, this message translates to:
  /// **'Don\'t add to a playlist'**
  String get uploadPlaylistNone;

  /// No description provided for @uploadPlaylistLoad.
  ///
  /// In en, this message translates to:
  /// **'Load playlists'**
  String get uploadPlaylistLoad;

  /// No description provided for @uploadPlaylistEmpty.
  ///
  /// In en, this message translates to:
  /// **'This channel has no playlists.'**
  String get uploadPlaylistEmpty;

  /// No description provided for @uploadPlaylistFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load playlists.'**
  String get uploadPlaylistFailed;

  /// No description provided for @uploadAudience.
  ///
  /// In en, this message translates to:
  /// **'Audience'**
  String get uploadAudience;

  /// No description provided for @uploadAudienceNotForKids.
  ///
  /// In en, this message translates to:
  /// **'Not made for kids'**
  String get uploadAudienceNotForKids;

  /// No description provided for @uploadAudienceForKids.
  ///
  /// In en, this message translates to:
  /// **'Made for kids'**
  String get uploadAudienceForKids;

  /// No description provided for @uploadAudienceHelp.
  ///
  /// In en, this message translates to:
  /// **'YouTube requires this. Made-for-kids videos have limited features.'**
  String get uploadAudienceHelp;

  /// No description provided for @uploadAgeRestriction.
  ///
  /// In en, this message translates to:
  /// **'Age restriction'**
  String get uploadAgeRestriction;

  /// No description provided for @uploadAgeRestrictionHelp.
  ///
  /// In en, this message translates to:
  /// **'Only viewers 18 and older can watch. Unavailable for kids content.'**
  String get uploadAgeRestrictionHelp;

  /// No description provided for @uploadMoreDetails.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get uploadMoreDetails;

  /// No description provided for @uploadFewerDetails.
  ///
  /// In en, this message translates to:
  /// **'See less'**
  String get uploadFewerDetails;

  /// No description provided for @uploadShortsCaption.
  ///
  /// In en, this message translates to:
  /// **'Add a video description'**
  String get uploadShortsCaption;

  /// No description provided for @uploadLocation.
  ///
  /// In en, this message translates to:
  /// **'Location'**
  String get uploadLocation;

  /// No description provided for @uploadLocationHint.
  ///
  /// In en, this message translates to:
  /// **'Place name'**
  String get uploadLocationHint;

  /// No description provided for @uploadLocationNotFound.
  ///
  /// In en, this message translates to:
  /// **'That place could not be found.'**
  String get uploadLocationNotFound;

  /// No description provided for @uploadRelatedVideo.
  ///
  /// In en, this message translates to:
  /// **'Related video'**
  String get uploadRelatedVideo;

  /// No description provided for @uploadRelatedVideoHint.
  ///
  /// In en, this message translates to:
  /// **'YouTube link or video ID'**
  String get uploadRelatedVideoHint;

  /// No description provided for @uploadRelatedVideoInvalid.
  ///
  /// In en, this message translates to:
  /// **'Check the related video link.'**
  String get uploadRelatedVideoInvalid;

  /// No description provided for @uploadPaidPromotion.
  ///
  /// In en, this message translates to:
  /// **'Paid promotion and brand'**
  String get uploadPaidPromotion;

  /// No description provided for @uploadPaidPromotionHelp.
  ///
  /// In en, this message translates to:
  /// **'Turn on when the video includes paid product placement. This is sent to YouTube.'**
  String get uploadPaidPromotionHelp;

  /// No description provided for @uploadAlteredContent.
  ///
  /// In en, this message translates to:
  /// **'Altered or synthetic content'**
  String get uploadAlteredContent;

  /// No description provided for @uploadAlteredContentHelp.
  ///
  /// In en, this message translates to:
  /// **'Turn on when the video shows realistic AI or altered footage.'**
  String get uploadAlteredContentHelp;

  /// No description provided for @uploadTags.
  ///
  /// In en, this message translates to:
  /// **'Tags'**
  String get uploadTags;

  /// No description provided for @uploadTagsHint.
  ///
  /// In en, this message translates to:
  /// **'Separate with commas'**
  String get uploadTagsHint;

  /// No description provided for @exportComplete.
  ///
  /// In en, this message translates to:
  /// **'Export complete'**
  String get exportComplete;

  /// No description provided for @savedToDevice.
  ///
  /// In en, this message translates to:
  /// **'Saved to device'**
  String get savedToDevice;

  /// No description provided for @shareContentTitle.
  ///
  /// In en, this message translates to:
  /// **'Share content'**
  String get shareContentTitle;

  /// No description provided for @shareMyContent.
  ///
  /// In en, this message translates to:
  /// **'Share my content'**
  String get shareMyContent;

  /// No description provided for @sharePickFromAlbumHint.
  ///
  /// In en, this message translates to:
  /// **'Choose a video from your album to share.'**
  String get sharePickFromAlbumHint;

  /// No description provided for @share.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get share;

  /// No description provided for @shareAppMessage.
  ///
  /// In en, this message translates to:
  /// **'Edit short videos fast with EasyCut.\n{url}'**
  String shareAppMessage(String url);

  /// No description provided for @exportDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get exportDone;

  /// No description provided for @shareToYouTube.
  ///
  /// In en, this message translates to:
  /// **'YouTube'**
  String get shareToYouTube;

  /// No description provided for @shareMore.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get shareMore;

  /// No description provided for @shareAppMissing.
  ///
  /// In en, this message translates to:
  /// **'That app is not installed.'**
  String get shareAppMissing;

  /// Mac share page button (replaces Instagram/Facebook): save a copy of the video or photos via the Finder save panel.
  ///
  /// In en, this message translates to:
  /// **'Save to file'**
  String get saveToFile;

  /// No description provided for @savedToFile.
  ///
  /// In en, this message translates to:
  /// **'Saved to file.'**
  String get savedToFile;

  /// No description provided for @saveToFileFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the file.'**
  String get saveToFileFailed;

  /// Mac share page: the video was saved under this file name.
  ///
  /// In en, this message translates to:
  /// **'Saved as {name}'**
  String savedAsFile(String name);

  /// No description provided for @showInFinder.
  ///
  /// In en, this message translates to:
  /// **'Show in Finder'**
  String get showInFinder;

  /// No description provided for @exportFileSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the video to that folder. Tap Save to file to try again.'**
  String get exportFileSaveFailed;

  /// Mac: after an SNS button reveals the exported file in Finder and opens the site in the browser.
  ///
  /// In en, this message translates to:
  /// **'The file is selected in Finder. Drag it onto the web page that just opened to upload.'**
  String get shareWebDragHint;

  /// No description provided for @shareFacebookOpened.
  ///
  /// In en, this message translates to:
  /// **'Choose Facebook in the list to finish posting.'**
  String get shareFacebookOpened;

  /// No description provided for @shareFacebookPosted.
  ///
  /// In en, this message translates to:
  /// **'Posted to Facebook'**
  String get shareFacebookPosted;

  /// No description provided for @shareFacebookCancelled.
  ///
  /// In en, this message translates to:
  /// **'Facebook post cancelled.'**
  String get shareFacebookCancelled;

  /// No description provided for @shareFacebookFailed.
  ///
  /// In en, this message translates to:
  /// **'Facebook couldn\'t post the video. {message}'**
  String shareFacebookFailed(String message);

  /// No description provided for @uploadPartialFailure.
  ///
  /// In en, this message translates to:
  /// **'The video was uploaded ({videoId}). A later step failed: {message}'**
  String uploadPartialFailure(String videoId, String message);

  /// No description provided for @canvasRatio.
  ///
  /// In en, this message translates to:
  /// **'Ratio'**
  String get canvasRatio;

  /// No description provided for @canvasRatioOriginal.
  ///
  /// In en, this message translates to:
  /// **'Original'**
  String get canvasRatioOriginal;

  /// No description provided for @textColorCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom color'**
  String get textColorCustom;

  /// No description provided for @textColorDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get textColorDone;

  /// No description provided for @overlayFontBasic.
  ///
  /// In en, this message translates to:
  /// **'Basic'**
  String get overlayFontBasic;

  /// No description provided for @overlayFontNotoSans.
  ///
  /// In en, this message translates to:
  /// **'Noto Sans'**
  String get overlayFontNotoSans;

  /// No description provided for @overlayFontGaegu.
  ///
  /// In en, this message translates to:
  /// **'Gaegu'**
  String get overlayFontGaegu;

  /// No description provided for @overlayFontBlackHan.
  ///
  /// In en, this message translates to:
  /// **'Black Han'**
  String get overlayFontBlackHan;

  /// No description provided for @overlayFontDoHyeon.
  ///
  /// In en, this message translates to:
  /// **'Do Hyeon'**
  String get overlayFontDoHyeon;

  /// No description provided for @overlayFontGothicA1.
  ///
  /// In en, this message translates to:
  /// **'Gothic A1'**
  String get overlayFontGothicA1;

  /// No description provided for @overlayFontRoboto.
  ///
  /// In en, this message translates to:
  /// **'Roboto'**
  String get overlayFontRoboto;

  /// No description provided for @overlayFontJua.
  ///
  /// In en, this message translates to:
  /// **'Jua'**
  String get overlayFontJua;

  /// No description provided for @overlayFontBagelFat.
  ///
  /// In en, this message translates to:
  /// **'Bagel Fat'**
  String get overlayFontBagelFat;

  /// No description provided for @overlayFontSongMyung.
  ///
  /// In en, this message translates to:
  /// **'Song Myung'**
  String get overlayFontSongMyung;

  /// No description provided for @overlayFontHiMelody.
  ///
  /// In en, this message translates to:
  /// **'Hi Melody'**
  String get overlayFontHiMelody;

  /// No description provided for @overlayFontStylish.
  ///
  /// In en, this message translates to:
  /// **'Stylish'**
  String get overlayFontStylish;

  /// No description provided for @overlayFontNanumPen.
  ///
  /// In en, this message translates to:
  /// **'Nanum Pen'**
  String get overlayFontNanumPen;

  /// No description provided for @overlayFontGasoek.
  ///
  /// In en, this message translates to:
  /// **'Gasoek'**
  String get overlayFontGasoek;

  /// No description provided for @overlayFontCycleHint.
  ///
  /// In en, this message translates to:
  /// **'Change font'**
  String get overlayFontCycleHint;

  /// No description provided for @textFont.
  ///
  /// In en, this message translates to:
  /// **'Font'**
  String get textFont;

  /// No description provided for @projectDefaultName.
  ///
  /// In en, this message translates to:
  /// **'Project {n}'**
  String projectDefaultName(int n);

  /// No description provided for @projectNameTitle.
  ///
  /// In en, this message translates to:
  /// **'Project name'**
  String get projectNameTitle;

  /// No description provided for @projectNameHint.
  ///
  /// In en, this message translates to:
  /// **'Enter a project name'**
  String get projectNameHint;

  /// No description provided for @proTitle.
  ///
  /// In en, this message translates to:
  /// **'{appName} Pro'**
  String proTitle(String appName);

  /// No description provided for @proSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Unlock every effect and make your clips stand out.'**
  String get proSubtitle;

  /// No description provided for @proBenefitEffects.
  ///
  /// In en, this message translates to:
  /// **'All Pro transitions and text effects'**
  String get proBenefitEffects;

  /// No description provided for @proBenefitNoAds.
  ///
  /// In en, this message translates to:
  /// **'Export without ads'**
  String get proBenefitNoAds;

  /// No description provided for @proBenefitFuture.
  ///
  /// In en, this message translates to:
  /// **'New Pro features as they arrive'**
  String get proBenefitFuture;

  /// No description provided for @proSubscribe.
  ///
  /// In en, this message translates to:
  /// **'Start Pro'**
  String get proSubscribe;

  /// No description provided for @proRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore purchases'**
  String get proRestore;

  /// No description provided for @proAnnualBadge.
  ///
  /// In en, this message translates to:
  /// **'Best value'**
  String get proAnnualBadge;

  /// No description provided for @proLegal.
  ///
  /// In en, this message translates to:
  /// **'Subscriptions renew automatically. Cancel anytime in your store account settings.'**
  String get proLegal;

  /// No description provided for @proStoreUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The store isn\'t connected yet.'**
  String get proStoreUnavailable;

  /// No description provided for @proDebugToggle.
  ///
  /// In en, this message translates to:
  /// **'Test Pro (debug only)'**
  String get proDebugToggle;

  /// No description provided for @proActive.
  ///
  /// In en, this message translates to:
  /// **'Pro is active'**
  String get proActive;

  /// No description provided for @planActive.
  ///
  /// In en, this message translates to:
  /// **'{plan} is active'**
  String planActive(String plan);

  /// No description provided for @planActiveWithPeriod.
  ///
  /// In en, this message translates to:
  /// **'{plan} · {period} active'**
  String planActiveWithPeriod(String plan, String period);

  /// No description provided for @planCurrentSubscription.
  ///
  /// In en, this message translates to:
  /// **'Current plan'**
  String get planCurrentSubscription;

  /// No description provided for @planSwitchToAnnual.
  ///
  /// In en, this message translates to:
  /// **'Switch to yearly'**
  String get planSwitchToAnnual;

  /// No description provided for @planSwitchToMonthly.
  ///
  /// In en, this message translates to:
  /// **'Switch to monthly'**
  String get planSwitchToMonthly;

  /// No description provided for @planUpgradeCta.
  ///
  /// In en, this message translates to:
  /// **'Upgrade to {plan}'**
  String planUpgradeCta(String plan);

  /// No description provided for @planDowngradeCta.
  ///
  /// In en, this message translates to:
  /// **'Switch to {plan}'**
  String planDowngradeCta(String plan);

  /// No description provided for @planDowngradeHint.
  ///
  /// In en, this message translates to:
  /// **'Takes effect when your current period ends. You\'ll keep {current} until then.'**
  String planDowngradeHint(String current);

  /// No description provided for @planPeriodDowngradeBlocked.
  ///
  /// In en, this message translates to:
  /// **'To switch from yearly to monthly, manage your subscription in the store.'**
  String get planPeriodDowngradeBlocked;

  /// No description provided for @planManageSubscription.
  ///
  /// In en, this message translates to:
  /// **'Manage subscription'**
  String get planManageSubscription;

  /// No description provided for @planUpgradeBadge.
  ///
  /// In en, this message translates to:
  /// **'Upgrade'**
  String get planUpgradeBadge;

  /// No description provided for @planDowngradeBadge.
  ///
  /// In en, this message translates to:
  /// **'At renewal'**
  String get planDowngradeBadge;

  /// No description provided for @planUpgradeSheetTitle.
  ///
  /// In en, this message translates to:
  /// **'Upgrade to {plan}'**
  String planUpgradeSheetTitle(String plan);

  /// No description provided for @planUpgradeToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get planUpgradeToday;

  /// No description provided for @planUpgradeAfter.
  ///
  /// In en, this message translates to:
  /// **'After upgrade'**
  String get planUpgradeAfter;

  /// No description provided for @planUpgradeContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get planUpgradeContinue;

  /// No description provided for @planUpgradeLegal.
  ///
  /// In en, this message translates to:
  /// **'Continuing upgrades your plan and charges your payment method today. Any unused time on your current plan is credited by the store. Your next renewal reflects the new plan price.'**
  String get planUpgradeLegal;

  /// No description provided for @planUpgradePriceDetail.
  ///
  /// In en, this message translates to:
  /// **'{plan}, {price} · {period}'**
  String planUpgradePriceDetail(String plan, String price, String period);

  /// No description provided for @proInactive.
  ///
  /// In en, this message translates to:
  /// **'Free plan'**
  String get proInactive;

  /// No description provided for @proPurchaseFailed.
  ///
  /// In en, this message translates to:
  /// **'The purchase didn\'t go through. Please try again.'**
  String get proPurchaseFailed;

  /// No description provided for @proRestoreNone.
  ///
  /// In en, this message translates to:
  /// **'No purchases to restore.'**
  String get proRestoreNone;

  /// No description provided for @proRestoreDone.
  ///
  /// In en, this message translates to:
  /// **'Subscription restored. You\'re on {plan}.'**
  String proRestoreDone(String plan);

  /// No description provided for @proSection.
  ///
  /// In en, this message translates to:
  /// **'Subscription'**
  String get proSection;

  /// No description provided for @premiumExportTitle.
  ///
  /// In en, this message translates to:
  /// **'Paid effects are in this video'**
  String get premiumExportTitle;

  /// Mac (no ads): paid-effects export sheet body.
  ///
  /// In en, this message translates to:
  /// **'Subscribe to save with these effects.'**
  String get premiumExportBodySubscription;

  /// Mac (no ads): main button on the paid-effects export sheet and the photo save sheet.
  ///
  /// In en, this message translates to:
  /// **'Subscribe and save'**
  String get subscribeAndSave;

  /// Mac (no ads): save after removing paid effects.
  ///
  /// In en, this message translates to:
  /// **'Save without paid effects'**
  String get premiumExportStripPaid;

  /// Mac (no ads): button on the paid-effects sheet to save once today for free.
  ///
  /// In en, this message translates to:
  /// **'Save free today (once a day)'**
  String get premiumExportFreeToday;

  /// Mac (no ads): paid-effects sheet text while today's free save is unused.
  ///
  /// In en, this message translates to:
  /// **'Once a day you can save with these effects for free. Subscribe to save anytime.'**
  String get premiumExportBodyFreeToday;

  /// Mac (no ads): appended to the sheet text after today's free save was used.
  ///
  /// In en, this message translates to:
  /// **'You\'ve used today\'s free save. You get another one tomorrow.'**
  String get premiumExportFreeTodayUsed;

  /// No description provided for @premiumExportBody.
  ///
  /// In en, this message translates to:
  /// **'Watch an ad for each effect to save. You\'ll never need more than {max, plural, =1{1 ad} other{{max} ads}}.'**
  String premiumExportBody(int max);

  /// No description provided for @premiumExportWithPro.
  ///
  /// In en, this message translates to:
  /// **'Subscribe and save without ads'**
  String get premiumExportWithPro;

  /// No description provided for @premiumExportWatchAd.
  ///
  /// In en, this message translates to:
  /// **'Watch ad to use'**
  String get premiumExportWatchAd;

  /// No description provided for @premiumExportWatchAdsCount.
  ///
  /// In en, this message translates to:
  /// **'Watch {count} ads ({credits} credits)'**
  String premiumExportWatchAdsCount(int count, int credits);

  /// No description provided for @premiumExportSpendCredits.
  ///
  /// In en, this message translates to:
  /// **'Use {credits} credits (balance {balance})'**
  String premiumExportSpendCredits(int credits, int balance);

  /// No description provided for @premiumExportCreditCost.
  ///
  /// In en, this message translates to:
  /// **'This export costs {credits} credits. Balance: {balance}.'**
  String premiumExportCreditCost(int credits, int balance);

  /// No description provided for @premiumExportStrip.
  ///
  /// In en, this message translates to:
  /// **'Save without effects you haven\'t unlocked with an ad'**
  String get premiumExportStrip;

  /// No description provided for @premiumExportEffectUnlocked.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get premiumExportEffectUnlocked;

  /// No description provided for @premiumExportContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get premiumExportContinue;

  /// No description provided for @premiumAdNotFinished.
  ///
  /// In en, this message translates to:
  /// **'Watch the whole ad to unlock this effect.'**
  String get premiumAdNotFinished;

  /// No description provided for @premiumAdUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The ad didn\'t load. Please tap again.'**
  String get premiumAdUnavailable;

  /// No description provided for @premiumCreditsSpendFailed.
  ///
  /// In en, this message translates to:
  /// **'Not enough credits yet. Watch more ads or subscribe.'**
  String get premiumCreditsSpendFailed;

  /// No description provided for @loginRequiredForSubscribe.
  ///
  /// In en, this message translates to:
  /// **'Sign in to subscribe.'**
  String get loginRequiredForSubscribe;

  /// No description provided for @accountSection.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get accountSection;

  /// No description provided for @accountSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get accountSignIn;

  /// No description provided for @accountSignOut.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get accountSignOut;

  /// No description provided for @accountSignedInAs.
  ///
  /// In en, this message translates to:
  /// **'Signed in as {name}'**
  String accountSignedInAs(String name);

  /// No description provided for @accountDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete account'**
  String get accountDelete;

  /// No description provided for @accountDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete your account?'**
  String get accountDeleteTitle;

  /// No description provided for @accountDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'This permanently deletes your EasyCut account data on our servers (profile, credits link, and push registration). Subscriptions are managed in your App Store or Google Play account and are not canceled automatically. This cannot be undone.'**
  String get accountDeleteBody;

  /// No description provided for @accountDeleteConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete account'**
  String get accountDeleteConfirm;

  /// No description provided for @accountDeleteFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t delete the account. Sign in again and retry.'**
  String get accountDeleteFailed;

  /// No description provided for @accountDeleteNeedsRelogin.
  ///
  /// In en, this message translates to:
  /// **'For security, sign in again to delete your account.'**
  String get accountDeleteNeedsRelogin;

  /// No description provided for @proCreditsGranted.
  ///
  /// In en, this message translates to:
  /// **'{count} credits added. Use them for AI features like AI captions.'**
  String proCreditsGranted(int count);

  /// No description provided for @creditsBalanceLabel.
  ///
  /// In en, this message translates to:
  /// **'{balance} credits'**
  String creditsBalanceLabel(int balance);

  /// No description provided for @planPlusLabel.
  ///
  /// In en, this message translates to:
  /// **'Plus'**
  String get planPlusLabel;

  /// No description provided for @planProLabel.
  ///
  /// In en, this message translates to:
  /// **'Pro'**
  String get planProLabel;

  /// No description provided for @planStudioLabel.
  ///
  /// In en, this message translates to:
  /// **'Studio'**
  String get planStudioLabel;

  /// No description provided for @planBillingMonthly.
  ///
  /// In en, this message translates to:
  /// **'Monthly'**
  String get planBillingMonthly;

  /// No description provided for @planBillingAnnual.
  ///
  /// In en, this message translates to:
  /// **'Yearly'**
  String get planBillingAnnual;

  /// No description provided for @planAnnualSaveBadge.
  ///
  /// In en, this message translates to:
  /// **'Go yearly — get 2 months free'**
  String get planAnnualSaveBadge;

  /// No description provided for @planPlusTitle.
  ///
  /// In en, this message translates to:
  /// **'{appName} Plus'**
  String planPlusTitle(String appName);

  /// No description provided for @planProTitle.
  ///
  /// In en, this message translates to:
  /// **'{appName} Pro'**
  String planProTitle(String appName);

  /// No description provided for @planStudioTitle.
  ///
  /// In en, this message translates to:
  /// **'{appName} Studio'**
  String planStudioTitle(String appName);

  /// No description provided for @planPlusSubtitle.
  ///
  /// In en, this message translates to:
  /// **'{credits} credits each month for premium effects.'**
  String planPlusSubtitle(int credits);

  /// No description provided for @planProSubtitle.
  ///
  /// In en, this message translates to:
  /// **'{credits} credits each month for Pro effects.'**
  String planProSubtitle(int credits);

  /// No description provided for @planStudioSubtitle.
  ///
  /// In en, this message translates to:
  /// **'{credits} credits each month for heavy creators.'**
  String planStudioSubtitle(int credits);

  /// No description provided for @planPlusBenefit1.
  ///
  /// In en, this message translates to:
  /// **'{credits} credits every month'**
  String planPlusBenefit1(int credits);

  /// No description provided for @planPlusBenefit2.
  ///
  /// In en, this message translates to:
  /// **'All premium transitions and text effects'**
  String get planPlusBenefit2;

  /// No description provided for @planPlusBenefit3.
  ///
  /// In en, this message translates to:
  /// **'Spend credits to export — top up with ads anytime'**
  String get planPlusBenefit3;

  /// No description provided for @planProBenefit1.
  ///
  /// In en, this message translates to:
  /// **'{credits} credits every month'**
  String planProBenefit1(int credits);

  /// No description provided for @planProBenefit2.
  ///
  /// In en, this message translates to:
  /// **'All premium transitions and text effects'**
  String get planProBenefit2;

  /// No description provided for @planProBenefit3.
  ///
  /// In en, this message translates to:
  /// **'More monthly credits than Plus'**
  String get planProBenefit3;

  /// No description provided for @planProBenefit4.
  ///
  /// In en, this message translates to:
  /// **'Spend credits to export — top up with ads anytime'**
  String get planProBenefit4;

  /// No description provided for @planStudioBenefit1.
  ///
  /// In en, this message translates to:
  /// **'{credits} credits every month'**
  String planStudioBenefit1(int credits);

  /// No description provided for @planStudioBenefit2.
  ///
  /// In en, this message translates to:
  /// **'All premium transitions and text effects'**
  String get planStudioBenefit2;

  /// No description provided for @planStudioBenefit3.
  ///
  /// In en, this message translates to:
  /// **'More monthly credits than Plus'**
  String get planStudioBenefit3;

  /// No description provided for @planStudioBenefit4.
  ///
  /// In en, this message translates to:
  /// **'Studio creative extras and priority access to new tools'**
  String get planStudioBenefit4;

  /// No description provided for @planStudioBenefit5.
  ///
  /// In en, this message translates to:
  /// **'Spend credits to export — top up with ads anytime'**
  String get planStudioBenefit5;

  /// No description provided for @planSubscribeCta.
  ///
  /// In en, this message translates to:
  /// **'Subscribe to {plan}'**
  String planSubscribeCta(String plan);

  /// No description provided for @planChooseTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose your plan'**
  String get planChooseTitle;

  /// No description provided for @planCompareTitle.
  ///
  /// In en, this message translates to:
  /// **'Compare plans'**
  String get planCompareTitle;

  /// No description provided for @planComparePlusEffects.
  ///
  /// In en, this message translates to:
  /// **'Plus effects'**
  String get planComparePlusEffects;

  /// No description provided for @planCompareProEffects.
  ///
  /// In en, this message translates to:
  /// **'Pro effects'**
  String get planCompareProEffects;

  /// No description provided for @planCompareAi.
  ///
  /// In en, this message translates to:
  /// **'Higher credit tier'**
  String get planCompareAi;

  /// No description provided for @planCompareCredits.
  ///
  /// In en, this message translates to:
  /// **'Credits / month'**
  String get planCompareCredits;

  /// No description provided for @planCompareStudioExtras.
  ///
  /// In en, this message translates to:
  /// **'Studio extras'**
  String get planCompareStudioExtras;

  /// No description provided for @proBenefitAi.
  ///
  /// In en, this message translates to:
  /// **'Pro & Studio include higher monthly credits'**
  String get proBenefitAi;

  /// No description provided for @uploadAccountTitle.
  ///
  /// In en, this message translates to:
  /// **'YouTube account'**
  String get uploadAccountTitle;

  /// No description provided for @uploadAccountNone.
  ///
  /// In en, this message translates to:
  /// **'No account connected yet'**
  String get uploadAccountNone;

  /// No description provided for @uploadAccountConnect.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get uploadAccountConnect;

  /// No description provided for @uploadAccountSwitch.
  ///
  /// In en, this message translates to:
  /// **'Switch'**
  String get uploadAccountSwitch;

  /// No description provided for @uploadErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t upload'**
  String get uploadErrorTitle;

  /// No description provided for @connectErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t connect your account'**
  String get connectErrorTitle;

  /// No description provided for @uploadErrSuspended.
  ///
  /// In en, this message translates to:
  /// **'The YouTube channel on this Google account is suspended, so videos can\'t be uploaded. Please sign in with another account.'**
  String get uploadErrSuspended;

  /// No description provided for @uploadErrNoChannel.
  ///
  /// In en, this message translates to:
  /// **'This Google account doesn\'t have a YouTube channel yet. Create one in the YouTube app and try again, or sign in with another account.'**
  String get uploadErrNoChannel;

  /// No description provided for @uploadErrUploadLimit.
  ///
  /// In en, this message translates to:
  /// **'This channel has reached today\'s upload limit. Please try again in 24 hours.'**
  String get uploadErrUploadLimit;

  /// No description provided for @uploadErrQuota.
  ///
  /// In en, this message translates to:
  /// **'YouTube is busy right now and couldn\'t take the upload. Please try again in a little while.'**
  String get uploadErrQuota;

  /// No description provided for @uploadErrAuth.
  ///
  /// In en, this message translates to:
  /// **'Your sign-in has expired. Please sign in again.'**
  String get uploadErrAuth;

  /// No description provided for @uploadErrPermission.
  ///
  /// In en, this message translates to:
  /// **'Allow the YouTube upload permission to upload your video.'**
  String get uploadErrPermission;

  /// No description provided for @uploadErrNetwork.
  ///
  /// In en, this message translates to:
  /// **'The connection is unstable. Check your internet connection and try again.'**
  String get uploadErrNetwork;

  /// No description provided for @uploadErrUnknown.
  ///
  /// In en, this message translates to:
  /// **'Please try again in a moment. If it keeps happening, let us know the code below.'**
  String get uploadErrUnknown;

  /// No description provided for @uploadErrCode.
  ///
  /// In en, this message translates to:
  /// **'Error code: {code}'**
  String uploadErrCode(String code);

  /// No description provided for @uploadSwitchAccountAction.
  ///
  /// In en, this message translates to:
  /// **'Use another account'**
  String get uploadSwitchAccountAction;

  /// No description provided for @uploadPartialDone.
  ///
  /// In en, this message translates to:
  /// **'Your video was uploaded, but these settings couldn\'t be applied: {steps}. You can change them in YouTube Studio.'**
  String uploadPartialDone(String steps);

  /// No description provided for @uploadStepThumbnail.
  ///
  /// In en, this message translates to:
  /// **'thumbnail'**
  String get uploadStepThumbnail;

  /// No description provided for @uploadStepPlaylist.
  ///
  /// In en, this message translates to:
  /// **'playlist'**
  String get uploadStepPlaylist;

  /// No description provided for @uploadStepAgeRestriction.
  ///
  /// In en, this message translates to:
  /// **'age restriction'**
  String get uploadStepAgeRestriction;

  /// No description provided for @uploadStepLocation.
  ///
  /// In en, this message translates to:
  /// **'location'**
  String get uploadStepLocation;

  /// No description provided for @uploadOk.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get uploadOk;

  /// No description provided for @uploadDoneTitle.
  ///
  /// In en, this message translates to:
  /// **'Uploaded to YouTube'**
  String get uploadDoneTitle;

  /// No description provided for @uploadDoneProcessing.
  ///
  /// In en, this message translates to:
  /// **'YouTube may take a few minutes to process it, so it might not play right away.'**
  String get uploadDoneProcessing;

  /// No description provided for @uploadDoneShortsThumbnail.
  ///
  /// In en, this message translates to:
  /// **'Your Shorts thumbnail appears once YouTube has processed the video, in up to about 15 minutes. Until then you may see a different frame. You can leave the app.'**
  String get uploadDoneShortsThumbnail;

  /// No description provided for @uploadDoneVisibility.
  ///
  /// In en, this message translates to:
  /// **'Visibility: {visibility}'**
  String uploadDoneVisibility(String visibility);

  /// No description provided for @uploadDoneOpen.
  ///
  /// In en, this message translates to:
  /// **'Watch on YouTube'**
  String get uploadDoneOpen;

  /// No description provided for @uploadDoneCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy link'**
  String get uploadDoneCopy;

  /// No description provided for @uploadDoneCopied.
  ///
  /// In en, this message translates to:
  /// **'Link copied'**
  String get uploadDoneCopied;

  /// No description provided for @uploadDoneShare.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get uploadDoneShare;

  /// No description provided for @uploadDoneClose.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get uploadDoneClose;

  /// No description provided for @shareAppPosted.
  ///
  /// In en, this message translates to:
  /// **'Shared to {app}'**
  String shareAppPosted(String app);

  /// No description provided for @shareAppCancelled.
  ///
  /// In en, this message translates to:
  /// **'{app} post cancelled.'**
  String shareAppCancelled(String app);

  /// No description provided for @shareAppFailed.
  ///
  /// In en, this message translates to:
  /// **'{app} couldn\'t take the video. {message}'**
  String shareAppFailed(String app, String message);

  /// No description provided for @tiktokUploadTitle.
  ///
  /// In en, this message translates to:
  /// **'Post to TikTok'**
  String get tiktokUploadTitle;

  /// No description provided for @tiktokAccountTitle.
  ///
  /// In en, this message translates to:
  /// **'TikTok account'**
  String get tiktokAccountTitle;

  /// No description provided for @tiktokCaptionHint.
  ///
  /// In en, this message translates to:
  /// **'Caption, #hashtags, @mentions'**
  String get tiktokCaptionHint;

  /// No description provided for @tiktokPrivacyChoose.
  ///
  /// In en, this message translates to:
  /// **'Choose who can watch'**
  String get tiktokPrivacyChoose;

  /// No description provided for @tiktokPrivacyPublic.
  ///
  /// In en, this message translates to:
  /// **'Everyone'**
  String get tiktokPrivacyPublic;

  /// No description provided for @tiktokPrivacyFriends.
  ///
  /// In en, this message translates to:
  /// **'Friends (follow each other)'**
  String get tiktokPrivacyFriends;

  /// No description provided for @tiktokPrivacyFollowers.
  ///
  /// In en, this message translates to:
  /// **'Followers'**
  String get tiktokPrivacyFollowers;

  /// No description provided for @tiktokPrivacySelf.
  ///
  /// In en, this message translates to:
  /// **'Only me'**
  String get tiktokPrivacySelf;

  /// No description provided for @tiktokInteractionTitle.
  ///
  /// In en, this message translates to:
  /// **'Allow others to'**
  String get tiktokInteractionTitle;

  /// No description provided for @tiktokAllowComment.
  ///
  /// In en, this message translates to:
  /// **'Comment'**
  String get tiktokAllowComment;

  /// No description provided for @tiktokAllowDuet.
  ///
  /// In en, this message translates to:
  /// **'Duet'**
  String get tiktokAllowDuet;

  /// No description provided for @tiktokAllowStitch.
  ///
  /// In en, this message translates to:
  /// **'Stitch'**
  String get tiktokAllowStitch;

  /// No description provided for @tiktokInteractionOff.
  ///
  /// In en, this message translates to:
  /// **'Turned off in your TikTok settings'**
  String get tiktokInteractionOff;

  /// No description provided for @tiktokDisclose.
  ///
  /// In en, this message translates to:
  /// **'Disclose video content'**
  String get tiktokDisclose;

  /// No description provided for @tiktokDiscloseHelp.
  ///
  /// In en, this message translates to:
  /// **'Turn on if this video promotes goods, a brand or a service.'**
  String get tiktokDiscloseHelp;

  /// No description provided for @tiktokYourBrand.
  ///
  /// In en, this message translates to:
  /// **'Your brand'**
  String get tiktokYourBrand;

  /// No description provided for @tiktokYourBrandHelp.
  ///
  /// In en, this message translates to:
  /// **'You\'re promoting yourself or your own business. Labelled \"Promotional content\".'**
  String get tiktokYourBrandHelp;

  /// No description provided for @tiktokBrandedContent.
  ///
  /// In en, this message translates to:
  /// **'Branded content'**
  String get tiktokBrandedContent;

  /// No description provided for @tiktokBrandedContentHelp.
  ///
  /// In en, this message translates to:
  /// **'You\'re promoting another brand or a third party. Labelled \"Paid partnership\".'**
  String get tiktokBrandedContentHelp;

  /// No description provided for @tiktokDiscloseNeedOne.
  ///
  /// In en, this message translates to:
  /// **'Choose at least one to post.'**
  String get tiktokDiscloseNeedOne;

  /// No description provided for @tiktokBrandedNotPrivate.
  ///
  /// In en, this message translates to:
  /// **'Branded content can\'t be posted as Only me.'**
  String get tiktokBrandedNotPrivate;

  /// No description provided for @tiktokConsent.
  ///
  /// In en, this message translates to:
  /// **'By posting, you agree to TikTok\'s {policies}.'**
  String tiktokConsent(String policies);

  /// No description provided for @tiktokMusicPolicy.
  ///
  /// In en, this message translates to:
  /// **'Music Usage Confirmation'**
  String get tiktokMusicPolicy;

  /// No description provided for @tiktokBrandPolicy.
  ///
  /// In en, this message translates to:
  /// **'Branded Content Policy'**
  String get tiktokBrandPolicy;

  /// No description provided for @tiktokAnd.
  ///
  /// In en, this message translates to:
  /// **' and '**
  String get tiktokAnd;

  /// No description provided for @tiktokPost.
  ///
  /// In en, this message translates to:
  /// **'Post'**
  String get tiktokPost;

  /// No description provided for @tiktokPostAndYouTube.
  ///
  /// In en, this message translates to:
  /// **'Post to TikTok & YouTube'**
  String get tiktokPostAndYouTube;

  /// No description provided for @tiktokUploading.
  ///
  /// In en, this message translates to:
  /// **'Uploading {percent}%'**
  String tiktokUploading(int percent);

  /// No description provided for @tiktokProcessing.
  ///
  /// In en, this message translates to:
  /// **'TikTok is processing…'**
  String get tiktokProcessing;

  /// No description provided for @youtubeExporting.
  ///
  /// In en, this message translates to:
  /// **'Preparing {percent}%'**
  String youtubeExporting(int percent);

  /// No description provided for @youtubeUploading.
  ///
  /// In en, this message translates to:
  /// **'Uploading {percent}%'**
  String youtubeUploading(int percent);

  /// No description provided for @youtubeFinishing.
  ///
  /// In en, this message translates to:
  /// **'Finishing…'**
  String get youtubeFinishing;

  /// No description provided for @crossPostUploadingYouTube.
  ///
  /// In en, this message translates to:
  /// **'YouTube {percent}%'**
  String crossPostUploadingYouTube(int percent);

  /// No description provided for @crossPostUploadingTikTok.
  ///
  /// In en, this message translates to:
  /// **'TikTok {percent}%'**
  String crossPostUploadingTikTok(int percent);

  /// No description provided for @crossPostProcessingTikTok.
  ///
  /// In en, this message translates to:
  /// **'TikTok is processing…'**
  String get crossPostProcessingTikTok;

  /// No description provided for @tiktokDoneTitle.
  ///
  /// In en, this message translates to:
  /// **'Posted to TikTok'**
  String get tiktokDoneTitle;

  /// No description provided for @tiktokDoneProcessing.
  ///
  /// In en, this message translates to:
  /// **'It may take a few minutes to appear on your profile.'**
  String get tiktokDoneProcessing;

  /// No description provided for @tiktokOpen.
  ///
  /// In en, this message translates to:
  /// **'Open TikTok'**
  String get tiktokOpen;

  /// No description provided for @tiktokFinishInApp.
  ///
  /// In en, this message translates to:
  /// **'Finish in the TikTok app instead'**
  String get tiktokFinishInApp;

  /// No description provided for @tiktokTooLong.
  ///
  /// In en, this message translates to:
  /// **'This account can post videos up to {max} seconds.'**
  String tiktokTooLong(int max);

  /// No description provided for @tiktokConnectHelp.
  ///
  /// In en, this message translates to:
  /// **'Connect your TikTok account to post directly from here.'**
  String get tiktokConnectHelp;

  /// No description provided for @tiktokErrServer.
  ///
  /// In en, this message translates to:
  /// **'TikTok isn\'t set up on our server yet. Please try again later.'**
  String get tiktokErrServer;

  /// No description provided for @tiktokErrDenied.
  ///
  /// In en, this message translates to:
  /// **'Allow posting to TikTok to continue.'**
  String get tiktokErrDenied;

  /// No description provided for @tiktokErrAuth.
  ///
  /// In en, this message translates to:
  /// **'Your TikTok sign-in has expired. Please connect again.'**
  String get tiktokErrAuth;

  /// No description provided for @tiktokErrPrivateOnly.
  ///
  /// In en, this message translates to:
  /// **'Until EasyCut passes TikTok\'s review, TikTok only allows posting from a private account. In the TikTok app, go to Settings and privacy → Privacy and turn on Private account, then try again.'**
  String get tiktokErrPrivateOnly;

  /// No description provided for @tiktokErrSpam.
  ///
  /// In en, this message translates to:
  /// **'TikTok has limited posting for now. Please try again later.'**
  String get tiktokErrSpam;

  /// No description provided for @tiktokErrBanned.
  ///
  /// In en, this message translates to:
  /// **'This TikTok account can\'t post right now. Try another account.'**
  String get tiktokErrBanned;

  /// No description provided for @tiktokErrPrivacyMismatch.
  ///
  /// In en, this message translates to:
  /// **'That visibility isn\'t available for this account. Choose another.'**
  String get tiktokErrPrivacyMismatch;

  /// No description provided for @tiktokErrFailed.
  ///
  /// In en, this message translates to:
  /// **'TikTok couldn\'t process the video.'**
  String get tiktokErrFailed;

  /// No description provided for @tiktokSwitchAccount.
  ///
  /// In en, this message translates to:
  /// **'Use another account'**
  String get tiktokSwitchAccount;

  /// Android gallery tab: the system photo picker replaces the in-app grid.
  ///
  /// In en, this message translates to:
  /// **'Pick photos and videos from your gallery. They are added in the order you select them.'**
  String get gallerySystemPickerHint;

  /// Button that opens the Android system photo picker.
  ///
  /// In en, this message translates to:
  /// **'Open gallery'**
  String get gallerySystemPickerOpen;

  /// No description provided for @editorExit.
  ///
  /// In en, this message translates to:
  /// **'Exit'**
  String get editorExit;

  /// No description provided for @editorExitConfirm.
  ///
  /// In en, this message translates to:
  /// **'Stop editing and leave?'**
  String get editorExitConfirm;

  /// No description provided for @editorExitConfirmOk.
  ///
  /// In en, this message translates to:
  /// **'Exit'**
  String get editorExitConfirmOk;

  /// No description provided for @addMediaSourceTitle.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get addMediaSourceTitle;

  /// No description provided for @addMediaSourceGallery.
  ///
  /// In en, this message translates to:
  /// **'Gallery'**
  String get addMediaSourceGallery;

  /// No description provided for @addMediaSourceGalleryHint.
  ///
  /// In en, this message translates to:
  /// **'Photos and videos on this phone'**
  String get addMediaSourceGalleryHint;

  /// No description provided for @addMediaSourceBackgrounds.
  ///
  /// In en, this message translates to:
  /// **'Backgrounds'**
  String get addMediaSourceBackgrounds;

  /// No description provided for @addMediaSourceBackgroundsHint.
  ///
  /// In en, this message translates to:
  /// **'Stills for an intro or outro'**
  String get addMediaSourceBackgroundsHint;

  /// No description provided for @shareCatalogOffline.
  ///
  /// In en, this message translates to:
  /// **'No network connection — couldn\'t load share options.'**
  String get shareCatalogOffline;

  /// No description provided for @adNeedsNetwork.
  ///
  /// In en, this message translates to:
  /// **'An internet connection is needed to watch the ad. Check your connection and try again.'**
  String get adNeedsNetwork;

  /// No description provided for @adNeedsNetworkTitle.
  ///
  /// In en, this message translates to:
  /// **'No connection'**
  String get adNeedsNetworkTitle;

  /// Backgrounds screen when the server list can't load
  ///
  /// In en, this message translates to:
  /// **'No network connection — couldn\'t load backgrounds.'**
  String get backgroundsOffline;

  /// Timeline chip after the last clip that appends the EasyCut ending
  ///
  /// In en, this message translates to:
  /// **'Ending'**
  String get timelineAddEnding;

  /// Auto captions entry on the editor timeline. Keep it short: the button sits in the narrow space before the first clip and hides once that space is scrolled away
  ///
  /// In en, this message translates to:
  /// **'AI captions'**
  String get timelineAutoCaptions;

  /// Auto captions (speech to text) entry on the editor timeline
  ///
  /// In en, this message translates to:
  /// **'AI auto captions'**
  String get autoCaptionsTitle;

  /// Subscription management across App Store / Google Play
  ///
  /// In en, this message translates to:
  /// **'Manage subscription'**
  String get subscriptionManage;

  /// Subscription management across App Store / Google Play
  ///
  /// In en, this message translates to:
  /// **'Change or cancel in {store}'**
  String subscriptionManageHint(String store);

  /// Subscription management across App Store / Google Play
  ///
  /// In en, this message translates to:
  /// **'You subscribed on {device} ({store}). To change or cancel it, please use that device.'**
  String subscriptionOtherStore(String device, String store);

  /// Subscription management across App Store / Google Play
  ///
  /// In en, this message translates to:
  /// **'Change on {device}'**
  String planManagedElsewhereCta(String device);

  /// Subscription management across App Store / Google Play
  ///
  /// In en, this message translates to:
  /// **'Subscribed on {device}'**
  String subscriptionOtherStoreTitle(String device);

  /// Auto captions (on-device speech to text)
  ///
  /// In en, this message translates to:
  /// **'Recognizes speech in your video and adds captions. Only the audio is sent to our server for recognition, and it is not stored.'**
  String get autoCaptionsIntro;

  /// Auto captions (on-device speech to text)
  ///
  /// In en, this message translates to:
  /// **'Create captions'**
  String get autoCaptionsStart;

  /// Auto captions (on-device speech to text)
  ///
  /// In en, this message translates to:
  /// **'Added {count} captions'**
  String autoCaptionsDone(int count);

  /// Auto captions (on-device speech to text)
  ///
  /// In en, this message translates to:
  /// **'No speech was found in this video.'**
  String get autoCaptionsNoSpeech;

  /// Auto captions (on-device speech to text)
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t create captions. Check your connection and try again.'**
  String get autoCaptionsFailed;

  /// Auto captions (on-device speech to text)
  ///
  /// In en, this message translates to:
  /// **'Keep the app open until it finishes.'**
  String get autoCaptionsKeepOpen;

  /// Auto captions options sheet
  ///
  /// In en, this message translates to:
  /// **'Spoken language'**
  String get autoCaptionsLanguage;

  /// Auto captions options sheet
  ///
  /// In en, this message translates to:
  /// **'Detect automatically'**
  String get autoCaptionsLanguageAuto;

  /// No description provided for @captionSetupTitle.
  ///
  /// In en, this message translates to:
  /// **'Part and style'**
  String get captionSetupTitle;

  /// No description provided for @captionSetupHint.
  ///
  /// In en, this message translates to:
  /// **'Drag the caption to place it. Tap it to change the style.'**
  String get captionSetupHint;

  /// No description provided for @captionSetupStyle.
  ///
  /// In en, this message translates to:
  /// **'Style: {style}'**
  String captionSetupStyle(String style);

  /// No description provided for @captionRangeAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get captionRangeAll;

  /// No description provided for @captionRangeFromHere.
  ///
  /// In en, this message translates to:
  /// **'From current position'**
  String get captionRangeFromHere;

  /// No description provided for @captionRangeEarlier.
  ///
  /// In en, this message translates to:
  /// **'1 second earlier'**
  String get captionRangeEarlier;

  /// No description provided for @captionRangeLater.
  ///
  /// In en, this message translates to:
  /// **'1 second later'**
  String get captionRangeLater;

  /// No description provided for @captionRangeMaxNote.
  ///
  /// In en, this message translates to:
  /// **'Up to {minutes} minutes at a time.'**
  String captionRangeMaxNote(int minutes);

  /// Auto captions options sheet
  ///
  /// In en, this message translates to:
  /// **'Basic'**
  String get autoCaptionsStyleDefault;

  /// Auto captions options sheet
  ///
  /// In en, this message translates to:
  /// **'Choosing the language makes captions more accurate.'**
  String get autoCaptionsLanguageHint;

  /// Auto captions: on-device recognition failed (not a network problem)
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t create captions. Please try again.'**
  String get autoCaptionsFailedRecognize;

  /// No description provided for @autoCaptionsWatchAd.
  ///
  /// In en, this message translates to:
  /// **'Watch an ad while captions are made'**
  String get autoCaptionsWatchAd;

  /// No description provided for @autoCaptionsTooLong.
  ///
  /// In en, this message translates to:
  /// **'AI auto captions cover up to {minutes} minutes at a time. Pick a shorter part and try again.'**
  String autoCaptionsTooLong(int minutes);

  /// No description provided for @autoCaptionsAdNotFinished.
  ///
  /// In en, this message translates to:
  /// **'Watch the ad to the end to create captions.'**
  String get autoCaptionsAdNotFinished;

  /// No description provided for @autoCaptionsOffline.
  ///
  /// In en, this message translates to:
  /// **'You are offline, so captions can’t be created.'**
  String get autoCaptionsOffline;

  /// No description provided for @autoCaptionsPreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing audio…'**
  String get autoCaptionsPreparing;

  /// No description provided for @autoCaptionsWorking.
  ///
  /// In en, this message translates to:
  /// **'Creating captions…'**
  String get autoCaptionsWorking;

  /// No description provided for @timelineEditAllTexts.
  ///
  /// In en, this message translates to:
  /// **'Edit text'**
  String get timelineEditAllTexts;

  /// No description provided for @timelineVoice.
  ///
  /// In en, this message translates to:
  /// **'Voice'**
  String get timelineVoice;

  /// No description provided for @textBatchEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit text'**
  String get textBatchEditTitle;

  /// No description provided for @textBatchEditSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get textBatchEditSave;

  /// No description provided for @textBatchHint.
  ///
  /// In en, this message translates to:
  /// **'Tap the words to change them. Tap \'Move & style\' on the right to set the position, size and style on the video, then apply it to all texts.'**
  String get textBatchHint;

  /// No description provided for @textBatchMoveAll.
  ///
  /// In en, this message translates to:
  /// **'Move all captions'**
  String get textBatchMoveAll;

  /// No description provided for @textBatchStyleButton.
  ///
  /// In en, this message translates to:
  /// **'Move & style'**
  String get textBatchStyleButton;

  /// No description provided for @textBatchEditSticker.
  ///
  /// In en, this message translates to:
  /// **'Sticker'**
  String get textBatchEditSticker;

  /// No description provided for @textBatchEditDiscardTitle.
  ///
  /// In en, this message translates to:
  /// **'Discard your changes?'**
  String get textBatchEditDiscardTitle;

  /// No description provided for @textBatchEditDiscard.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get textBatchEditDiscard;

  /// No description provided for @textBatchEditKeepEditing.
  ///
  /// In en, this message translates to:
  /// **'Keep editing'**
  String get textBatchEditKeepEditing;

  /// No description provided for @textStyleApplyToAll.
  ///
  /// In en, this message translates to:
  /// **'Apply to other captions'**
  String get textStyleApplyToAll;

  /// No description provided for @textBatchEditDone.
  ///
  /// In en, this message translates to:
  /// **'Updated {count} texts'**
  String textBatchEditDone(int count);

  /// No description provided for @autoCaptionsStylePreview.
  ///
  /// In en, this message translates to:
  /// **'Your captions look like this'**
  String get autoCaptionsStylePreview;

  /// ending: Korean particle after the number, closed = 으로, open = 로
  ///
  /// In en, this message translates to:
  /// **'Create captions with {cost} credits'**
  String autoCaptionsCreateWithCredits(int cost, String ending);

  /// No description provided for @autoCaptionsCreateWithAd.
  ///
  /// In en, this message translates to:
  /// **'Watch an ad to create captions'**
  String get autoCaptionsCreateWithAd;

  /// No description provided for @autoCaptionsUseCredits.
  ///
  /// In en, this message translates to:
  /// **'Make it with {cost} credits (you have {balance})'**
  String autoCaptionsUseCredits(int cost, int balance);

  /// Mac: AI captions sheet button for non-subscribers; opens the paywall.
  ///
  /// In en, this message translates to:
  /// **'Subscribe to use AI captions'**
  String get autoCaptionsSubscribeToUse;

  /// Mac: note under the subscribe button on the AI captions sheet.
  ///
  /// In en, this message translates to:
  /// **'AI captions are for subscribers. A subscription adds credits every month.'**
  String get autoCaptionsSubscribersOnly;

  /// No description provided for @autoCaptionsCreditsShortSubscribed.
  ///
  /// In en, this message translates to:
  /// **'Not enough credits this month (need {cost}, have {balance}). They refill on the 1st.'**
  String autoCaptionsCreditsShortSubscribed(int cost, int balance);

  /// No description provided for @autoCaptionsCreditsShortFree.
  ///
  /// In en, this message translates to:
  /// **'Not enough credits (need {cost}, have {balance}). Subscribe to get credits every month and skip the ads.'**
  String autoCaptionsCreditsShortFree(int cost, int balance);

  /// No description provided for @autoCaptionsSubscribeForCredits.
  ///
  /// In en, this message translates to:
  /// **'Get {credits}/month'**
  String autoCaptionsSubscribeForCredits(int credits);

  /// No description provided for @autoCaptionsCreditsShort.
  ///
  /// In en, this message translates to:
  /// **'Not enough credits. You can watch an ad instead.'**
  String get autoCaptionsCreditsShort;

  /// No description provided for @autoCaptionsFreeUsed.
  ///
  /// In en, this message translates to:
  /// **'This phone\'s free captions were already used. Try again to choose another way.'**
  String get autoCaptionsFreeUsed;

  /// No description provided for @autoCaptionsRetryFree.
  ///
  /// In en, this message translates to:
  /// **'Make captions without an ad'**
  String get autoCaptionsRetryFree;

  /// No description provided for @autoCaptionsRetryFreeNote.
  ///
  /// In en, this message translates to:
  /// **'You watched an ad last time but got no captions, so this one is free.'**
  String get autoCaptionsRetryFreeNote;

  /// No description provided for @autoCaptionsFirstFree.
  ///
  /// In en, this message translates to:
  /// **'Make captions now, no ad'**
  String get autoCaptionsFirstFree;

  /// No description provided for @autoCaptionsFirstFreeNote.
  ///
  /// In en, this message translates to:
  /// **'Your first AI captions need no ad.'**
  String get autoCaptionsFirstFreeNote;

  /// No description provided for @autoCaptionsNoSpeechSaved.
  ///
  /// In en, this message translates to:
  /// **'No speech was found. Your ad view is saved, so your next AI auto captions need no ad.'**
  String get autoCaptionsNoSpeechSaved;

  /// No description provided for @autoCaptionsNoSpeechRefunded.
  ///
  /// In en, this message translates to:
  /// **'No speech was found, so your credits were returned.'**
  String get autoCaptionsNoSpeechRefunded;

  /// No description provided for @autoCaptionsNoSpeechFreeRun.
  ///
  /// In en, this message translates to:
  /// **'No speech was found. Your next AI auto captions run is free.'**
  String get autoCaptionsNoSpeechFreeRun;

  /// No description provided for @autoCaptionsFailedSaved.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t create captions. Your ad view is saved, so trying again needs no ad.'**
  String get autoCaptionsFailedSaved;

  /// No description provided for @autoCaptionsCreditsShortTitle.
  ///
  /// In en, this message translates to:
  /// **'Not enough credits'**
  String get autoCaptionsCreditsShortTitle;

  /// No description provided for @captionKindTitle.
  ///
  /// In en, this message translates to:
  /// **'Which captions do you need?'**
  String get captionKindTitle;

  /// No description provided for @captionKindScene.
  ///
  /// In en, this message translates to:
  /// **'AI writes captions'**
  String get captionKindScene;

  /// No description provided for @captionKindSceneBody.
  ///
  /// In en, this message translates to:
  /// **'From what it sees'**
  String get captionKindSceneBody;

  /// No description provided for @captionKindSpeech.
  ///
  /// In en, this message translates to:
  /// **'Speech to captions'**
  String get captionKindSpeech;

  /// No description provided for @captionKindSpeechBody.
  ///
  /// In en, this message translates to:
  /// **'Word for word'**
  String get captionKindSpeechBody;

  /// No description provided for @captionKindSpeechSample.
  ///
  /// In en, this message translates to:
  /// **'Day one of my trip!'**
  String get captionKindSpeechSample;

  /// No description provided for @captionReviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Check captions'**
  String get captionReviewTitle;

  /// No description provided for @captionReviewFinish.
  ///
  /// In en, this message translates to:
  /// **'Finish here'**
  String get captionReviewFinish;

  /// No description provided for @captionReviewDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get captionReviewDone;

  /// No description provided for @sceneCaptionsNoAudio.
  ///
  /// In en, this message translates to:
  /// **'This video has no sound, so AI writes the captions from what it sees.'**
  String get sceneCaptionsNoAudio;

  /// No description provided for @sceneCaptionsPrivacy.
  ///
  /// In en, this message translates to:
  /// **'Your video\'s pictures and sound may be sent to Google AI and are not stored.'**
  String get sceneCaptionsPrivacy;

  /// No description provided for @sceneCaptionsTone.
  ///
  /// In en, this message translates to:
  /// **'Tone'**
  String get sceneCaptionsTone;

  /// No description provided for @sceneCaptionsToneInfo.
  ///
  /// In en, this message translates to:
  /// **'Informative'**
  String get sceneCaptionsToneInfo;

  /// No description provided for @sceneCaptionsToneMood.
  ///
  /// In en, this message translates to:
  /// **'Emotional'**
  String get sceneCaptionsToneMood;

  /// No description provided for @sceneCaptionsToneFun.
  ///
  /// In en, this message translates to:
  /// **'Funny'**
  String get sceneCaptionsToneFun;

  /// No description provided for @sceneCaptionsFocus.
  ///
  /// In en, this message translates to:
  /// **'Tell the AI what you want (optional)'**
  String get sceneCaptionsFocus;

  /// No description provided for @sceneCaptionsFocusHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Focus on what people are doing'**
  String get sceneCaptionsFocusHint;

  /// No description provided for @sceneCaptionsPreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing pictures…'**
  String get sceneCaptionsPreparing;

  /// No description provided for @sceneCaptionsDone.
  ///
  /// In en, this message translates to:
  /// **'Added {count} captions. AI wrote them, so please check the facts.'**
  String sceneCaptionsDone(int count);

  /// No description provided for @editorToolText.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get editorToolText;

  /// No description provided for @editorToolSticker.
  ///
  /// In en, this message translates to:
  /// **'Sticker'**
  String get editorToolSticker;

  /// No description provided for @editorToolMusic.
  ///
  /// In en, this message translates to:
  /// **'Music'**
  String get editorToolMusic;

  /// No description provided for @editorToolVoice.
  ///
  /// In en, this message translates to:
  /// **'Voice'**
  String get editorToolVoice;

  /// No description provided for @editorToolSplit.
  ///
  /// In en, this message translates to:
  /// **'Split'**
  String get editorToolSplit;

  /// No description provided for @editorToolEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get editorToolEdit;

  /// No description provided for @editorToolSpeed.
  ///
  /// In en, this message translates to:
  /// **'Speed'**
  String get editorToolSpeed;

  /// No description provided for @editorToolDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get editorToolDelete;

  /// No description provided for @editorToolDuplicate.
  ///
  /// In en, this message translates to:
  /// **'Duplicate'**
  String get editorToolDuplicate;

  /// No description provided for @editorToolDuck.
  ///
  /// In en, this message translates to:
  /// **'Lower for voice'**
  String get editorToolDuck;

  /// No description provided for @homeNewVideo.
  ///
  /// In en, this message translates to:
  /// **'Edit video'**
  String get homeNewVideo;

  /// No description provided for @homeEmptyCaptionsHint.
  ///
  /// In en, this message translates to:
  /// **'Pick a video and AI writes the captions'**
  String get homeEmptyCaptionsHint;

  /// No description provided for @homeEmptyCaptions.
  ///
  /// In en, this message translates to:
  /// **'Caption my video'**
  String get homeEmptyCaptions;

  /// No description provided for @homeToolFiles.
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get homeToolFiles;

  /// No description provided for @homeToolRecord.
  ///
  /// In en, this message translates to:
  /// **'Record'**
  String get homeToolRecord;

  /// No description provided for @homeToolShare.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get homeToolShare;

  /// No description provided for @homeToolCaptions.
  ///
  /// In en, this message translates to:
  /// **'AI captions'**
  String get homeToolCaptions;

  /// No description provided for @homeBannerAllInOne.
  ///
  /// In en, this message translates to:
  /// **'Pick clips, AI does the rest'**
  String get homeBannerAllInOne;

  /// No description provided for @homeBannerCaptions.
  ///
  /// In en, this message translates to:
  /// **'AI writes your captions'**
  String get homeBannerCaptions;

  /// No description provided for @homeBannerAutoCut.
  ///
  /// In en, this message translates to:
  /// **'Cut right to the music'**
  String get homeBannerAutoCut;

  /// No description provided for @homeBannerVideoTitle.
  ///
  /// In en, this message translates to:
  /// **'First Snow'**
  String get homeBannerVideoTitle;

  /// No description provided for @homeBannerVideoCaption.
  ///
  /// In en, this message translates to:
  /// **'All wrapped up'**
  String get homeBannerVideoCaption;

  /// No description provided for @homeBannerTalk1.
  ///
  /// In en, this message translates to:
  /// **'Hi everyone!'**
  String get homeBannerTalk1;

  /// No description provided for @homeBannerTalk2.
  ///
  /// In en, this message translates to:
  /// **'So excited today'**
  String get homeBannerTalk2;

  /// No description provided for @cameraAccessDenied.
  ///
  /// In en, this message translates to:
  /// **'Camera access is off. Allow the camera in Settings to start recording.'**
  String get cameraAccessDenied;

  /// No description provided for @videoPickFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open the video. Please try again, or pick another video if it keeps failing.'**
  String get videoPickFailed;

  /// No description provided for @exportFailedRetry.
  ///
  /// In en, this message translates to:
  /// **'Export failed. Please try again in a moment. If it keeps failing, restart the app and try again.'**
  String get exportFailedRetry;

  /// No description provided for @icloudDownloadTitle.
  ///
  /// In en, this message translates to:
  /// **'Downloading from iCloud'**
  String get icloudDownloadTitle;

  /// No description provided for @icloudDownloadBody.
  ///
  /// In en, this message translates to:
  /// **'This video is stored in iCloud, so it is being downloaded to your phone. Long videos can take a little while.'**
  String get icloudDownloadBody;

  /// No description provided for @icloudDownloadProgress.
  ///
  /// In en, this message translates to:
  /// **'{percent}%'**
  String icloudDownloadProgress(int percent);

  /// No description provided for @icloudDownloadProgressMany.
  ///
  /// In en, this message translates to:
  /// **'{current} of {total} · {percent}%'**
  String icloudDownloadProgressMany(int current, int total, int percent);

  /// No description provided for @icloudDownloadFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t download the video from iCloud. Check your internet connection and try again.'**
  String get icloudDownloadFailed;

  /// No description provided for @exportSourceMissingTitle.
  ///
  /// In en, this message translates to:
  /// **'Can\'t find the original video'**
  String get exportSourceMissingTitle;

  /// No description provided for @exportSourceMissingBody.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 video was deleted from Photos or can\'t be opened.} other{{count} videos were deleted from Photos or can\'t be opened.}} Delete the selected clip or swap in another video, then export again.'**
  String exportSourceMissingBody(int count);

  /// No description provided for @exportSourceMissingOk.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get exportSourceMissingOk;

  /// No description provided for @showcaseCaption1.
  ///
  /// In en, this message translates to:
  /// **'Stand before the Temple of Garni.'**
  String get showcaseCaption1;

  /// No description provided for @homeToolPhoto.
  ///
  /// In en, this message translates to:
  /// **'Photo edit'**
  String get homeToolPhoto;

  /// No description provided for @photoEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Photo edit'**
  String get photoEditTitle;

  /// No description provided for @photoToolCollage.
  ///
  /// In en, this message translates to:
  /// **'Collage'**
  String get photoToolCollage;

  /// No description provided for @photoToolCollageDesc.
  ///
  /// In en, this message translates to:
  /// **'Put several photos into one'**
  String get photoToolCollageDesc;

  /// No description provided for @photoToolCanvas.
  ///
  /// In en, this message translates to:
  /// **'Canvas'**
  String get photoToolCanvas;

  /// No description provided for @photoToolCanvasDesc.
  ///
  /// In en, this message translates to:
  /// **'Fit a photo to any ratio'**
  String get photoToolCanvasDesc;

  /// No description provided for @photoToolBatch.
  ///
  /// In en, this message translates to:
  /// **'Batch edit'**
  String get photoToolBatch;

  /// No description provided for @photoToolBatchDesc.
  ///
  /// In en, this message translates to:
  /// **'Same look on many photos at once'**
  String get photoToolBatchDesc;

  /// Mac photo tool card: button that opens the Finder panel to pick photos.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get photoOpenFiles;

  /// Mac photo tool card: photos can also be dragged onto the card.
  ///
  /// In en, this message translates to:
  /// **'Or drag photos here'**
  String get photoDropHint;

  /// Mac: files dropped on a photo tool card held no images.
  ///
  /// In en, this message translates to:
  /// **'Only photo files can be added'**
  String get photoDropOnlyImages;

  /// No description provided for @photoLayout.
  ///
  /// In en, this message translates to:
  /// **'Layout'**
  String get photoLayout;

  /// No description provided for @photoRatio.
  ///
  /// In en, this message translates to:
  /// **'Ratio'**
  String get photoRatio;

  /// No description provided for @photoRatioOriginal.
  ///
  /// In en, this message translates to:
  /// **'Original'**
  String get photoRatioOriginal;

  /// No description provided for @photoSpacing.
  ///
  /// In en, this message translates to:
  /// **'Spacing'**
  String get photoSpacing;

  /// No description provided for @photoSpacingNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get photoSpacingNone;

  /// No description provided for @photoSpacingThin.
  ///
  /// In en, this message translates to:
  /// **'Thin'**
  String get photoSpacingThin;

  /// No description provided for @photoSpacingWide.
  ///
  /// In en, this message translates to:
  /// **'Wide'**
  String get photoSpacingWide;

  /// No description provided for @photoBackground.
  ///
  /// In en, this message translates to:
  /// **'Background'**
  String get photoBackground;

  /// No description provided for @photoBgBlur.
  ///
  /// In en, this message translates to:
  /// **'Blur'**
  String get photoBgBlur;

  /// No description provided for @photoBgWhite.
  ///
  /// In en, this message translates to:
  /// **'White'**
  String get photoBgWhite;

  /// No description provided for @photoBgBlack.
  ///
  /// In en, this message translates to:
  /// **'Black'**
  String get photoBgBlack;

  /// No description provided for @photoCorners.
  ///
  /// In en, this message translates to:
  /// **'Corners'**
  String get photoCorners;

  /// No description provided for @photoCornersSquare.
  ///
  /// In en, this message translates to:
  /// **'Square'**
  String get photoCornersSquare;

  /// No description provided for @photoCornersRound.
  ///
  /// In en, this message translates to:
  /// **'Round'**
  String get photoCornersRound;

  /// No description provided for @photoSize.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get photoSize;

  /// No description provided for @photoFilter.
  ///
  /// In en, this message translates to:
  /// **'Filter'**
  String get photoFilter;

  /// No description provided for @photoBrightness.
  ///
  /// In en, this message translates to:
  /// **'Brightness'**
  String get photoBrightness;

  /// No description provided for @photoContrast.
  ///
  /// In en, this message translates to:
  /// **'Contrast'**
  String get photoContrast;

  /// No description provided for @photoSwapHint.
  ///
  /// In en, this message translates to:
  /// **'Tap a photo, then another cell to swap them'**
  String get photoSwapHint;

  /// No description provided for @photoSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving…'**
  String get photoSaving;

  /// No description provided for @photoSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save. Please try again.'**
  String get photoSaveFailed;

  /// No description provided for @photoLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the photos.'**
  String get photoLoadFailed;

  /// No description provided for @photoSavedTitle.
  ///
  /// In en, this message translates to:
  /// **'Saved to your album'**
  String get photoSavedTitle;

  /// Mac photo share page: the edited photos were saved as files in a folder the user picked.
  ///
  /// In en, this message translates to:
  /// **'Saved to file'**
  String get photoSavedToFileTitle;

  /// No description provided for @photoDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get photoDone;

  /// No description provided for @photoMakeAnother.
  ///
  /// In en, this message translates to:
  /// **'Make another'**
  String get photoMakeAnother;

  /// No description provided for @photoSavingProgress.
  ///
  /// In en, this message translates to:
  /// **'Saving {done}/{total}'**
  String photoSavingProgress(int done, int total);

  /// No description provided for @photoSavedCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 photo} other{{count} photos}}'**
  String photoSavedCount(int count);

  /// No description provided for @photoCollageNeedMore.
  ///
  /// In en, this message translates to:
  /// **'Pick at least {count} photos for a collage'**
  String photoCollageNeedMore(int count);

  /// No description provided for @galleryMaxReached.
  ///
  /// In en, this message translates to:
  /// **'You can pick up to {count}'**
  String galleryMaxReached(int count);

  /// No description provided for @photoSaveGateTitle.
  ///
  /// In en, this message translates to:
  /// **'Save photo'**
  String get photoSaveGateTitle;

  /// No description provided for @photoSaveGateBody.
  ///
  /// In en, this message translates to:
  /// **'Watch an ad to save for free. With Plus or higher, photos save right away with no ads.'**
  String get photoSaveGateBody;

  /// No description provided for @photoSaveWithAd.
  ///
  /// In en, this message translates to:
  /// **'Watch an ad and save'**
  String get photoSaveWithAd;

  /// No description provided for @photoSaveSubscribe.
  ///
  /// In en, this message translates to:
  /// **'Subscribe and save ad-free'**
  String get photoSaveSubscribe;

  /// No description provided for @photoSaveAdNotFinished.
  ///
  /// In en, this message translates to:
  /// **'Watch the ad to the end to save.'**
  String get photoSaveAdNotFinished;

  /// No description provided for @photoShareTitle.
  ///
  /// In en, this message translates to:
  /// **'Share photo'**
  String get photoShareTitle;

  /// No description provided for @textBatchNarration.
  ///
  /// In en, this message translates to:
  /// **'Turn into voice'**
  String get textBatchNarration;

  /// No description provided for @textBatchNarrationHint.
  ///
  /// In en, this message translates to:
  /// **'Tap when your words are ready. A voice reads them and adds them as audio.'**
  String get textBatchNarrationHint;

  /// No description provided for @narrationSheetTitle.
  ///
  /// In en, this message translates to:
  /// **'Turn into voice'**
  String get narrationSheetTitle;

  /// No description provided for @narrationSheetIntro.
  ///
  /// In en, this message translates to:
  /// **'A voice reads {count} texts and adds them to the audio track, each timed to its text.'**
  String narrationSheetIntro(int count);

  /// No description provided for @narrationEngineDevice.
  ///
  /// In en, this message translates to:
  /// **'Device voice'**
  String get narrationEngineDevice;

  /// No description provided for @narrationEngineCloud.
  ///
  /// In en, this message translates to:
  /// **'AI voice'**
  String get narrationEngineCloud;

  /// No description provided for @narrationEngineDeviceNote.
  ///
  /// In en, this message translates to:
  /// **'Reads with the voices installed on this device. They differ from device to device.'**
  String get narrationEngineDeviceNote;

  /// No description provided for @narrationEngineCloudNote.
  ///
  /// In en, this message translates to:
  /// **'Reads with a natural, human-like AI voice.'**
  String get narrationEngineCloudNote;

  /// No description provided for @narrationGender.
  ///
  /// In en, this message translates to:
  /// **'Voice'**
  String get narrationGender;

  /// No description provided for @narrationGenderFemale.
  ///
  /// In en, this message translates to:
  /// **'Female'**
  String get narrationGenderFemale;

  /// No description provided for @narrationGenderMale.
  ///
  /// In en, this message translates to:
  /// **'Male'**
  String get narrationGenderMale;

  /// No description provided for @narrationTone.
  ///
  /// In en, this message translates to:
  /// **'Tone'**
  String get narrationTone;

  /// No description provided for @narrationToneCalm.
  ///
  /// In en, this message translates to:
  /// **'Calm'**
  String get narrationToneCalm;

  /// No description provided for @narrationToneBright.
  ///
  /// In en, this message translates to:
  /// **'Bright'**
  String get narrationToneBright;

  /// No description provided for @narrationToneWarm.
  ///
  /// In en, this message translates to:
  /// **'Warm'**
  String get narrationToneWarm;

  /// No description provided for @narrationToneFirm.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get narrationToneFirm;

  /// No description provided for @narrationPreview.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get narrationPreview;

  /// No description provided for @narrationPreviewStop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get narrationPreviewStop;

  /// No description provided for @narrationPreviewFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t play the preview.'**
  String get narrationPreviewFailed;

  /// No description provided for @narrationMake.
  ///
  /// In en, this message translates to:
  /// **'Make voice'**
  String get narrationMake;

  /// No description provided for @narrationWatchAd.
  ///
  /// In en, this message translates to:
  /// **'Watch an ad to make it'**
  String get narrationWatchAd;

  /// No description provided for @narrationSubscribeToUse.
  ///
  /// In en, this message translates to:
  /// **'Subscribe to use AI voices'**
  String get narrationSubscribeToUse;

  /// No description provided for @narrationSubscribersOnly.
  ///
  /// In en, this message translates to:
  /// **'AI voices are for subscribers. Subscribers get credits every month.'**
  String get narrationSubscribersOnly;

  /// No description provided for @narrationCloudLimit.
  ///
  /// In en, this message translates to:
  /// **'AI voices read up to {maxTexts} texts at a time, {maxChars} characters each and {totalChars} in all. Split long texts or use the device voice.'**
  String narrationCloudLimit(int maxTexts, int maxChars, int totalChars);

  /// No description provided for @narrationNoTexts.
  ///
  /// In en, this message translates to:
  /// **'There are no texts to read'**
  String get narrationNoTexts;

  /// No description provided for @narrationProgressTitle.
  ///
  /// In en, this message translates to:
  /// **'Making the voice'**
  String get narrationProgressTitle;

  /// No description provided for @narrationProgress.
  ///
  /// In en, this message translates to:
  /// **'{done} of {total} done'**
  String narrationProgress(int done, int total);

  /// No description provided for @narrationWaiting.
  ///
  /// In en, this message translates to:
  /// **'Lots of requests right now. Waiting a moment…'**
  String get narrationWaiting;

  /// No description provided for @narrationDone.
  ///
  /// In en, this message translates to:
  /// **'Added {count} voice clips to the audio track'**
  String narrationDone(int count);

  /// No description provided for @narrationFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t make the voice. Please try again shortly.'**
  String get narrationFailed;

  /// No description provided for @narrationNetwork.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t make the voice. Check your connection and try again.'**
  String get narrationNetwork;

  /// No description provided for @narrationNoVoice.
  ///
  /// In en, this message translates to:
  /// **'No voice is available on this device. Turn on text-to-speech in Settings.'**
  String get narrationNoVoice;

  /// No description provided for @narrationAdNotFinished.
  ///
  /// In en, this message translates to:
  /// **'Watch the ad to the end to make the voice.'**
  String get narrationAdNotFinished;

  /// No description provided for @narrationOffline.
  ///
  /// In en, this message translates to:
  /// **'You\'re offline, so the voice can\'t be made.'**
  String get narrationOffline;

  /// No description provided for @narrationLengthMinSec.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min {seconds} s'**
  String narrationLengthMinSec(int minutes, int seconds);

  /// No description provided for @narrationLengthMin.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min'**
  String narrationLengthMin(int minutes);

  /// No description provided for @narrationLengthSec.
  ///
  /// In en, this message translates to:
  /// **'{seconds} s'**
  String narrationLengthSec(int seconds);

  /// No description provided for @narrationEstimate.
  ///
  /// In en, this message translates to:
  /// **'About {length} of speech'**
  String narrationEstimate(String length);

  /// No description provided for @captionsAdLimit.
  ///
  /// In en, this message translates to:
  /// **'An ad covers up to {length} of video. Longer videos use credits.'**
  String captionsAdLimit(String length);

  /// No description provided for @narrationCreditsPerBlock.
  ///
  /// In en, this message translates to:
  /// **'The AI voice costs {cost} credits per {length} of speech.'**
  String narrationCreditsPerBlock(String length, int cost);

  /// No description provided for @narrationAdLimit.
  ///
  /// In en, this message translates to:
  /// **'An ad covers up to about {length} of speech. Longer narrations use credits.'**
  String narrationAdLimit(String length);

  /// No description provided for @exportShortsTooLongTitle.
  ///
  /// In en, this message translates to:
  /// **'This will be a regular YouTube video'**
  String get exportShortsTooLongTitle;

  /// No description provided for @exportShortsTooLongBody.
  ///
  /// In en, this message translates to:
  /// **'At {length}, it goes up as a regular video, not a Short (3 minutes or less). A vertical video gets bars at the sides and can look cropped in the home feed preview. To post a Short, keep it to 2:59 or less.'**
  String exportShortsTooLongBody(String length);

  /// No description provided for @exportShortsTrim.
  ///
  /// In en, this message translates to:
  /// **'Shorten to a Short'**
  String get exportShortsTrim;

  /// No description provided for @exportShortsKeep.
  ///
  /// In en, this message translates to:
  /// **'Export anyway'**
  String get exportShortsKeep;

  /// No description provided for @exportShortsTrimHint.
  ///
  /// In en, this message translates to:
  /// **'The playhead is at 2:59. Trim what comes after it.'**
  String get exportShortsTrimHint;

  /// No description provided for @backgroundExportContinues.
  ///
  /// In en, this message translates to:
  /// **'The export keeps going in the background. Follow it with the circle on screen.'**
  String get backgroundExportContinues;

  /// No description provided for @backgroundUploadContinues.
  ///
  /// In en, this message translates to:
  /// **'The upload keeps going in the background. Follow it with the circle on screen.'**
  String get backgroundUploadContinues;

  /// No description provided for @backgroundTaskBusy.
  ///
  /// In en, this message translates to:
  /// **'Try again when the current export or upload is done.'**
  String get backgroundTaskBusy;

  /// No description provided for @backgroundExportRunning.
  ///
  /// In en, this message translates to:
  /// **'Exporting {percent}%'**
  String backgroundExportRunning(int percent);

  /// No description provided for @backgroundUploadRunning.
  ///
  /// In en, this message translates to:
  /// **'Uploading {percent}%'**
  String backgroundUploadRunning(int percent);

  /// No description provided for @backgroundExportDone.
  ///
  /// In en, this message translates to:
  /// **'Export finished'**
  String get backgroundExportDone;

  /// No description provided for @backgroundYouTubeDone.
  ///
  /// In en, this message translates to:
  /// **'Posted to YouTube'**
  String get backgroundYouTubeDone;

  /// No description provided for @backgroundTikTokDone.
  ///
  /// In en, this message translates to:
  /// **'Posted to TikTok'**
  String get backgroundTikTokDone;

  /// No description provided for @backgroundExportFailed.
  ///
  /// In en, this message translates to:
  /// **'The export didn\'t finish. Please try again.'**
  String get backgroundExportFailed;

  /// No description provided for @backgroundUploadFailed.
  ///
  /// In en, this message translates to:
  /// **'The upload didn\'t finish. Please try again.'**
  String get backgroundUploadFailed;

  /// No description provided for @backgroundTaskOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get backgroundTaskOpen;

  /// No description provided for @backgroundWorkExportTitle.
  ///
  /// In en, this message translates to:
  /// **'Exporting your video'**
  String get backgroundWorkExportTitle;

  /// No description provided for @backgroundWorkYouTubeTitle.
  ///
  /// In en, this message translates to:
  /// **'Posting to YouTube'**
  String get backgroundWorkYouTubeTitle;

  /// No description provided for @backgroundWorkTikTokTitle.
  ///
  /// In en, this message translates to:
  /// **'Posting to TikTok'**
  String get backgroundWorkTikTokTitle;

  /// No description provided for @backgroundWorkSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Keeps going while you use other apps'**
  String get backgroundWorkSubtitle;

  /// No description provided for @backgroundWorkHintAlways.
  ///
  /// In en, this message translates to:
  /// **'Keeps going while you use other apps.'**
  String get backgroundWorkHintAlways;

  /// No description provided for @backgroundWorkHintUnlocked.
  ///
  /// In en, this message translates to:
  /// **'Keeps going while you use other apps.\nLocking the screen may pause it.'**
  String get backgroundWorkHintUnlocked;

  /// No description provided for @backgroundWorkHintInApp.
  ///
  /// In en, this message translates to:
  /// **'Using other apps or locking the screen may pause it.'**
  String get backgroundWorkHintInApp;

  /// No description provided for @backgroundWorkPausedTitle.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get backgroundWorkPausedTitle;

  /// No description provided for @backgroundWorkPausedSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Open the app to continue'**
  String get backgroundWorkPausedSubtitle;

  /// No description provided for @textBatchLayoutApplied.
  ///
  /// In en, this message translates to:
  /// **'Applied the same position, size and style to {count} texts'**
  String textBatchLayoutApplied(int count);

  /// No description provided for @autoCut.
  ///
  /// In en, this message translates to:
  /// **'Auto cut'**
  String get autoCut;

  /// No description provided for @autoCutHint.
  ///
  /// In en, this message translates to:
  /// **'Pick clips and get a finished video'**
  String get autoCutHint;

  /// No description provided for @autoCutThemeTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose a theme'**
  String get autoCutThemeTitle;

  /// No description provided for @autoCutEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get autoCutEdit;

  /// No description provided for @autoCutMaking.
  ///
  /// In en, this message translates to:
  /// **'Picking the best scenes'**
  String get autoCutMaking;

  /// No description provided for @autoCutAgain.
  ///
  /// In en, this message translates to:
  /// **'Make again'**
  String get autoCutAgain;

  /// No description provided for @autoCutChangeVideo.
  ///
  /// In en, this message translates to:
  /// **'Change video'**
  String get autoCutChangeVideo;

  /// No description provided for @projectSave.
  ///
  /// In en, this message translates to:
  /// **'Save project'**
  String get projectSave;

  /// No description provided for @projectSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved. You can open it from Home.'**
  String get projectSaved;

  /// No description provided for @projectUnsavedTitle.
  ///
  /// In en, this message translates to:
  /// **'Save this project?'**
  String get projectUnsavedTitle;

  /// No description provided for @projectSaveAndExit.
  ///
  /// In en, this message translates to:
  /// **'Save and exit'**
  String get projectSaveAndExit;

  /// No description provided for @projectUnsavedExit.
  ///
  /// In en, this message translates to:
  /// **'If you leave without saving, it will be gone.'**
  String get projectUnsavedExit;

  /// No description provided for @autoCutPlay.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get autoCutPlay;

  /// No description provided for @autoCutPause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get autoCutPause;

  /// No description provided for @autoCutNoMusic.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t get music, so this one was made without it.'**
  String get autoCutNoMusic;

  /// No description provided for @autoCutNoFootage.
  ///
  /// In en, this message translates to:
  /// **'These videos are too short. Pick videos of at least 1 second.'**
  String get autoCutNoFootage;

  /// No description provided for @autoCutFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t make it. Please try once more.'**
  String get autoCutFailed;

  /// No description provided for @autoCutAi.
  ///
  /// In en, this message translates to:
  /// **'AI pick'**
  String get autoCutAi;

  /// No description provided for @autoCutAiFree.
  ///
  /// In en, this message translates to:
  /// **'Free'**
  String get autoCutAiFree;

  /// No description provided for @autoCutAiHint.
  ///
  /// In en, this message translates to:
  /// **'AI watches your clips, then picks the best moments, a matching style, a title and short lines. Your current video stays, so you can always go back.'**
  String get autoCutAiHint;

  /// No description provided for @autoCutAiMaking.
  ///
  /// In en, this message translates to:
  /// **'AI is watching your clips'**
  String get autoCutAiMaking;

  /// No description provided for @autoCutAiWatchAd.
  ///
  /// In en, this message translates to:
  /// **'Watch an ad while AI works'**
  String get autoCutAiWatchAd;

  /// No description provided for @autoCutAiSubscribeToUse.
  ///
  /// In en, this message translates to:
  /// **'Subscribe to use AI auto cut'**
  String get autoCutAiSubscribeToUse;

  /// No description provided for @autoCutAiSubscribersOnly.
  ///
  /// In en, this message translates to:
  /// **'AI auto cut is for subscribers. You get credits every month.'**
  String get autoCutAiSubscribersOnly;

  /// No description provided for @autoCutAiFailed.
  ///
  /// In en, this message translates to:
  /// **'AI couldn\'t make a video this time. Please try again.'**
  String get autoCutAiFailed;

  /// No description provided for @autoCutAiFailedSaved.
  ///
  /// In en, this message translates to:
  /// **'AI couldn\'t make a video this time. Your next try needs no ad.'**
  String get autoCutAiFailedSaved;

  /// No description provided for @autoCutAiOffline.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach the AI. Check your connection and try again.'**
  String get autoCutAiOffline;

  /// No description provided for @autoCutAiAdNotFinished.
  ///
  /// In en, this message translates to:
  /// **'Watch the ad to the end to get the AI video.'**
  String get autoCutAiAdNotFinished;

  /// No description provided for @autoCutAiFreeUsed.
  ///
  /// In en, this message translates to:
  /// **'The free AI auto cut was already used on this phone. Tap again to make one another way.'**
  String get autoCutAiFreeUsed;

  /// No description provided for @allInOne.
  ///
  /// In en, this message translates to:
  /// **'AI Magic Edit'**
  String get allInOne;

  /// No description provided for @allInOneHint.
  ///
  /// In en, this message translates to:
  /// **'Just pick videos and photos, AI makes the finished video'**
  String get allInOneHint;

  /// No description provided for @allInOneIntro.
  ///
  /// In en, this message translates to:
  /// **'You can change anything afterwards.'**
  String get allInOneIntro;

  /// No description provided for @allInOneEditorIntro.
  ///
  /// In en, this message translates to:
  /// **'Texts and music you added stay, and one undo brings everything back.'**
  String get allInOneEditorIntro;

  /// No description provided for @allInOneHeadline.
  ///
  /// In en, this message translates to:
  /// **'Scenes, title, captions and music, done by AI'**
  String get allInOneHeadline;

  /// No description provided for @allInOneRatioVerticalNote.
  ///
  /// In en, this message translates to:
  /// **'Shorts · 9:16'**
  String get allInOneRatioVerticalNote;

  /// No description provided for @allInOneRatioOriginalNote.
  ///
  /// In en, this message translates to:
  /// **'As filmed'**
  String get allInOneRatioOriginalNote;

  /// No description provided for @allInOneRatioProjectNote.
  ///
  /// In en, this message translates to:
  /// **'As it is now'**
  String get allInOneRatioProjectNote;

  /// No description provided for @allInOneVoiceFemale.
  ///
  /// In en, this message translates to:
  /// **'Female voice'**
  String get allInOneVoiceFemale;

  /// No description provided for @allInOneVoiceMale.
  ///
  /// In en, this message translates to:
  /// **'Male voice'**
  String get allInOneVoiceMale;

  /// No description provided for @allInOneOnCaptions.
  ///
  /// In en, this message translates to:
  /// **'Captions'**
  String get allInOneOnCaptions;

  /// No description provided for @allInOneOnMusic.
  ///
  /// In en, this message translates to:
  /// **'Music'**
  String get allInOneOnMusic;

  /// No description provided for @allInOneOnClosing.
  ///
  /// In en, this message translates to:
  /// **'Closing'**
  String get allInOneOnClosing;

  /// No description provided for @allInOneUseCredits.
  ///
  /// In en, this message translates to:
  /// **'Make it with {cost} credits'**
  String allInOneUseCredits(int cost);

  /// No description provided for @allInOneCreditsLeft.
  ///
  /// In en, this message translates to:
  /// **'You have {balance}'**
  String allInOneCreditsLeft(int balance);

  /// No description provided for @allInOneAdPerDay.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Once a day} other{{count} times a day}}'**
  String allInOneAdPerDay(int count);

  /// No description provided for @allInOneStepLooking.
  ///
  /// In en, this message translates to:
  /// **'Look through the video'**
  String get allInOneStepLooking;

  /// No description provided for @allInOneStepListening.
  ///
  /// In en, this message translates to:
  /// **'Listen for speech'**
  String get allInOneStepListening;

  /// No description provided for @allInOneStepPlanning.
  ///
  /// In en, this message translates to:
  /// **'Plan scenes and captions'**
  String get allInOneStepPlanning;

  /// No description provided for @allInOneStepSpeaking.
  ///
  /// In en, this message translates to:
  /// **'Make the narration'**
  String get allInOneStepSpeaking;

  /// No description provided for @allInOneStepFinishing.
  ///
  /// In en, this message translates to:
  /// **'Finish up'**
  String get allInOneStepFinishing;

  /// No description provided for @allInOneLengthNote.
  ///
  /// In en, this message translates to:
  /// **'If you give no length, it stays under 3 minutes.'**
  String get allInOneLengthNote;

  /// No description provided for @allInOneRatioVertical.
  ///
  /// In en, this message translates to:
  /// **'Vertical'**
  String get allInOneRatioVertical;

  /// No description provided for @allInOneRatioOriginal.
  ///
  /// In en, this message translates to:
  /// **'Original'**
  String get allInOneRatioOriginal;

  /// No description provided for @allInOneDetails.
  ///
  /// In en, this message translates to:
  /// **'More settings'**
  String get allInOneDetails;

  /// No description provided for @allInOneWishHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. 30 seconds, upbeat, focus on the dog'**
  String get allInOneWishHint;

  /// No description provided for @allInOneTitleSection.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get allInOneTitleSection;

  /// No description provided for @allInOneTitleStays.
  ///
  /// In en, this message translates to:
  /// **'Keep on top'**
  String get allInOneTitleStays;

  /// No description provided for @allInOneTitleStart.
  ///
  /// In en, this message translates to:
  /// **'First 5 seconds only'**
  String get allInOneTitleStart;

  /// No description provided for @allInOneCaptionPlace.
  ///
  /// In en, this message translates to:
  /// **'Caption position'**
  String get allInOneCaptionPlace;

  /// No description provided for @allInOnePlaceTop.
  ///
  /// In en, this message translates to:
  /// **'Top'**
  String get allInOnePlaceTop;

  /// No description provided for @allInOnePlaceCenter.
  ///
  /// In en, this message translates to:
  /// **'Middle'**
  String get allInOnePlaceCenter;

  /// No description provided for @allInOnePlaceBottom.
  ///
  /// In en, this message translates to:
  /// **'Bottom'**
  String get allInOnePlaceBottom;

  /// No description provided for @allInOneAdd.
  ///
  /// In en, this message translates to:
  /// **'What to add'**
  String get allInOneAdd;

  /// No description provided for @allInOneNarration.
  ///
  /// In en, this message translates to:
  /// **'AI narration'**
  String get allInOneNarration;

  /// No description provided for @allInOneNarrationBody.
  ///
  /// In en, this message translates to:
  /// **'Reads only where nobody is speaking'**
  String get allInOneNarrationBody;

  /// No description provided for @allInOneSoundWords.
  ///
  /// In en, this message translates to:
  /// **'Sound words'**
  String get allInOneSoundWords;

  /// No description provided for @allInOneSoundWordsBody.
  ///
  /// In en, this message translates to:
  /// **'Words like “splash” or “thump” pop up beside the scene'**
  String get allInOneSoundWordsBody;

  /// No description provided for @allInOneSpeechBody.
  ///
  /// In en, this message translates to:
  /// **'Shows what people say as captions'**
  String get allInOneSpeechBody;

  /// No description provided for @allInOneMusic.
  ///
  /// In en, this message translates to:
  /// **'Matching music'**
  String get allInOneMusic;

  /// No description provided for @allInOneClosing.
  ///
  /// In en, this message translates to:
  /// **'Closing words'**
  String get allInOneClosing;

  /// No description provided for @allInOneClosingBody.
  ///
  /// In en, this message translates to:
  /// **'Ends on a background with a closing line while the music fades out'**
  String get allInOneClosingBody;

  /// No description provided for @allInOneLongNote.
  ///
  /// In en, this message translates to:
  /// **'For videos over {length}, AI looks through all of it first and uses the best parts.'**
  String allInOneLongNote(String length);

  /// No description provided for @allInOneTooLong.
  ///
  /// In en, this message translates to:
  /// **'Your clips add up to more than {length}. Shorten them and try again.'**
  String allInOneTooLong(String length);

  /// No description provided for @allInOneFirstFree.
  ///
  /// In en, this message translates to:
  /// **'Make it for free'**
  String get allInOneFirstFree;

  /// No description provided for @allInOneFirstFreeNote.
  ///
  /// In en, this message translates to:
  /// **'Your first AI Magic Edit is free.'**
  String get allInOneFirstFreeNote;

  /// No description provided for @allInOneRetryFree.
  ///
  /// In en, this message translates to:
  /// **'Make it again for free'**
  String get allInOneRetryFree;

  /// No description provided for @allInOneRetryFreeNote.
  ///
  /// In en, this message translates to:
  /// **'The last one was not finished, so this one is free.'**
  String get allInOneRetryFreeNote;

  /// No description provided for @allInOneSubscribeToUse.
  ///
  /// In en, this message translates to:
  /// **'Subscribe to use AI Magic Edit'**
  String get allInOneSubscribeToUse;

  /// No description provided for @allInOneSubscribersOnly.
  ///
  /// In en, this message translates to:
  /// **'AI Magic Edit is for subscribers. Your plan includes monthly credits.'**
  String get allInOneSubscribersOnly;

  /// No description provided for @allInOneLooking.
  ///
  /// In en, this message translates to:
  /// **'Looking through your video'**
  String get allInOneLooking;

  /// No description provided for @allInOneListening.
  ///
  /// In en, this message translates to:
  /// **'Listening for speech'**
  String get allInOneListening;

  /// No description provided for @allInOnePlanning.
  ///
  /// In en, this message translates to:
  /// **'AI is putting the video together'**
  String get allInOnePlanning;

  /// No description provided for @allInOneSpeaking.
  ///
  /// In en, this message translates to:
  /// **'Making the narration'**
  String get allInOneSpeaking;

  /// No description provided for @allInOneFinishing.
  ///
  /// In en, this message translates to:
  /// **'Finishing up'**
  String get allInOneFinishing;

  /// No description provided for @allInOneDoneTitle.
  ///
  /// In en, this message translates to:
  /// **'Your video is ready'**
  String get allInOneDoneTitle;

  /// No description provided for @allInOneDoneUnderstood.
  ///
  /// In en, this message translates to:
  /// **'Got it'**
  String get allInOneDoneUnderstood;

  /// No description provided for @allInOneDonePlay.
  ///
  /// In en, this message translates to:
  /// **'Watch video'**
  String get allInOneDonePlay;

  /// No description provided for @allInOneDone.
  ///
  /// In en, this message translates to:
  /// **'AI can be wrong, so please check the captions.'**
  String get allInOneDone;

  /// No description provided for @allInOneMoveCaptions.
  ///
  /// In en, this message translates to:
  /// **'To move all captions, open ‘{page}’ next to the captions on the timeline and tap ‘{button}’.'**
  String allInOneMoveCaptions(String page, String button);

  /// No description provided for @allInOneNoMusic.
  ///
  /// In en, this message translates to:
  /// **'The music could not be loaded.'**
  String get allInOneNoMusic;

  /// No description provided for @allInOneNoVoice.
  ///
  /// In en, this message translates to:
  /// **'The narration could not be made.'**
  String get allInOneNoVoice;

  /// No description provided for @allInOneNoSpeech.
  ///
  /// In en, this message translates to:
  /// **'The speech could not be made out, so it has no speech captions or narration.'**
  String get allInOneNoSpeech;

  /// No description provided for @allInOneFailed.
  ///
  /// In en, this message translates to:
  /// **'AI could not finish the video. Please try again.'**
  String get allInOneFailed;

  /// No description provided for @allInOneFailedSaved.
  ///
  /// In en, this message translates to:
  /// **'The video could not be finished. Your next one is free.'**
  String get allInOneFailedSaved;

  /// No description provided for @allInOneOffline.
  ///
  /// In en, this message translates to:
  /// **'Could not reach the AI. Check your network and try again.'**
  String get allInOneOffline;

  /// No description provided for @allInOneWatchAd.
  ///
  /// In en, this message translates to:
  /// **'Watch an ad to make it'**
  String get allInOneWatchAd;

  /// No description provided for @allInOneWithAd.
  ///
  /// In en, this message translates to:
  /// **'Watch an ad'**
  String get allInOneWithAd;

  /// No description provided for @allInOneAdNote.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{You can make one video a day with an ad.} other{You can make {count} videos a day with ads.}} It plays while the AI works.'**
  String allInOneAdNote(int count);

  /// No description provided for @allInOneAdUsed.
  ///
  /// In en, this message translates to:
  /// **'You’ve used today’s ad. You can use one again tomorrow.'**
  String get allInOneAdUsed;

  /// No description provided for @allInOneAdNotFinished.
  ///
  /// In en, this message translates to:
  /// **'Watch the ad to the end to make the video.'**
  String get allInOneAdNotFinished;

  /// No description provided for @allInOneFreeUsed.
  ///
  /// In en, this message translates to:
  /// **'The free AI Magic Edit was already used on this phone.'**
  String get allInOneFreeUsed;

  /// No description provided for @editorToolEffect.
  ///
  /// In en, this message translates to:
  /// **'Effects'**
  String get editorToolEffect;

  /// No description provided for @beatEffects.
  ///
  /// In en, this message translates to:
  /// **'Beat effects'**
  String get beatEffects;

  /// No description provided for @effectTabLooks.
  ///
  /// In en, this message translates to:
  /// **'Colors'**
  String get effectTabLooks;

  /// No description provided for @effectNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get effectNone;

  /// No description provided for @autoCutSeconds.
  ///
  /// In en, this message translates to:
  /// **'{seconds}s'**
  String autoCutSeconds(int seconds);

  /// No description provided for @autoCutAboutSeconds.
  ///
  /// In en, this message translates to:
  /// **'~{seconds}s'**
  String autoCutAboutSeconds(int seconds);

  /// No description provided for @homeCutVideo.
  ///
  /// In en, this message translates to:
  /// **'Cut media'**
  String get homeCutVideo;

  /// No description provided for @homeCutVideoHint.
  ///
  /// In en, this message translates to:
  /// **'Trim, split, get audio'**
  String get homeCutVideoHint;

  /// No description provided for @videoCutAdd.
  ///
  /// In en, this message translates to:
  /// **'Add video'**
  String get videoCutAdd;

  /// No description provided for @videoCutExample.
  ///
  /// In en, this message translates to:
  /// **'Example'**
  String get videoCutExample;

  /// No description provided for @videoCutExampleResult.
  ///
  /// In en, this message translates to:
  /// **'What gets saved'**
  String get videoCutExampleResult;

  /// No description provided for @videoCutSave.
  ///
  /// In en, this message translates to:
  /// **'Save video'**
  String get videoCutSave;

  /// No description provided for @videoCutSound.
  ///
  /// In en, this message translates to:
  /// **'Extract audio'**
  String get videoCutSound;

  /// No description provided for @videoCutStart.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get videoCutStart;

  /// No description provided for @videoCutEnd.
  ///
  /// In en, this message translates to:
  /// **'End'**
  String get videoCutEnd;

  /// No description provided for @videoCutEarlier.
  ///
  /// In en, this message translates to:
  /// **'0.1 seconds earlier'**
  String get videoCutEarlier;

  /// No description provided for @videoCutLater.
  ///
  /// In en, this message translates to:
  /// **'0.1 seconds later'**
  String get videoCutLater;

  /// No description provided for @videoCutVideoBusy.
  ///
  /// In en, this message translates to:
  /// **'Saving the video'**
  String get videoCutVideoBusy;

  /// No description provided for @videoCutSoundBusy.
  ///
  /// In en, this message translates to:
  /// **'Extracting the audio'**
  String get videoCutSoundBusy;

  /// No description provided for @videoCutSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved to your album. You can cut another part.'**
  String get videoCutSaved;

  /// No description provided for @videoCutSoundSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved to the Music folder.'**
  String get videoCutSoundSaved;

  /// No description provided for @videoCutNoSound.
  ///
  /// In en, this message translates to:
  /// **'This video has no sound.'**
  String get videoCutNoSound;

  /// No description provided for @videoCutFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save. Please try again.'**
  String get videoCutFailed;

  /// No description provided for @editorToolFrame.
  ///
  /// In en, this message translates to:
  /// **'Crop'**
  String get editorToolFrame;

  /// No description provided for @clipFrameTurn.
  ///
  /// In en, this message translates to:
  /// **'Rotate 90°'**
  String get clipFrameTurn;

  /// No description provided for @clipFrameFree.
  ///
  /// In en, this message translates to:
  /// **'Free'**
  String get clipFrameFree;

  /// No description provided for @clipFrameReset.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get clipFrameReset;

  /// No description provided for @videoCutKeep.
  ///
  /// In en, this message translates to:
  /// **'Keep'**
  String get videoCutKeep;

  /// No description provided for @videoCutRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get videoCutRemove;

  /// No description provided for @videoCutSplit.
  ///
  /// In en, this message translates to:
  /// **'Split'**
  String get videoCutSplit;

  /// No description provided for @videoCutKeepHint.
  ///
  /// In en, this message translates to:
  /// **'Keeps only the selected part.'**
  String get videoCutKeepHint;

  /// No description provided for @videoCutRemoveHint.
  ///
  /// In en, this message translates to:
  /// **'Removes the selected part and joins the rest.'**
  String get videoCutRemoveHint;

  /// No description provided for @videoCutSplitHint.
  ///
  /// In en, this message translates to:
  /// **'Splits the video into separate files.'**
  String get videoCutSplitHint;

  /// No description provided for @videoCutSplitHere.
  ///
  /// In en, this message translates to:
  /// **'Split here'**
  String get videoCutSplitHere;

  /// No description provided for @videoCutSplitEvery.
  ///
  /// In en, this message translates to:
  /// **'Split every {seconds}s'**
  String videoCutSplitEvery(int seconds);

  /// No description provided for @videoCutSplitShorter.
  ///
  /// In en, this message translates to:
  /// **'Shorter interval'**
  String get videoCutSplitShorter;

  /// No description provided for @videoCutSplitLonger.
  ///
  /// In en, this message translates to:
  /// **'Longer interval'**
  String get videoCutSplitLonger;

  /// No description provided for @videoCutSplitClear.
  ///
  /// In en, this message translates to:
  /// **'Clear all'**
  String get videoCutSplitClear;

  /// No description provided for @videoCutSaveParts.
  ///
  /// In en, this message translates to:
  /// **'Save {count} videos'**
  String videoCutSaveParts(int count);

  /// No description provided for @videoCutPartBusy.
  ///
  /// In en, this message translates to:
  /// **'Saving video {index} of {count}'**
  String videoCutPartBusy(int index, int count);

  /// No description provided for @videoCutPartsSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved {count} videos to your album.'**
  String videoCutPartsSaved(int count);

  /// No description provided for @videoCutPartsSavedFiles.
  ///
  /// In en, this message translates to:
  /// **'Saved {count} videos to the folder.'**
  String videoCutPartsSavedFiles(int count);

  /// No description provided for @videoCutPartsStopped.
  ///
  /// In en, this message translates to:
  /// **'Saved {count} of {total} videos.'**
  String videoCutPartsStopped(int count, int total);

  /// No description provided for @sceneDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'{what, select, captions{Delete this scene’s captions too?} captionsVoice{Delete this scene’s captions and voice too?} texts{Delete this scene’s texts too?} textsVoice{Delete this scene’s texts and voice too?} voice{Delete this scene’s voice too?} other{Delete this scene’s texts and voice too?}}'**
  String sceneDeleteTitle(String what);

  /// No description provided for @sceneDeleteAll.
  ///
  /// In en, this message translates to:
  /// **'{what, select, captions{Delete captions too} captionsVoice{Delete captions and voice too} texts{Delete texts too} textsVoice{Delete texts and voice too} voice{Delete voice too} other{Delete texts and voice too}}'**
  String sceneDeleteAll(String what);

  /// No description provided for @sceneDeleteVideo.
  ///
  /// In en, this message translates to:
  /// **'Delete video only'**
  String get sceneDeleteVideo;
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
      <String>['en', 'ja', 'ko', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'ja':
      return AppLocalizationsJa();
    case 'ko':
      return AppLocalizationsKo();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
