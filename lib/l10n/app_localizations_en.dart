// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'EasyCut';

  @override
  String get pickFromGallery => 'Choose from gallery';

  @override
  String get addTimelineMedia => 'Add video or photo';

  @override
  String get galleryPickerTitle => 'Gallery';

  @override
  String get galleryPickerHint =>
      'Tap to select. Use the top-right icon to enlarge.';

  @override
  String get galleryBackgroundsHint => 'Tap to select.';

  @override
  String get galleryPurposeCaptions =>
      'Pick a video and AI writes the captions';

  @override
  String get galleryPurposeAllInOne =>
      'Just pick videos and AI finishes the edit';

  @override
  String get galleryPurposeFirstFree => 'First one free';

  @override
  String get galleryKindVideos => 'Videos';

  @override
  String get galleryKindPhotos => 'Photos';

  @override
  String get galleryKindLivePhotos => 'Live Photos';

  @override
  String get galleryEmptyVideos => 'No videos here.';

  @override
  String get galleryEmptyPhotos => 'No photos here.';

  @override
  String get galleryEmptyLivePhotos => 'No Live Photos here.';

  @override
  String get galleryAlbumRecents => 'Recents';

  @override
  String get galleryAlbumRecentlySaved => 'Recently Saved';

  @override
  String get galleryAlbumFavorites => 'Favorites';

  @override
  String get galleryAlbumSelfies => 'Selfies';

  @override
  String get galleryAlbumPortrait => 'Portrait';

  @override
  String get galleryAlbumScreenshots => 'Screenshots';

  @override
  String get galleryAlbumScreenRecordings => 'Screen Recordings';

  @override
  String get galleryAlbumPanoramas => 'Panoramas';

  @override
  String get galleryAlbumTimelapse => 'Time-lapse';

  @override
  String get galleryAlbumSlomo => 'Slo-mo';

  @override
  String get galleryAlbumCinematic => 'Cinematic';

  @override
  String get galleryAlbumBursts => 'Bursts';

  @override
  String get galleryAlbumLongExposure => 'Long Exposure';

  @override
  String get galleryAlbumAnimated => 'Animated';

  @override
  String get galleryAlbumSpatial => 'Spatial';

  @override
  String gallerySelectedCount(int count) {
    return '$count selected';
  }

  @override
  String get galleryAddSelected => 'Add';

  @override
  String galleryAddSelectedCount(int count) {
    return 'Add ($count)';
  }

  @override
  String get gallerySelect => 'Select';

  @override
  String get galleryDeselect => 'Deselect';

  @override
  String get gallerySelectToggle => 'Toggle selection';

  @override
  String get galleryPreviewOpen => 'Preview';

  @override
  String get galleryPhotoPreview => 'Photo';

  @override
  String get galleryVideoPreview => 'Video';

  @override
  String get galleryBackToGrid => 'Back';

  @override
  String get galleryManageAccess => 'Add media';

  @override
  String get galleryRetry => 'Retry';

  @override
  String get galleryPickWithoutAccess => 'Choose in photo picker';

  @override
  String get galleryPickWithoutAccessHint =>
      'Works without access. Only the items you choose are shared with the app.';

  @override
  String get galleryTabGallery => 'Gallery';

  @override
  String get galleryTabBackgrounds => 'Backgrounds';

  @override
  String get galleryBackgroundsEmpty => 'No background templates.';

  @override
  String galleryBackgroundsLoadFailed(String error) {
    return 'Could not load backgrounds: $error';
  }

  @override
  String get pickFromFiles => 'Choose video file';

  @override
  String get recordVideo => 'Record video';

  @override
  String get youtubeSignIn => 'Sign in with YouTube';

  @override
  String get youtubeSignedIn => 'YouTube connected';

  @override
  String get youtubeSignOut => 'Sign out';

  @override
  String get editorTitle => 'Edit';

  @override
  String get addText => 'Add text';

  @override
  String get addSticker => 'Add sticker';

  @override
  String get stickerSearchHint => 'Search Giphy stickers';

  @override
  String get stickerPoweredByGiphy => 'Powered by GIPHY';

  @override
  String get stickerApiKeyMissing => 'Giphy API key is not configured.';

  @override
  String get stickerLoadFailed => 'Could not load stickers.';

  @override
  String get stickerDownloadFailed => 'Could not download this sticker.';

  @override
  String get stickerEmpty => 'No stickers found.';

  @override
  String get addTemplateText => 'Add template text';

  @override
  String get rotateVideo => 'Rotate video';

  @override
  String get export => 'Export';

  @override
  String get uploadShorts => 'Upload to YouTube';

  @override
  String get uploadShortsAndTikTok => 'Upload to YouTube & TikTok';

  @override
  String get crossPostAlsoTikTok => 'Also post to TikTok';

  @override
  String get crossPostAlsoYouTube => 'Also upload to YouTube';

  @override
  String get shareTileWithTikTok => 'Can post with TikTok';

  @override
  String get shareTileWithYouTube => 'Can post with YouTube';

  @override
  String get crossPostTikTokOk => 'Also posted to TikTok';

  @override
  String get crossPostTikTokOkPrivate =>
      'Also posted to TikTok as Only me (app pending TikTok review)';

  @override
  String get crossPostYouTubeOk => 'Also uploaded to YouTube';

  @override
  String crossPostTikTokFailed(String message) {
    return 'YouTube uploaded, but TikTok failed: $message';
  }

  @override
  String crossPostYouTubeFailed(String message) {
    return 'TikTok posted, but YouTube failed: $message';
  }

  @override
  String get saveToGallery => 'Save to gallery';

  @override
  String get saveToAlbum => 'Save to album';

  @override
  String get cancel => 'Cancel';

  @override
  String get videoNotSelected => 'No video selected.';

  @override
  String videoPickError(String message) {
    return 'Could not open video: $message';
  }

  @override
  String get videoPickEmpty =>
      'Could not open this video. It may still be in iCloud — download it in Photos, then try again.';

  @override
  String get permissionPhotosDenied =>
      'Photo library access is off. Enable it in Settings.';

  @override
  String get permissionCameraDenied =>
      'Camera access is off. Enable it in Settings.';

  @override
  String get openSettings => 'Settings';

  @override
  String get comingSoon => 'Coming soon';

  @override
  String get youtubeUploadNeedsSignIn =>
      'Sign in with YouTube before uploading. Sign-in is not connected yet, so the upload was not started.';

  @override
  String get trimStart => 'Trim start';

  @override
  String get trimEnd => 'Trim end';

  @override
  String get textOverlayHint => 'Tap to enter text';

  @override
  String get uploadTitleHint => 'Video title';

  @override
  String get uploadDescriptionHint => 'Description (optional)';

  @override
  String get privacyPublic => 'Public';

  @override
  String get privacyUnlisted => 'Unlisted';

  @override
  String get privacyPrivate => 'Private';

  @override
  String get videoLoadError => 'Could not load video.';

  @override
  String get editText => 'Edit text';

  @override
  String get deleteText => 'Delete';

  @override
  String get deleteTextConfirm => 'Delete this text?';

  @override
  String get fontSize => 'Size';

  @override
  String get textColor => 'Color';

  @override
  String get textStyle => 'Style';

  @override
  String get textStyleCycle => 'Cycle text style';

  @override
  String get textTemplates => 'Word Art';

  @override
  String get textTemplatePacks => 'Packs';

  @override
  String get textStudioTabTemplates => 'Text';

  @override
  String get textStudioTabTextTemplates => 'Text templates';

  @override
  String get textStudioTabFonts => 'Fonts';

  @override
  String get textStudioTabStyle => 'Style';

  @override
  String get textStudioTabEffects => 'Edit effects';

  @override
  String get textStudioTabAnimation => 'Animation';

  @override
  String get textStudioTabBubbles => 'Bubbles';

  @override
  String get textStudioDefault => 'Default';

  @override
  String get textPackSection => 'Text template server';

  @override
  String get textPackUrlLabel => 'Pack base URL';

  @override
  String get textPackUrlBody =>
      'Vercel URL for Word Art packs (catalog.json + Lottie). Leave empty to use bundled packs only.';

  @override
  String get textPackUrlSaved => 'Pack server updated.';

  @override
  String get textPackUrlSavePartial =>
      'Saved, but remote catalog could not be reached. Bundled packs still work.';

  @override
  String get timelineClip => 'Clip';

  @override
  String get timelineText => 'Text tracks';

  @override
  String get selectedText => 'Selected text';

  @override
  String get noTextSelected => 'Tap a text bar to edit timing';

  @override
  String durationTotal(String duration) {
    return 'Total $duration';
  }

  @override
  String trimmedDuration(String duration) {
    return 'Clip $duration';
  }

  @override
  String get save => 'Save';

  @override
  String get exporting => 'Exporting video…';

  @override
  String exportMinutesLeft(int minutes) {
    return 'About $minutes min left';
  }

  @override
  String get exportUnderMinuteLeft => 'Less than a minute left';

  @override
  String get convertingVideo => 'Converting video…';

  @override
  String get loadFailedOffline =>
      'Could not load. Check your connection and try again.';

  @override
  String get openingVideo => 'Opening video…';

  @override
  String get exportSuccess => 'Saved to your library.';

  @override
  String get exportFailed => 'Export failed.';

  @override
  String exportFailedWithMessage(String message) {
    return 'Export failed: $message';
  }

  @override
  String get saveCancelled => 'Save cancelled.';

  @override
  String get hideTimeline => 'Hide timeline';

  @override
  String get showTimeline => 'Show timeline';

  @override
  String get resumeEditing => 'Continue editing';

  @override
  String resumeEditingSubtitle(int count, String updated) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count text layers · updated $updated',
      zero: 'No text layers · updated $updated',
    );
    return '$_temp0';
  }

  @override
  String get draftBadge => 'Draft';

  @override
  String get startNewClip => 'Make another';

  @override
  String get exportShareHint =>
      'Share it, then come back to make the next one.';

  @override
  String get pushDraftTitle => 'Finish your clip';

  @override
  String get pushDraftBody24 =>
      'Your edit is still waiting. Open EasyCut to pick up where you left off.';

  @override
  String get pushDraftBody72 =>
      'Still unfinished — open it and export in a few taps.';

  @override
  String get pushShareTitle => 'Ready to post?';

  @override
  String get pushShareBody =>
      'Your export is saved. Share it to YouTube, Instagram, or TikTok.';

  @override
  String get pushCatalogTitle => 'New editing tools';

  @override
  String get pushCatalogBody =>
      'Fresh transitions and text styles just landed. Try them on your next clip.';

  @override
  String get projectsSection => 'Projects';

  @override
  String get projectsEdit => 'Edit';

  @override
  String get projectsDone => 'Done';

  @override
  String get deleteSelected => 'Delete';

  @override
  String get noProjectsYet => 'No projects yet. Choose a video above to start.';

  @override
  String projectListSubtitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count text layers',
      zero: 'No text layers',
    );
    return '$_temp0';
  }

  @override
  String get deleteProject => 'Delete project';

  @override
  String get deleteProjectConfirm =>
      'Delete this project? This cannot be undone.';

  @override
  String deleteProjectsConfirm(int count) {
    return 'Delete $count projects? This cannot be undone.';
  }

  @override
  String get projectNotFound => 'Saved project could not be found.';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsNotificationsSection => 'Notifications';

  @override
  String get settingsNotificationsMasterTitle => 'Allow notifications';

  @override
  String get settingsNotificationsMasterBody =>
      'Reminders from EasyCut. Turn off to stop all of them.';

  @override
  String get settingsNotificationsDraftTitle => 'Unfinished drafts';

  @override
  String get settingsNotificationsDraftBody =>
      'Remind you to finish a clip you left mid-edit.';

  @override
  String get settingsNotificationsShareTitle => 'Share reminders';

  @override
  String get settingsNotificationsShareBody =>
      'Nudge you to post after you export a video.';

  @override
  String get settingsNotificationsCatalogTitle => 'New content';

  @override
  String get settingsNotificationsCatalogBody =>
      'Let you know when new transitions or text styles arrive.';

  @override
  String get noticesTitle => 'Announcements';

  @override
  String get noticesNewTooltip => 'New announcements';

  @override
  String get noticesEmpty => 'No news yet.';

  @override
  String get noticesFailed =>
      'Couldn\'t load the news. Check your connection and try again.';

  @override
  String get settingsNotificationsNoticeTitle => 'Announcements';

  @override
  String get settingsNotificationsNoticeBody =>
      'News about improvements and fixed problems.';

  @override
  String get notificationPrefSheetTitle => 'Get notifications?';

  @override
  String get notificationPrefSheetBody =>
      'We’ll remind you about unfinished videos and share what’s new. Choose which ones in Settings.';

  @override
  String get notificationPrefSheetAllow => 'Allow notifications';

  @override
  String get notificationPrefSheetLater => 'Not now';

  @override
  String get exportQualitySection => 'Export quality';

  @override
  String get exportQualityRecommendedTitle => 'High quality';

  @override
  String get exportQualityRecommendedBody =>
      'Sharp picture · Moderate file size';

  @override
  String get exportQualityRecommendedBadge => 'Recommended';

  @override
  String get exportQualityHighTitle => 'Best quality';

  @override
  String get exportQualityHighBody => 'Smooth motion · Large file';

  @override
  String get exportQualitySmallerTitle => 'Standard';

  @override
  String get exportQualitySmallerBody => 'Fast export · Small file';

  @override
  String get addMusic => 'Add music';

  @override
  String get recordVoice => 'Record';

  @override
  String get startVoiceRecording => 'Start recording';

  @override
  String get stopVoiceRecording => 'Stop';

  @override
  String get voiceRecordingTitle => 'Recording';

  @override
  String get voiceRecordPermissionDenied =>
      'Microphone permission is required to record.';

  @override
  String get voiceRecordTooShort => 'Recording was too short.';

  @override
  String get voiceRecordFailed => 'Could not save the recording.';

  @override
  String get importMusicFile => 'Import audio file';

  @override
  String get searchMusicHint => 'Search royalty-free music';

  @override
  String get searchSfxHint => 'Search sound effects';

  @override
  String get musicTabMusic => 'Music';

  @override
  String get musicTabSfx => 'Sound effects';

  @override
  String get musicGenreAll => 'All';

  @override
  String get musicGenreTravel => 'Travel';

  @override
  String get musicGenreBeauty => 'Beauty';

  @override
  String get musicGenreFashion => 'Fashion';

  @override
  String get musicGenreHappy => 'Upbeat';

  @override
  String get musicGenreEnergetic => 'Energetic';

  @override
  String get musicGenreChill => 'Chill';

  @override
  String get musicGenreCinematic => 'Cinematic';

  @override
  String get musicGenreRomantic => 'Romantic';

  @override
  String get musicGenreSports => 'Sports';

  @override
  String get musicGenreNature => 'Nature';

  @override
  String get musicGenreCooking => 'Cooking';

  @override
  String get musicGenreCorporate => 'Corporate';

  @override
  String get musicGenreHipHop => 'Hip Hop';

  @override
  String get musicGenrePop => 'Pop';

  @override
  String get musicGenreKids => 'Kids';

  @override
  String get sfxGenreWhoosh => 'Whoosh';

  @override
  String get sfxGenreTransition => 'Transition';

  @override
  String get sfxGenreImpact => 'Impact';

  @override
  String get sfxGenreGlitch => 'Glitch';

  @override
  String get sfxGenreNotification => 'Notification';

  @override
  String get sfxGenreGame => 'Game';

  @override
  String get sfxGenreTech => 'Tech';

  @override
  String get sfxGenreUi => 'UI';

  @override
  String get musicCatalogAttribution =>
      'Free for commercial use. Attribution not required (Pixabay / Mixkit).';

  @override
  String get musicCatalogUnavailable =>
      'Could not load the music list. Try again later, or import your own file.';

  @override
  String get musicLocalOnlyHint =>
      'Import an MP3, M4A, or WAV file from your device.';

  @override
  String get musicNoResults => 'No tracks found.';

  @override
  String musicImportFailed(String message) {
    return 'Could not add music: $message';
  }

  @override
  String get useMusicTrack => 'Use';

  @override
  String get musicPreviewFailed => 'Could not preview this track.';

  @override
  String get removeMusic => 'Remove music';

  @override
  String get retry => 'Retry';

  @override
  String get musicCatalogSection => 'Music catalog';

  @override
  String get musicCatalogReady => 'Pixabay Music';

  @override
  String get musicCatalogBody =>
      'Free for commercial use. Attribution not required (Pixabay / Mixkit).';

  @override
  String get splitVideo => 'Split clip';

  @override
  String get transition => 'Transition';

  @override
  String get transitionSheetTitle => 'Transitions';

  @override
  String get transitionSheetSubtitle =>
      'Applied to the cut nearest the playhead.';

  @override
  String get transitionNone => 'None';

  @override
  String get transitionCatalogUnavailable => 'Could not load transitions.';

  @override
  String get transitionApplied => 'Transition applied.';

  @override
  String get transitionNeedsCuts => 'Split the clip first to add a transition.';

  @override
  String get transitionDuration => 'Duration';

  @override
  String get splitOutOfRange => 'Move the playhead inside the clip to split.';

  @override
  String get splitTooShort => 'Each part must be at least 1 second.';

  @override
  String get splitFailed => 'Could not split the clip.';

  @override
  String get onboardingSkip => 'Skip';

  @override
  String get onboardingNext => 'Next';

  @override
  String get onboardingDone => 'Got it';

  @override
  String get onboardingSplitTitle => 'Split at the playhead';

  @override
  String get onboardingSplitBody =>
      'Scrub to the moment you want, then tap Split to divide the clip.';

  @override
  String get onboardingTransitionTitle => 'Transitions live between clips';

  @override
  String get onboardingTransitionBody =>
      'After a split, tap the marker between clips on the timeline to add a transition.';

  @override
  String get onboardingTextTitle => 'Move text on the video';

  @override
  String get onboardingTextBody =>
      'Add text, then drag it on the preview. Pinch to resize — timing is edited on the timeline strip.';

  @override
  String get onboardingDockTitle => 'Pull the handle for a bigger preview';

  @override
  String get onboardingDockBody =>
      'Drag the bar between the video and timeline up or down to hide tools or make the preview full-screen.';

  @override
  String get onboardingReorderTitle => 'Long-press to rearrange';

  @override
  String get onboardingReorderBody =>
      'Hold a cut clip on the timeline, then drag to change its order in the video.';

  @override
  String get onboardingCutTransitionTitle => 'Try a transition';

  @override
  String get onboardingCutTransitionBody =>
      'Tap the transition button on the timeline to add an effect between your clips.';

  @override
  String get onboardingTextDeleteTitle => 'Delete';

  @override
  String get onboardingTextDeleteBody =>
      'The red ✕ removes this text from the video.';

  @override
  String get onboardingTextEditTitle => 'Edit style';

  @override
  String get onboardingTextEditBody =>
      'The pencil opens templates, colors, and effects for this text.';

  @override
  String get onboardingTextDuplicateTitle => 'Duplicate';

  @override
  String get onboardingTextDuplicateBody =>
      'Copies this text so you can place another one quickly.';

  @override
  String get onboardingTextResizeTitle => 'Resize & rotate';

  @override
  String get onboardingTextResizeBody =>
      'Drag the corner handle to scale and rotate the text.';

  @override
  String get onboardingTextStudioTextTitle => 'Text';

  @override
  String get onboardingTextStudioTextBody =>
      'Choose a plain look or a styled effect for your text.';

  @override
  String get onboardingTextStudioTemplatesTitle => 'Text templates';

  @override
  String get onboardingTextStudioTemplatesBody =>
      'Apply a ready-made layout with design and animation in one tap.';

  @override
  String splitSuccess(String time) {
    return 'Split at $time';
  }

  @override
  String get cannotDeleteLastSegment =>
      'At least one clip segment must remain.';

  @override
  String get undo => 'Undo';

  @override
  String get redo => 'Redo';

  @override
  String get uploadVisibility => 'Visibility';

  @override
  String get uploadThumbnail => 'Thumbnail';

  @override
  String get uploadThumbnailSelect => 'Select thumbnail';

  @override
  String get uploadThumbnailEdit => 'Edit thumbnail';

  @override
  String get uploadThumbnailAuto => 'Automatic';

  @override
  String get uploadThumbnailFromPhoto => 'Choose photo';

  @override
  String get thumbnailText => 'Text';

  @override
  String get thumbnailLayout => 'Layout';

  @override
  String get thumbnailFilter => 'Filter';

  @override
  String get thumbnailMyPhoto => 'Photo';

  @override
  String get thumbnailPhotoFailed => 'Couldn’t open the photo.';

  @override
  String get thumbnailTextTitle => 'Title';

  @override
  String get thumbnailTextAccent => 'Accent';

  @override
  String get thumbnailTextCaption => 'Caption';

  @override
  String get thumbnailTextBox => 'Box';

  @override
  String get thumbnailLayoutFill => 'Fill';

  @override
  String get thumbnailLayoutWhole => 'Whole picture';

  @override
  String get thumbnailLayoutTitleBand => 'Title on top';

  @override
  String get uploadPlaylist => 'Playlist';

  @override
  String get uploadPlaylistNone => 'Don\'t add to a playlist';

  @override
  String get uploadPlaylistLoad => 'Load playlists';

  @override
  String get uploadPlaylistEmpty => 'This channel has no playlists.';

  @override
  String get uploadPlaylistFailed => 'Could not load playlists.';

  @override
  String get uploadAudience => 'Audience';

  @override
  String get uploadAudienceNotForKids => 'Not made for kids';

  @override
  String get uploadAudienceForKids => 'Made for kids';

  @override
  String get uploadAudienceHelp =>
      'YouTube requires this. Made-for-kids videos have limited features.';

  @override
  String get uploadAgeRestriction => 'Age restriction';

  @override
  String get uploadAgeRestrictionHelp =>
      'Only viewers 18 and older can watch. Unavailable for kids content.';

  @override
  String get uploadMoreDetails => 'More';

  @override
  String get uploadFewerDetails => 'See less';

  @override
  String get uploadShortsCaption => 'Add a video description';

  @override
  String get uploadLocation => 'Location';

  @override
  String get uploadLocationHint => 'Place name';

  @override
  String get uploadLocationNotFound => 'That place could not be found.';

  @override
  String get uploadRelatedVideo => 'Related video';

  @override
  String get uploadRelatedVideoHint => 'YouTube link or video ID';

  @override
  String get uploadRelatedVideoInvalid => 'Check the related video link.';

  @override
  String get uploadPaidPromotion => 'Paid promotion and brand';

  @override
  String get uploadPaidPromotionHelp =>
      'Turn on when the video includes paid product placement. This is sent to YouTube.';

  @override
  String get uploadAlteredContent => 'Altered or synthetic content';

  @override
  String get uploadAlteredContentHelp =>
      'Turn on when the video shows realistic AI or altered footage.';

  @override
  String get uploadTags => 'Tags';

  @override
  String get uploadTagsHint => 'Separate with commas';

  @override
  String get exportComplete => 'Export complete';

  @override
  String get savedToDevice => 'Saved to device';

  @override
  String get shareContentTitle => 'Share content';

  @override
  String get shareMyContent => 'Share my content';

  @override
  String get sharePickFromAlbumHint =>
      'Choose a video from your album to share.';

  @override
  String get share => 'Share';

  @override
  String shareAppMessage(String url) {
    return 'Edit short videos fast with EasyCut.\n$url';
  }

  @override
  String get exportDone => 'Done';

  @override
  String get shareToYouTube => 'YouTube';

  @override
  String get shareMore => 'More';

  @override
  String get shareAppMissing => 'That app is not installed.';

  @override
  String get saveToFile => 'Save to file';

  @override
  String get savedToFile => 'Saved to file.';

  @override
  String get saveToFileFailed => 'Couldn\'t save the file.';

  @override
  String savedAsFile(String name) {
    return 'Saved as $name';
  }

  @override
  String get showInFinder => 'Show in Finder';

  @override
  String get exportFileSaveFailed =>
      'Couldn\'t save the video to that folder. Tap Save to file to try again.';

  @override
  String get shareWebDragHint =>
      'The file is selected in Finder. Drag it onto the web page that just opened to upload.';

  @override
  String get shareFacebookOpened =>
      'Choose Facebook in the list to finish posting.';

  @override
  String get shareFacebookPosted => 'Posted to Facebook';

  @override
  String get shareFacebookCancelled => 'Facebook post cancelled.';

  @override
  String shareFacebookFailed(String message) {
    return 'Facebook couldn\'t post the video. $message';
  }

  @override
  String uploadPartialFailure(String videoId, String message) {
    return 'The video was uploaded ($videoId). A later step failed: $message';
  }

  @override
  String get canvasRatio => 'Ratio';

  @override
  String get canvasRatioOriginal => 'Original';

  @override
  String get textColorCustom => 'Custom color';

  @override
  String get textColorDone => 'Done';

  @override
  String get overlayFontBasic => 'Basic';

  @override
  String get overlayFontNotoSans => 'Noto Sans';

  @override
  String get overlayFontGaegu => 'Gaegu';

  @override
  String get overlayFontBlackHan => 'Black Han';

  @override
  String get overlayFontDoHyeon => 'Do Hyeon';

  @override
  String get overlayFontGothicA1 => 'Gothic A1';

  @override
  String get overlayFontRoboto => 'Roboto';

  @override
  String get overlayFontJua => 'Jua';

  @override
  String get overlayFontBagelFat => 'Bagel Fat';

  @override
  String get overlayFontSongMyung => 'Song Myung';

  @override
  String get overlayFontHiMelody => 'Hi Melody';

  @override
  String get overlayFontStylish => 'Stylish';

  @override
  String get overlayFontNanumPen => 'Nanum Pen';

  @override
  String get overlayFontGasoek => 'Gasoek';

  @override
  String get overlayFontCycleHint => 'Change font';

  @override
  String get textFont => 'Font';

  @override
  String projectDefaultName(int n) {
    return 'Project $n';
  }

  @override
  String get projectNameTitle => 'Project name';

  @override
  String get projectNameHint => 'Enter a project name';

  @override
  String proTitle(String appName) {
    return '$appName Pro';
  }

  @override
  String get proSubtitle =>
      'Unlock every effect and make your clips stand out.';

  @override
  String get proBenefitEffects => 'All Pro transitions and text effects';

  @override
  String get proBenefitNoAds => 'Export without ads';

  @override
  String get proBenefitFuture => 'New Pro features as they arrive';

  @override
  String get proSubscribe => 'Start Pro';

  @override
  String get proRestore => 'Restore purchases';

  @override
  String get proAnnualBadge => 'Best value';

  @override
  String get proLegal =>
      'Subscriptions renew automatically. Cancel anytime in your store account settings.';

  @override
  String get proStoreUnavailable => 'The store isn\'t connected yet.';

  @override
  String get proDebugToggle => 'Test Pro (debug only)';

  @override
  String get proActive => 'Pro is active';

  @override
  String planActive(String plan) {
    return '$plan is active';
  }

  @override
  String planActiveWithPeriod(String plan, String period) {
    return '$plan · $period active';
  }

  @override
  String get planCurrentSubscription => 'Current plan';

  @override
  String get planSwitchToAnnual => 'Switch to yearly';

  @override
  String get planSwitchToMonthly => 'Switch to monthly';

  @override
  String planUpgradeCta(String plan) {
    return 'Upgrade to $plan';
  }

  @override
  String planDowngradeCta(String plan) {
    return 'Switch to $plan';
  }

  @override
  String planDowngradeHint(String current) {
    return 'Takes effect when your current period ends. You\'ll keep $current until then.';
  }

  @override
  String get planPeriodDowngradeBlocked =>
      'To switch from yearly to monthly, manage your subscription in the store.';

  @override
  String get planManageSubscription => 'Manage subscription';

  @override
  String get planUpgradeBadge => 'Upgrade';

  @override
  String get planDowngradeBadge => 'At renewal';

  @override
  String planUpgradeSheetTitle(String plan) {
    return 'Upgrade to $plan';
  }

  @override
  String get planUpgradeToday => 'Today';

  @override
  String get planUpgradeAfter => 'After upgrade';

  @override
  String get planUpgradeContinue => 'Continue';

  @override
  String get planUpgradeLegal =>
      'Continuing upgrades your plan and charges your payment method today. Any unused time on your current plan is credited by the store. Your next renewal reflects the new plan price.';

  @override
  String planUpgradePriceDetail(String plan, String price, String period) {
    return '$plan, $price · $period';
  }

  @override
  String get proInactive => 'Free plan';

  @override
  String get proPurchaseFailed =>
      'The purchase didn\'t go through. Please try again.';

  @override
  String get proRestoreNone => 'No purchases to restore.';

  @override
  String proRestoreDone(String plan) {
    return 'Subscription restored. You\'re on $plan.';
  }

  @override
  String get proSection => 'Subscription';

  @override
  String get premiumExportTitle => 'Paid effects are in this video';

  @override
  String get premiumExportBodySubscription =>
      'Subscribe to save with these effects.';

  @override
  String get subscribeAndSave => 'Subscribe and save';

  @override
  String get premiumExportStripPaid => 'Save without paid effects';

  @override
  String get premiumExportFreeToday => 'Save free today (once a day)';

  @override
  String get premiumExportBodyFreeToday =>
      'Once a day you can save with these effects for free. Subscribe to save anytime.';

  @override
  String get premiumExportFreeTodayUsed =>
      'You\'ve used today\'s free save. You get another one tomorrow.';

  @override
  String premiumExportBody(int max) {
    String _temp0 = intl.Intl.pluralLogic(
      max,
      locale: localeName,
      other: '$max ads',
      one: '1 ad',
    );
    return 'Watch an ad for each effect to save. You\'ll never need more than $_temp0.';
  }

  @override
  String get premiumExportWithPro => 'Subscribe and save without ads';

  @override
  String get premiumExportWatchAd => 'Watch ad to use';

  @override
  String premiumExportWatchAdsCount(int count, int credits) {
    return 'Watch $count ads ($credits credits)';
  }

  @override
  String premiumExportSpendCredits(int credits, int balance) {
    return 'Use $credits credits (balance $balance)';
  }

  @override
  String premiumExportCreditCost(int credits, int balance) {
    return 'This export costs $credits credits. Balance: $balance.';
  }

  @override
  String get premiumExportStrip =>
      'Save without effects you haven\'t unlocked with an ad';

  @override
  String get premiumExportEffectUnlocked => 'Ready';

  @override
  String get premiumExportContinue => 'Continue';

  @override
  String get premiumAdNotFinished =>
      'Watch the whole ad to unlock this effect.';

  @override
  String get premiumAdUnavailable => 'The ad didn\'t load. Please tap again.';

  @override
  String get premiumCreditsSpendFailed =>
      'Not enough credits yet. Watch more ads or subscribe.';

  @override
  String get loginRequiredForSubscribe => 'Sign in to subscribe.';

  @override
  String get accountSection => 'Account';

  @override
  String get accountSignIn => 'Sign in';

  @override
  String get accountSignOut => 'Sign out';

  @override
  String accountSignedInAs(String name) {
    return 'Signed in as $name';
  }

  @override
  String get accountDelete => 'Delete account';

  @override
  String get accountDeleteTitle => 'Delete your account?';

  @override
  String get accountDeleteBody =>
      'This permanently deletes your EasyCut account data on our servers (profile, credits link, and push registration). Subscriptions are managed in your App Store or Google Play account and are not canceled automatically. This cannot be undone.';

  @override
  String get accountDeleteConfirm => 'Delete account';

  @override
  String get accountDeleteFailed =>
      'Couldn’t delete the account. Sign in again and retry.';

  @override
  String get accountDeleteNeedsRelogin =>
      'For security, sign in again to delete your account.';

  @override
  String proCreditsGranted(int count) {
    return '$count credits added. Use them for AI features like AI captions.';
  }

  @override
  String creditsBalanceLabel(int balance) {
    return '$balance credits';
  }

  @override
  String get planPlusLabel => 'Plus';

  @override
  String get planProLabel => 'Pro';

  @override
  String get planStudioLabel => 'Studio';

  @override
  String get planBillingMonthly => 'Monthly';

  @override
  String get planBillingAnnual => 'Yearly';

  @override
  String get planAnnualSaveBadge => 'Go yearly — get 2 months free';

  @override
  String planPlusTitle(String appName) {
    return '$appName Plus';
  }

  @override
  String planProTitle(String appName) {
    return '$appName Pro';
  }

  @override
  String planStudioTitle(String appName) {
    return '$appName Studio';
  }

  @override
  String planPlusSubtitle(int credits) {
    return '$credits credits each month for premium effects.';
  }

  @override
  String planProSubtitle(int credits) {
    return '$credits credits each month for Pro effects.';
  }

  @override
  String planStudioSubtitle(int credits) {
    return '$credits credits each month for heavy creators.';
  }

  @override
  String planPlusBenefit1(int credits) {
    return '$credits credits every month';
  }

  @override
  String get planPlusBenefit2 => 'All premium transitions and text effects';

  @override
  String get planPlusBenefit3 =>
      'Spend credits to export — top up with ads anytime';

  @override
  String planProBenefit1(int credits) {
    return '$credits credits every month';
  }

  @override
  String get planProBenefit2 => 'All premium transitions and text effects';

  @override
  String get planProBenefit3 => 'More monthly credits than Plus';

  @override
  String get planProBenefit4 =>
      'Spend credits to export — top up with ads anytime';

  @override
  String planStudioBenefit1(int credits) {
    return '$credits credits every month';
  }

  @override
  String get planStudioBenefit2 => 'All premium transitions and text effects';

  @override
  String get planStudioBenefit3 => 'More monthly credits than Plus';

  @override
  String get planStudioBenefit4 =>
      'Studio creative extras and priority access to new tools';

  @override
  String get planStudioBenefit5 =>
      'Spend credits to export — top up with ads anytime';

  @override
  String planSubscribeCta(String plan) {
    return 'Subscribe to $plan';
  }

  @override
  String get planChooseTitle => 'Choose your plan';

  @override
  String get planCompareTitle => 'Compare plans';

  @override
  String get planComparePlusEffects => 'Plus effects';

  @override
  String get planCompareProEffects => 'Pro effects';

  @override
  String get planCompareAi => 'Higher credit tier';

  @override
  String get planCompareCredits => 'Credits / month';

  @override
  String get planCompareStudioExtras => 'Studio extras';

  @override
  String get proBenefitAi => 'Pro & Studio include higher monthly credits';

  @override
  String get uploadAccountTitle => 'YouTube account';

  @override
  String get uploadAccountNone => 'No account connected yet';

  @override
  String get uploadAccountConnect => 'Connect';

  @override
  String get uploadAccountSwitch => 'Switch';

  @override
  String get uploadErrorTitle => 'Couldn\'t upload';

  @override
  String get connectErrorTitle => 'Couldn\'t connect your account';

  @override
  String get uploadErrSuspended =>
      'The YouTube channel on this Google account is suspended, so videos can\'t be uploaded. Please sign in with another account.';

  @override
  String get uploadErrNoChannel =>
      'This Google account doesn\'t have a YouTube channel yet. Create one in the YouTube app and try again, or sign in with another account.';

  @override
  String get uploadErrUploadLimit =>
      'This channel has reached today\'s upload limit. Please try again in 24 hours.';

  @override
  String get uploadErrQuota =>
      'YouTube is busy right now and couldn\'t take the upload. Please try again in a little while.';

  @override
  String get uploadErrAuth => 'Your sign-in has expired. Please sign in again.';

  @override
  String get uploadErrPermission =>
      'Allow the YouTube upload permission to upload your video.';

  @override
  String get uploadErrNetwork =>
      'The connection is unstable. Check your internet connection and try again.';

  @override
  String get uploadErrUnknown =>
      'Please try again in a moment. If it keeps happening, let us know the code below.';

  @override
  String uploadErrCode(String code) {
    return 'Error code: $code';
  }

  @override
  String get uploadSwitchAccountAction => 'Use another account';

  @override
  String uploadPartialDone(String steps) {
    return 'Your video was uploaded, but these settings couldn\'t be applied: $steps. You can change them in YouTube Studio.';
  }

  @override
  String get uploadStepThumbnail => 'thumbnail';

  @override
  String get uploadStepPlaylist => 'playlist';

  @override
  String get uploadStepAgeRestriction => 'age restriction';

  @override
  String get uploadStepLocation => 'location';

  @override
  String get uploadOk => 'OK';

  @override
  String get uploadDoneTitle => 'Uploaded to YouTube';

  @override
  String get uploadDoneProcessing =>
      'YouTube may take a few minutes to process it, so it might not play right away.';

  @override
  String get uploadDoneShortsThumbnail =>
      'Your Shorts thumbnail appears once YouTube has processed the video, in up to about 15 minutes. Until then you may see a different frame. You can leave the app.';

  @override
  String uploadDoneVisibility(String visibility) {
    return 'Visibility: $visibility';
  }

  @override
  String get uploadDoneOpen => 'Watch on YouTube';

  @override
  String get uploadDoneCopy => 'Copy link';

  @override
  String get uploadDoneCopied => 'Link copied';

  @override
  String get uploadDoneShare => 'Share';

  @override
  String get uploadDoneClose => 'Done';

  @override
  String shareAppPosted(String app) {
    return 'Shared to $app';
  }

  @override
  String shareAppCancelled(String app) {
    return '$app post cancelled.';
  }

  @override
  String shareAppFailed(String app, String message) {
    return '$app couldn\'t take the video. $message';
  }

  @override
  String get tiktokUploadTitle => 'Post to TikTok';

  @override
  String get tiktokAccountTitle => 'TikTok account';

  @override
  String get tiktokCaptionHint => 'Caption, #hashtags, @mentions';

  @override
  String get tiktokPrivacyChoose => 'Choose who can watch';

  @override
  String get tiktokPrivacyPublic => 'Everyone';

  @override
  String get tiktokPrivacyFriends => 'Friends (follow each other)';

  @override
  String get tiktokPrivacyFollowers => 'Followers';

  @override
  String get tiktokPrivacySelf => 'Only me';

  @override
  String get tiktokInteractionTitle => 'Allow others to';

  @override
  String get tiktokAllowComment => 'Comment';

  @override
  String get tiktokAllowDuet => 'Duet';

  @override
  String get tiktokAllowStitch => 'Stitch';

  @override
  String get tiktokInteractionOff => 'Turned off in your TikTok settings';

  @override
  String get tiktokDisclose => 'Disclose video content';

  @override
  String get tiktokDiscloseHelp =>
      'Turn on if this video promotes goods, a brand or a service.';

  @override
  String get tiktokYourBrand => 'Your brand';

  @override
  String get tiktokYourBrandHelp =>
      'You\'re promoting yourself or your own business. Labelled \"Promotional content\".';

  @override
  String get tiktokBrandedContent => 'Branded content';

  @override
  String get tiktokBrandedContentHelp =>
      'You\'re promoting another brand or a third party. Labelled \"Paid partnership\".';

  @override
  String get tiktokDiscloseNeedOne => 'Choose at least one to post.';

  @override
  String get tiktokBrandedNotPrivate =>
      'Branded content can\'t be posted as Only me.';

  @override
  String tiktokConsent(String policies) {
    return 'By posting, you agree to TikTok\'s $policies.';
  }

  @override
  String get tiktokMusicPolicy => 'Music Usage Confirmation';

  @override
  String get tiktokBrandPolicy => 'Branded Content Policy';

  @override
  String get tiktokAnd => ' and ';

  @override
  String get tiktokPost => 'Post';

  @override
  String get tiktokPostAndYouTube => 'Post to TikTok & YouTube';

  @override
  String tiktokUploading(int percent) {
    return 'Uploading $percent%';
  }

  @override
  String get tiktokProcessing => 'TikTok is processing…';

  @override
  String youtubeExporting(int percent) {
    return 'Preparing $percent%';
  }

  @override
  String youtubeUploading(int percent) {
    return 'Uploading $percent%';
  }

  @override
  String get youtubeFinishing => 'Finishing…';

  @override
  String crossPostUploadingYouTube(int percent) {
    return 'YouTube $percent%';
  }

  @override
  String crossPostUploadingTikTok(int percent) {
    return 'TikTok $percent%';
  }

  @override
  String get crossPostProcessingTikTok => 'TikTok is processing…';

  @override
  String get tiktokDoneTitle => 'Posted to TikTok';

  @override
  String get tiktokDoneProcessing =>
      'It may take a few minutes to appear on your profile.';

  @override
  String get tiktokOpen => 'Open TikTok';

  @override
  String get tiktokFinishInApp => 'Finish in the TikTok app instead';

  @override
  String tiktokTooLong(int max) {
    return 'This account can post videos up to $max seconds.';
  }

  @override
  String get tiktokConnectHelp =>
      'Connect your TikTok account to post directly from here.';

  @override
  String get tiktokErrServer =>
      'TikTok isn\'t set up on our server yet. Please try again later.';

  @override
  String get tiktokErrDenied => 'Allow posting to TikTok to continue.';

  @override
  String get tiktokErrAuth =>
      'Your TikTok sign-in has expired. Please connect again.';

  @override
  String get tiktokErrPrivateOnly =>
      'Until EasyCut passes TikTok\'s review, TikTok only allows posting from a private account. In the TikTok app, go to Settings and privacy → Privacy and turn on Private account, then try again.';

  @override
  String get tiktokErrSpam =>
      'TikTok has limited posting for now. Please try again later.';

  @override
  String get tiktokErrBanned =>
      'This TikTok account can\'t post right now. Try another account.';

  @override
  String get tiktokErrPrivacyMismatch =>
      'That visibility isn\'t available for this account. Choose another.';

  @override
  String get tiktokErrFailed => 'TikTok couldn\'t process the video.';

  @override
  String get tiktokSwitchAccount => 'Use another account';

  @override
  String get gallerySystemPickerHint =>
      'Pick photos and videos from your gallery. They are added in the order you select them.';

  @override
  String get gallerySystemPickerOpen => 'Open gallery';

  @override
  String get editorExit => 'Exit';

  @override
  String get editorExitConfirm => 'Stop editing and leave?';

  @override
  String get editorExitConfirmOk => 'Exit';

  @override
  String get addMediaSourceTitle => 'Add';

  @override
  String get addMediaSourceGallery => 'Gallery';

  @override
  String get addMediaSourceGalleryHint => 'Photos and videos on this phone';

  @override
  String get addMediaSourceBackgrounds => 'Backgrounds';

  @override
  String get addMediaSourceBackgroundsHint => 'Stills for an intro or outro';

  @override
  String get shareCatalogOffline =>
      'No network connection — couldn\'t load share options.';

  @override
  String get adNeedsNetwork =>
      'An internet connection is needed to watch the ad. Check your connection and try again.';

  @override
  String get adNeedsNetworkTitle => 'No connection';

  @override
  String get backgroundsOffline =>
      'No network connection — couldn\'t load backgrounds.';

  @override
  String get timelineAddEnding => 'Ending';

  @override
  String get timelineAutoCaptions => 'AI captions';

  @override
  String get autoCaptionsTitle => 'AI auto captions';

  @override
  String get subscriptionManage => 'Manage subscription';

  @override
  String subscriptionManageHint(String store) {
    return 'Change or cancel in $store';
  }

  @override
  String subscriptionOtherStore(String device, String store) {
    return 'You subscribed on $device ($store). To change or cancel it, please use that device.';
  }

  @override
  String planManagedElsewhereCta(String device) {
    return 'Change on $device';
  }

  @override
  String subscriptionOtherStoreTitle(String device) {
    return 'Subscribed on $device';
  }

  @override
  String get autoCaptionsIntro =>
      'Recognizes speech in your video and adds captions. Only the audio is sent to our server for recognition, and it is not stored.';

  @override
  String get autoCaptionsStart => 'Create captions';

  @override
  String autoCaptionsDone(int count) {
    return 'Added $count captions';
  }

  @override
  String get autoCaptionsNoSpeech => 'No speech was found in this video.';

  @override
  String get autoCaptionsFailed =>
      'Couldn\'t create captions. Check your connection and try again.';

  @override
  String get autoCaptionsKeepOpen => 'Keep the app open until it finishes.';

  @override
  String get autoCaptionsLanguage => 'Spoken language';

  @override
  String get autoCaptionsLanguageAuto => 'Detect automatically';

  @override
  String get captionSetupTitle => 'Part and style';

  @override
  String get captionSetupHint =>
      'Drag the caption to place it. Tap it to change the style.';

  @override
  String captionSetupStyle(String style) {
    return 'Style: $style';
  }

  @override
  String get captionRangeAll => 'All';

  @override
  String get captionRangeFromHere => 'From current position';

  @override
  String get captionRangeEarlier => '1 second earlier';

  @override
  String get captionRangeLater => '1 second later';

  @override
  String captionRangeMaxNote(int minutes) {
    return 'Up to $minutes minutes at a time.';
  }

  @override
  String get autoCaptionsStyleDefault => 'Basic';

  @override
  String get autoCaptionsLanguageHint =>
      'Choosing the language makes captions more accurate.';

  @override
  String get autoCaptionsFailedRecognize =>
      'Couldn\'t create captions. Please try again.';

  @override
  String get autoCaptionsWatchAd => 'Watch an ad while captions are made';

  @override
  String autoCaptionsTooLong(int minutes) {
    return 'AI auto captions cover up to $minutes minutes at a time. Pick a shorter part and try again.';
  }

  @override
  String get autoCaptionsAdNotFinished =>
      'Watch the ad to the end to create captions.';

  @override
  String get autoCaptionsOffline =>
      'You are offline, so captions can’t be created.';

  @override
  String get autoCaptionsPreparing => 'Preparing audio…';

  @override
  String get autoCaptionsWorking => 'Creating captions…';

  @override
  String get timelineEditAllTexts => 'Edit text';

  @override
  String get timelineVoice => 'Voice';

  @override
  String get textBatchEditTitle => 'Edit text';

  @override
  String get textBatchEditSave => 'Save';

  @override
  String get textBatchHint =>
      'Tap the words to change them. Tap \'Move & style\' on the right to set the position, size and style on the video, then apply it to all texts.';

  @override
  String get textBatchMoveAll => 'Move all captions';

  @override
  String get textBatchStyleButton => 'Move & style';

  @override
  String get textBatchEditSticker => 'Sticker';

  @override
  String get textBatchEditDiscardTitle => 'Discard your changes?';

  @override
  String get textBatchEditDiscard => 'Discard';

  @override
  String get textBatchEditKeepEditing => 'Keep editing';

  @override
  String get textStyleApplyToAll => 'Apply to other captions';

  @override
  String textBatchEditDone(int count) {
    return 'Updated $count texts';
  }

  @override
  String get autoCaptionsStylePreview => 'Your captions look like this';

  @override
  String autoCaptionsCreateWithCredits(int cost, String ending) {
    return 'Create captions with $cost credits';
  }

  @override
  String get autoCaptionsCreateWithAd => 'Watch an ad to create captions';

  @override
  String autoCaptionsUseCredits(int cost, int balance) {
    return 'Make it with $cost credits (you have $balance)';
  }

  @override
  String get autoCaptionsSubscribeToUse => 'Subscribe to use AI captions';

  @override
  String get autoCaptionsSubscribersOnly =>
      'AI captions are for subscribers. A subscription adds credits every month.';

  @override
  String autoCaptionsCreditsShortSubscribed(int cost, int balance) {
    return 'Not enough credits this month (need $cost, have $balance). They refill on the 1st.';
  }

  @override
  String autoCaptionsCreditsShortFree(int cost, int balance) {
    return 'Not enough credits (need $cost, have $balance). Subscribe to get credits every month and skip the ads.';
  }

  @override
  String autoCaptionsSubscribeForCredits(int credits) {
    return 'Get $credits/month';
  }

  @override
  String get autoCaptionsCreditsShort =>
      'Not enough credits. You can watch an ad instead.';

  @override
  String get autoCaptionsFreeUsed =>
      'This phone\'s free captions were already used. Try again to choose another way.';

  @override
  String get autoCaptionsRetryFree => 'Make captions without an ad';

  @override
  String get autoCaptionsRetryFreeNote =>
      'You watched an ad last time but got no captions, so this one is free.';

  @override
  String get autoCaptionsFirstFree => 'Make captions now, no ad';

  @override
  String get autoCaptionsFirstFreeNote => 'Your first AI captions need no ad.';

  @override
  String get autoCaptionsNoSpeechSaved =>
      'No speech was found. Your ad view is saved, so your next AI auto captions need no ad.';

  @override
  String get autoCaptionsNoSpeechRefunded =>
      'No speech was found, so your credits were returned.';

  @override
  String get autoCaptionsNoSpeechFreeRun =>
      'No speech was found. Your next AI auto captions run is free.';

  @override
  String get autoCaptionsFailedSaved =>
      'Couldn\'t create captions. Your ad view is saved, so trying again needs no ad.';

  @override
  String get autoCaptionsCreditsShortTitle => 'Not enough credits';

  @override
  String get captionKindTitle => 'Which captions do you need?';

  @override
  String get captionKindScene => 'AI writes captions';

  @override
  String get captionKindSceneBody => 'From what it sees';

  @override
  String get captionKindSpeech => 'Speech to captions';

  @override
  String get captionKindSpeechBody => 'Word for word';

  @override
  String get captionKindSpeechSample => 'Day one of my trip!';

  @override
  String get captionReviewTitle => 'Check captions';

  @override
  String get captionReviewFinish => 'Finish here';

  @override
  String get captionReviewDone => 'Done';

  @override
  String get sceneCaptionsNoAudio =>
      'This video has no sound, so AI writes the captions from what it sees.';

  @override
  String get sceneCaptionsPrivacy =>
      'Your video\'s pictures and sound may be sent to Google AI and are not stored.';

  @override
  String get sceneCaptionsTone => 'Tone';

  @override
  String get sceneCaptionsToneInfo => 'Informative';

  @override
  String get sceneCaptionsToneMood => 'Emotional';

  @override
  String get sceneCaptionsToneFun => 'Funny';

  @override
  String get sceneCaptionsFocus => 'Tell the AI what you want (optional)';

  @override
  String get sceneCaptionsFocusHint => 'e.g. Focus on what people are doing';

  @override
  String get sceneCaptionsPreparing => 'Preparing pictures…';

  @override
  String sceneCaptionsDone(int count) {
    return 'Added $count captions. AI wrote them, so please check the facts.';
  }

  @override
  String get editorToolText => 'Text';

  @override
  String get editorToolSticker => 'Sticker';

  @override
  String get editorToolMusic => 'Music';

  @override
  String get editorToolVoice => 'Voice';

  @override
  String get editorToolSplit => 'Split';

  @override
  String get editorToolEdit => 'Edit';

  @override
  String get editorToolSpeed => 'Speed';

  @override
  String get editorToolDelete => 'Delete';

  @override
  String get editorToolDuplicate => 'Duplicate';

  @override
  String get editorToolDuck => 'Lower for voice';

  @override
  String get homeNewVideo => 'Edit video';

  @override
  String get homeEmptyCaptionsHint => 'Pick a video and AI writes the captions';

  @override
  String get homeEmptyCaptions => 'Caption my video';

  @override
  String get homeToolFiles => 'Files';

  @override
  String get homeToolRecord => 'Record';

  @override
  String get homeToolShare => 'Share';

  @override
  String get homeToolCaptions => 'AI captions';

  @override
  String get homeBannerAllInOne => 'Pick clips, AI does the rest';

  @override
  String get homeBannerCaptions => 'AI writes your captions';

  @override
  String get homeBannerAutoCut => 'Cut right to the music';

  @override
  String get homeBannerVideoTitle => 'First Snow';

  @override
  String get homeBannerVideoCaption => 'All wrapped up';

  @override
  String get homeBannerTalk1 => 'Hi everyone!';

  @override
  String get homeBannerTalk2 => 'So excited today';

  @override
  String get cameraAccessDenied =>
      'Camera access is off. Allow the camera in Settings to start recording.';

  @override
  String get videoPickFailed =>
      'Couldn\'t open the video. Please try again, or pick another video if it keeps failing.';

  @override
  String get exportFailedRetry =>
      'Export failed. Please try again in a moment. If it keeps failing, restart the app and try again.';

  @override
  String get icloudDownloadTitle => 'Downloading from iCloud';

  @override
  String get icloudDownloadBody =>
      'This video is stored in iCloud, so it is being downloaded to your phone. Long videos can take a little while.';

  @override
  String icloudDownloadProgress(int percent) {
    return '$percent%';
  }

  @override
  String icloudDownloadProgressMany(int current, int total, int percent) {
    return '$current of $total · $percent%';
  }

  @override
  String get icloudDownloadFailed =>
      'Couldn\'t download the video from iCloud. Check your internet connection and try again.';

  @override
  String get exportSourceMissingTitle => 'Can\'t find the original video';

  @override
  String exportSourceMissingBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count videos were deleted from Photos or can\'t be opened.',
      one: '1 video was deleted from Photos or can\'t be opened.',
    );
    return '$_temp0 Delete the selected clip or swap in another video, then export again.';
  }

  @override
  String get exportSourceMissingOk => 'OK';

  @override
  String get showcaseCaption1 => 'Stand before the Temple of Garni.';

  @override
  String get homeToolPhoto => 'Photo edit';

  @override
  String get photoEditTitle => 'Photo edit';

  @override
  String get photoToolCollage => 'Collage';

  @override
  String get photoToolCollageDesc => 'Put several photos into one';

  @override
  String get photoToolCanvas => 'Canvas';

  @override
  String get photoToolCanvasDesc => 'Fit a photo to any ratio';

  @override
  String get photoToolBatch => 'Batch edit';

  @override
  String get photoToolBatchDesc => 'Same look on many photos at once';

  @override
  String get photoOpenFiles => 'Open';

  @override
  String get photoDropHint => 'Or drag photos here';

  @override
  String get photoDropOnlyImages => 'Only photo files can be added';

  @override
  String get photoLayout => 'Layout';

  @override
  String get photoRatio => 'Ratio';

  @override
  String get photoRatioOriginal => 'Original';

  @override
  String get photoSpacing => 'Spacing';

  @override
  String get photoSpacingNone => 'None';

  @override
  String get photoSpacingThin => 'Thin';

  @override
  String get photoSpacingWide => 'Wide';

  @override
  String get photoBackground => 'Background';

  @override
  String get photoBgBlur => 'Blur';

  @override
  String get photoBgWhite => 'White';

  @override
  String get photoBgBlack => 'Black';

  @override
  String get photoCorners => 'Corners';

  @override
  String get photoCornersSquare => 'Square';

  @override
  String get photoCornersRound => 'Round';

  @override
  String get photoSize => 'Size';

  @override
  String get photoFilter => 'Filter';

  @override
  String get photoBrightness => 'Brightness';

  @override
  String get photoContrast => 'Contrast';

  @override
  String get photoSwapHint => 'Tap a photo, then another cell to swap them';

  @override
  String get photoSaving => 'Saving…';

  @override
  String get photoSaveFailed => 'Couldn\'t save. Please try again.';

  @override
  String get photoLoadFailed => 'Couldn\'t load the photos.';

  @override
  String get photoSavedTitle => 'Saved to your album';

  @override
  String get photoSavedToFileTitle => 'Saved to file';

  @override
  String get photoDone => 'Done';

  @override
  String get photoMakeAnother => 'Make another';

  @override
  String photoSavingProgress(int done, int total) {
    return 'Saving $done/$total';
  }

  @override
  String photoSavedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count photos',
      one: '1 photo',
    );
    return '$_temp0';
  }

  @override
  String photoCollageNeedMore(int count) {
    return 'Pick at least $count photos for a collage';
  }

  @override
  String galleryMaxReached(int count) {
    return 'You can pick up to $count';
  }

  @override
  String get photoSaveGateTitle => 'Save photo';

  @override
  String get photoSaveGateBody =>
      'Watch an ad to save for free. With Plus or higher, photos save right away with no ads.';

  @override
  String get photoSaveWithAd => 'Watch an ad and save';

  @override
  String get photoSaveSubscribe => 'Subscribe and save ad-free';

  @override
  String get photoSaveAdNotFinished => 'Watch the ad to the end to save.';

  @override
  String get photoShareTitle => 'Share photo';

  @override
  String get textBatchNarration => 'Turn into voice';

  @override
  String get textBatchNarrationHint =>
      'Tap when your words are ready. A voice reads them and adds them as audio.';

  @override
  String get narrationSheetTitle => 'Turn into voice';

  @override
  String narrationSheetIntro(int count) {
    return 'A voice reads $count texts and adds them to the audio track, each timed to its text.';
  }

  @override
  String get narrationEngineDevice => 'Device voice';

  @override
  String get narrationEngineCloud => 'AI voice';

  @override
  String get narrationEngineDeviceNote =>
      'Reads with the voices installed on this device. They differ from device to device.';

  @override
  String get narrationEngineCloudNote =>
      'Reads with a natural, human-like AI voice.';

  @override
  String get narrationGender => 'Voice';

  @override
  String get narrationGenderFemale => 'Female';

  @override
  String get narrationGenderMale => 'Male';

  @override
  String get narrationTone => 'Tone';

  @override
  String get narrationToneCalm => 'Calm';

  @override
  String get narrationToneBright => 'Bright';

  @override
  String get narrationToneWarm => 'Warm';

  @override
  String get narrationToneFirm => 'Clear';

  @override
  String get narrationPreview => 'Preview';

  @override
  String get narrationPreviewStop => 'Stop';

  @override
  String get narrationPreviewFailed => 'Couldn\'t play the preview.';

  @override
  String get narrationMake => 'Make voice';

  @override
  String get narrationWatchAd => 'Watch an ad to make it';

  @override
  String get narrationSubscribeToUse => 'Subscribe to use AI voices';

  @override
  String get narrationSubscribersOnly =>
      'AI voices are for subscribers. Subscribers get credits every month.';

  @override
  String narrationCloudLimit(int maxTexts, int maxChars, int totalChars) {
    return 'AI voices read up to $maxTexts texts at a time, $maxChars characters each and $totalChars in all. Split long texts or use the device voice.';
  }

  @override
  String get narrationNoTexts => 'There are no texts to read';

  @override
  String get narrationProgressTitle => 'Making the voice';

  @override
  String narrationProgress(int done, int total) {
    return '$done of $total done';
  }

  @override
  String get narrationWaiting =>
      'Lots of requests right now. Waiting a moment…';

  @override
  String narrationDone(int count) {
    return 'Added $count voice clips to the audio track';
  }

  @override
  String get narrationFailed =>
      'Couldn\'t make the voice. Please try again shortly.';

  @override
  String get narrationNetwork =>
      'Couldn\'t make the voice. Check your connection and try again.';

  @override
  String get narrationNoVoice =>
      'No voice is available on this device. Turn on text-to-speech in Settings.';

  @override
  String get narrationAdNotFinished =>
      'Watch the ad to the end to make the voice.';

  @override
  String get narrationOffline =>
      'You\'re offline, so the voice can\'t be made.';

  @override
  String narrationLengthMinSec(int minutes, int seconds) {
    return '$minutes min $seconds s';
  }

  @override
  String narrationLengthMin(int minutes) {
    return '$minutes min';
  }

  @override
  String narrationLengthSec(int seconds) {
    return '$seconds s';
  }

  @override
  String narrationEstimate(String length) {
    return 'About $length of speech';
  }

  @override
  String captionsAdLimit(String length) {
    return 'An ad covers up to $length of video. Longer videos use credits.';
  }

  @override
  String narrationCreditsPerBlock(String length, int cost) {
    return 'The AI voice costs $cost credits per $length of speech.';
  }

  @override
  String narrationAdLimit(String length) {
    return 'An ad covers up to about $length of speech. Longer narrations use credits.';
  }

  @override
  String get exportShortsTooLongTitle => 'This will be a regular YouTube video';

  @override
  String exportShortsTooLongBody(String length) {
    return 'At $length, it goes up as a regular video, not a Short (3 minutes or less). A vertical video gets bars at the sides and can look cropped in the home feed preview. To post a Short, keep it to 2:59 or less.';
  }

  @override
  String get exportShortsTrim => 'Shorten to a Short';

  @override
  String get exportShortsKeep => 'Export anyway';

  @override
  String get exportShortsTrimHint =>
      'The playhead is at 2:59. Trim what comes after it.';

  @override
  String get backgroundExportContinues =>
      'The export keeps going in the background. Follow it with the circle on screen.';

  @override
  String get backgroundUploadContinues =>
      'The upload keeps going in the background. Follow it with the circle on screen.';

  @override
  String get backgroundTaskBusy =>
      'Try again when the current export or upload is done.';

  @override
  String backgroundExportRunning(int percent) {
    return 'Exporting $percent%';
  }

  @override
  String backgroundUploadRunning(int percent) {
    return 'Uploading $percent%';
  }

  @override
  String get backgroundExportDone => 'Export finished';

  @override
  String get backgroundYouTubeDone => 'Posted to YouTube';

  @override
  String get backgroundTikTokDone => 'Posted to TikTok';

  @override
  String get backgroundExportFailed =>
      'The export didn\'t finish. Please try again.';

  @override
  String get backgroundUploadFailed =>
      'The upload didn\'t finish. Please try again.';

  @override
  String get backgroundTaskOpen => 'Open';

  @override
  String get backgroundWorkExportTitle => 'Exporting your video';

  @override
  String get backgroundWorkYouTubeTitle => 'Posting to YouTube';

  @override
  String get backgroundWorkTikTokTitle => 'Posting to TikTok';

  @override
  String get backgroundWorkSubtitle => 'Keeps going while you use other apps';

  @override
  String get backgroundWorkHintAlways =>
      'Keeps going while you use other apps.';

  @override
  String get backgroundWorkHintUnlocked =>
      'Keeps going while you use other apps.\nLocking the screen may pause it.';

  @override
  String get backgroundWorkHintInApp =>
      'Using other apps or locking the screen may pause it.';

  @override
  String get backgroundWorkPausedTitle => 'Paused';

  @override
  String get backgroundWorkPausedSubtitle => 'Open the app to continue';

  @override
  String textBatchLayoutApplied(int count) {
    return 'Applied the same position, size and style to $count texts';
  }

  @override
  String get autoCut => 'Auto cut';

  @override
  String get autoCutHint => 'Pick clips and get a finished video';

  @override
  String get autoCutThemeTitle => 'Choose a theme';

  @override
  String get autoCutEdit => 'Edit';

  @override
  String get autoCutMaking => 'Picking the best scenes';

  @override
  String get autoCutAgain => 'Make again';

  @override
  String get autoCutChangeVideo => 'Change video';

  @override
  String get projectSave => 'Save project';

  @override
  String get projectSaved => 'Saved. You can open it from Home.';

  @override
  String get projectUnsavedTitle => 'Save this project?';

  @override
  String get projectSaveAndExit => 'Save and exit';

  @override
  String get projectUnsavedExit =>
      'If you leave without saving, it will be gone.';

  @override
  String get autoCutPlay => 'Play';

  @override
  String get autoCutPause => 'Pause';

  @override
  String get autoCutNoMusic =>
      'Couldn\'t get music, so this one was made without it.';

  @override
  String get autoCutNoFootage =>
      'These videos are too short. Pick videos of at least 1 second.';

  @override
  String get autoCutFailed => 'Couldn\'t make it. Please try once more.';

  @override
  String get autoCutAi => 'AI pick';

  @override
  String get autoCutAiFree => 'Free';

  @override
  String get autoCutAiHint =>
      'AI watches your clips, then picks the best moments, a matching style, a title and short lines. Your current video stays, so you can always go back.';

  @override
  String get autoCutAiMaking => 'AI is watching your clips';

  @override
  String get autoCutAiWatchAd => 'Watch an ad while AI works';

  @override
  String get autoCutAiSubscribeToUse => 'Subscribe to use AI auto cut';

  @override
  String get autoCutAiSubscribersOnly =>
      'AI auto cut is for subscribers. You get credits every month.';

  @override
  String get autoCutAiFailed =>
      'AI couldn\'t make a video this time. Please try again.';

  @override
  String get autoCutAiFailedSaved =>
      'AI couldn\'t make a video this time. Your next try needs no ad.';

  @override
  String get autoCutAiOffline =>
      'Couldn\'t reach the AI. Check your connection and try again.';

  @override
  String get autoCutAiAdNotFinished =>
      'Watch the ad to the end to get the AI video.';

  @override
  String get autoCutAiFreeUsed =>
      'The free AI auto cut was already used on this phone. Tap again to make one another way.';

  @override
  String get allInOne => 'AI Magic Edit';

  @override
  String get allInOneHint =>
      'Just pick videos and photos, AI makes the finished video';

  @override
  String get allInOneIntro => 'You can change anything afterwards.';

  @override
  String get allInOneEditorIntro =>
      'Texts and music you added stay, and one undo brings everything back.';

  @override
  String get allInOneHeadline =>
      'Scenes, title, captions and music, done by AI';

  @override
  String get allInOneRatioVerticalNote => 'Shorts · 9:16';

  @override
  String get allInOneRatioOriginalNote => 'As filmed';

  @override
  String get allInOneRatioProjectNote => 'As it is now';

  @override
  String get allInOneVoiceFemale => 'Female voice';

  @override
  String get allInOneVoiceMale => 'Male voice';

  @override
  String get allInOneOnCaptions => 'Captions';

  @override
  String get allInOneOnMusic => 'Music';

  @override
  String get allInOneOnClosing => 'Closing';

  @override
  String allInOneUseCredits(int cost) {
    return 'Make it with $cost credits';
  }

  @override
  String allInOneCreditsLeft(int balance) {
    return 'You have $balance';
  }

  @override
  String allInOneAdPerDay(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count times a day',
      one: 'Once a day',
    );
    return '$_temp0';
  }

  @override
  String get allInOneStepLooking => 'Look through the video';

  @override
  String get allInOneStepListening => 'Listen for speech';

  @override
  String get allInOneStepPlanning => 'Plan scenes and captions';

  @override
  String get allInOneStepSpeaking => 'Make the narration';

  @override
  String get allInOneStepFinishing => 'Finish up';

  @override
  String get allInOneLengthNote =>
      'If you give no length, it stays under 3 minutes.';

  @override
  String get allInOneRatioVertical => 'Vertical';

  @override
  String get allInOneRatioOriginal => 'Original';

  @override
  String get allInOneDetails => 'More settings';

  @override
  String get allInOneWishHint => 'e.g. 30 seconds, upbeat, focus on the dog';

  @override
  String get allInOneTitleSection => 'Title';

  @override
  String get allInOneTitleStays => 'Keep on top';

  @override
  String get allInOneTitleStart => 'First 5 seconds only';

  @override
  String get allInOneCaptionPlace => 'Caption position';

  @override
  String get allInOnePlaceTop => 'Top';

  @override
  String get allInOnePlaceCenter => 'Middle';

  @override
  String get allInOnePlaceBottom => 'Bottom';

  @override
  String get allInOneAdd => 'What to add';

  @override
  String get allInOneNarration => 'AI narration';

  @override
  String get allInOneNarrationBody => 'Reads only where nobody is speaking';

  @override
  String get allInOneSoundWords => 'Sound words';

  @override
  String get allInOneSoundWordsBody =>
      'Words like “splash” or “thump” pop up beside the scene';

  @override
  String get allInOneSpeechBody => 'Shows what people say as captions';

  @override
  String get allInOneMusic => 'Matching music';

  @override
  String get allInOneClosing => 'Closing words';

  @override
  String get allInOneClosingBody =>
      'Ends on a background with a closing line while the music fades out';

  @override
  String allInOneLongNote(String length) {
    return 'For videos over $length, AI looks through all of it first and uses the best parts.';
  }

  @override
  String allInOneTooLong(String length) {
    return 'Your clips add up to more than $length. Shorten them and try again.';
  }

  @override
  String get allInOneFirstFree => 'Make it for free';

  @override
  String get allInOneFirstFreeNote => 'Your first AI Magic Edit is free.';

  @override
  String get allInOneRetryFree => 'Make it again for free';

  @override
  String get allInOneRetryFreeNote =>
      'The last one was not finished, so this one is free.';

  @override
  String get allInOneSubscribeToUse => 'Subscribe to use AI Magic Edit';

  @override
  String get allInOneSubscribersOnly =>
      'AI Magic Edit is for subscribers. Your plan includes monthly credits.';

  @override
  String get allInOneLooking => 'Looking through your video';

  @override
  String get allInOneListening => 'Listening for speech';

  @override
  String get allInOnePlanning => 'AI is putting the video together';

  @override
  String get allInOneSpeaking => 'Making the narration';

  @override
  String get allInOneFinishing => 'Finishing up';

  @override
  String get allInOneDoneTitle => 'Your video is ready';

  @override
  String get allInOneDoneUnderstood => 'Got it';

  @override
  String get allInOneDonePlay => 'Watch video';

  @override
  String get allInOneDone => 'AI can be wrong, so please check the captions.';

  @override
  String allInOneMoveCaptions(String page, String button) {
    return 'To move all captions, open ‘$page’ next to the captions on the timeline and tap ‘$button’.';
  }

  @override
  String get allInOneNoMusic => 'The music could not be loaded.';

  @override
  String get allInOneNoVoice => 'The narration could not be made.';

  @override
  String get allInOneNoSpeech =>
      'The speech could not be made out, so it has no speech captions or narration.';

  @override
  String get allInOneFailed =>
      'AI could not finish the video. Please try again.';

  @override
  String get allInOneFailedSaved =>
      'The video could not be finished. Your next one is free.';

  @override
  String get allInOneOffline =>
      'Could not reach the AI. Check your network and try again.';

  @override
  String get allInOneWatchAd => 'Watch an ad to make it';

  @override
  String get allInOneWithAd => 'Watch an ad';

  @override
  String allInOneAdNote(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'You can make $count videos a day with ads.',
      one: 'You can make one video a day with an ad.',
    );
    return '$_temp0 It plays while the AI works.';
  }

  @override
  String get allInOneAdUsed =>
      'You’ve used today’s ad. You can use one again tomorrow.';

  @override
  String get allInOneAdNotFinished =>
      'Watch the ad to the end to make the video.';

  @override
  String get allInOneFreeUsed =>
      'The free AI Magic Edit was already used on this phone.';

  @override
  String get editorToolEffect => 'Effects';

  @override
  String get beatEffects => 'Beat effects';

  @override
  String get effectTabLooks => 'Colors';

  @override
  String get effectNone => 'None';

  @override
  String autoCutSeconds(int seconds) {
    return '${seconds}s';
  }

  @override
  String autoCutAboutSeconds(int seconds) {
    return '~${seconds}s';
  }

  @override
  String get homeCutVideo => 'Cut media';

  @override
  String get homeCutVideoHint => 'Trim, split, get audio';

  @override
  String get videoCutAdd => 'Add video';

  @override
  String get videoCutExample => 'Example';

  @override
  String get videoCutExampleResult => 'What gets saved';

  @override
  String get videoCutSave => 'Save video';

  @override
  String get videoCutSound => 'Extract audio';

  @override
  String get videoCutStart => 'Start';

  @override
  String get videoCutEnd => 'End';

  @override
  String get videoCutEarlier => '0.1 seconds earlier';

  @override
  String get videoCutLater => '0.1 seconds later';

  @override
  String get videoCutVideoBusy => 'Saving the video';

  @override
  String get videoCutSoundBusy => 'Extracting the audio';

  @override
  String get videoCutSaved => 'Saved to your album. You can cut another part.';

  @override
  String get videoCutSoundSaved => 'Saved to the Music folder.';

  @override
  String get videoCutNoSound => 'This video has no sound.';

  @override
  String get videoCutFailed => 'Could not save. Please try again.';

  @override
  String get editorToolFrame => 'Crop';

  @override
  String get clipFrameTurn => 'Rotate 90°';

  @override
  String get clipFrameFree => 'Free';

  @override
  String get clipFrameReset => 'Reset';

  @override
  String get videoCutKeep => 'Keep';

  @override
  String get videoCutRemove => 'Remove';

  @override
  String get videoCutSplit => 'Split';

  @override
  String get videoCutKeepHint => 'Keeps only the selected part.';

  @override
  String get videoCutRemoveHint =>
      'Removes the selected part and joins the rest.';

  @override
  String get videoCutSplitHint => 'Splits the video into separate files.';

  @override
  String get videoCutSplitHere => 'Split here';

  @override
  String videoCutSplitEvery(int seconds) {
    return 'Split every ${seconds}s';
  }

  @override
  String get videoCutSplitShorter => 'Shorter interval';

  @override
  String get videoCutSplitLonger => 'Longer interval';

  @override
  String get videoCutSplitClear => 'Clear all';

  @override
  String videoCutSaveParts(int count) {
    return 'Save $count videos';
  }

  @override
  String videoCutPartBusy(int index, int count) {
    return 'Saving video $index of $count';
  }

  @override
  String videoCutPartsSaved(int count) {
    return 'Saved $count videos to your album.';
  }

  @override
  String videoCutPartsSavedFiles(int count) {
    return 'Saved $count videos to the folder.';
  }

  @override
  String videoCutPartsStopped(int count, int total) {
    return 'Saved $count of $total videos.';
  }

  @override
  String sceneDeleteTitle(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'captions': 'Delete this scene’s captions too?',
      'captionsVoice': 'Delete this scene’s captions and voice too?',
      'texts': 'Delete this scene’s texts too?',
      'textsVoice': 'Delete this scene’s texts and voice too?',
      'voice': 'Delete this scene’s voice too?',
      'other': 'Delete this scene’s texts and voice too?',
    });
    return '$_temp0';
  }

  @override
  String sceneDeleteAll(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'captions': 'Delete captions too',
      'captionsVoice': 'Delete captions and voice too',
      'texts': 'Delete texts too',
      'textsVoice': 'Delete texts and voice too',
      'voice': 'Delete voice too',
      'other': 'Delete texts and voice too',
    });
    return '$_temp0';
  }

  @override
  String get sceneDeleteVideo => 'Delete video only';
}
