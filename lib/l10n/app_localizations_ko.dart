// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Korean (`ko`).
class AppLocalizationsKo extends AppLocalizations {
  AppLocalizationsKo([String locale = 'ko']) : super(locale);

  @override
  String get appTitle => 'EasyCut';

  @override
  String get pickFromGallery => '갤러리에서 선택';

  @override
  String get addTimelineMedia => '영상 또는 사진 추가';

  @override
  String get galleryPickerTitle => '갤러리';

  @override
  String get galleryPickerHint => '탭하면 선택, 오른쪽 위 아이콘은 크게 보기예요.';

  @override
  String get galleryBackgroundsHint => '탭하면 선택돼요.';

  @override
  String get galleryPurposeCaptions => '영상을 고르면 AI가 자막을 만들어 줘요';

  @override
  String get galleryPurposeAllInOne => '영상만 고르면 AI가 완성해 줘요';

  @override
  String get galleryPurposeFirstFree => '첫 번째는 무료';

  @override
  String get galleryKindVideos => '동영상';

  @override
  String get galleryKindPhotos => '사진';

  @override
  String get galleryKindLivePhotos => '라이브 사진';

  @override
  String get galleryEmptyVideos => '여기에는 동영상이 없어요.';

  @override
  String get galleryEmptyPhotos => '여기에는 사진이 없어요.';

  @override
  String get galleryEmptyLivePhotos => '여기에는 라이브 사진이 없어요.';

  @override
  String get galleryAlbumRecents => '최근 항목';

  @override
  String get galleryAlbumRecentlySaved => '최근 저장된 항목';

  @override
  String get galleryAlbumFavorites => '즐겨찾는 항목';

  @override
  String get galleryAlbumSelfies => '셀피';

  @override
  String get galleryAlbumPortrait => '인물 사진';

  @override
  String get galleryAlbumScreenshots => '스크린샷';

  @override
  String get galleryAlbumScreenRecordings => '화면 기록';

  @override
  String get galleryAlbumPanoramas => '파노라마';

  @override
  String get galleryAlbumTimelapse => '타임랩스';

  @override
  String get galleryAlbumSlomo => '슬로 모션';

  @override
  String get galleryAlbumCinematic => '시네마틱';

  @override
  String get galleryAlbumBursts => '고속 연사 촬영';

  @override
  String get galleryAlbumLongExposure => '장노출';

  @override
  String get galleryAlbumAnimated => '움직이는 항목';

  @override
  String get galleryAlbumSpatial => '공간';

  @override
  String gallerySelectedCount(int count) {
    return '$count개 선택됨';
  }

  @override
  String get galleryAddSelected => '추가';

  @override
  String galleryAddSelectedCount(int count) {
    return '추가 ($count)';
  }

  @override
  String get gallerySelect => '선택';

  @override
  String get galleryDeselect => '선택 해제';

  @override
  String get gallerySelectToggle => '선택 전환';

  @override
  String get galleryPreviewOpen => '미리보기';

  @override
  String get galleryPhotoPreview => '사진';

  @override
  String get galleryVideoPreview => '영상';

  @override
  String get galleryBackToGrid => '뒤로';

  @override
  String get galleryManageAccess => '미디어 추가';

  @override
  String get galleryRetry => '다시 시도';

  @override
  String get galleryPickWithoutAccess => '사진 선택 창에서 고르기';

  @override
  String get galleryPickWithoutAccessHint =>
      '권한을 허용하지 않아도 고를 수 있어요. 고른 항목만 앱에 전달돼요.';

  @override
  String get galleryTabGallery => '갤러리';

  @override
  String get galleryTabBackgrounds => '배경';

  @override
  String get galleryBackgroundsEmpty => '배경 템플릿이 없습니다.';

  @override
  String galleryBackgroundsLoadFailed(String error) {
    return '배경을 불러오지 못했습니다: $error';
  }

  @override
  String get pickFromFiles => '동영상 파일 선택';

  @override
  String get recordVideo => '동영상 촬영';

  @override
  String get youtubeSignIn => 'YouTube 로그인';

  @override
  String get youtubeSignedIn => 'YouTube 연결됨';

  @override
  String get youtubeSignOut => '로그아웃';

  @override
  String get editorTitle => '편집';

  @override
  String get addText => '텍스트 추가';

  @override
  String get addSticker => '스티커 추가';

  @override
  String get stickerSearchHint => 'Giphy 스티커 검색';

  @override
  String get stickerPoweredByGiphy => 'Powered by GIPHY';

  @override
  String get stickerApiKeyMissing => 'Giphy API 키가 설정되지 않았습니다.';

  @override
  String get stickerLoadFailed => '스티커를 불러오지 못했습니다.';

  @override
  String get stickerDownloadFailed => '스티커를 받지 못했습니다.';

  @override
  String get stickerEmpty => '스티커가 없습니다.';

  @override
  String get addTemplateText => '템플릿 텍스트 추가';

  @override
  String get rotateVideo => '영상 회전';

  @override
  String get export => '내보내기';

  @override
  String get uploadShorts => 'YouTube에 업로드';

  @override
  String get uploadShortsAndTikTok => 'YouTube·TikTok에 업로드';

  @override
  String get crossPostAlsoTikTok => 'TikTok에도 게시';

  @override
  String get crossPostAlsoYouTube => 'YouTube에도 업로드';

  @override
  String get shareTileWithTikTok => 'TikTok과 함께 가능';

  @override
  String get shareTileWithYouTube => 'YouTube와 함께 가능';

  @override
  String get crossPostTikTokOk => 'TikTok에도 게시했어요';

  @override
  String get crossPostTikTokOkPrivate => 'TikTok에도 게시했어요 (나만 보기 · 앱 심사 전 제한)';

  @override
  String get crossPostYouTubeOk => 'YouTube에도 업로드했어요';

  @override
  String crossPostTikTokFailed(String message) {
    return 'YouTube는 올렸지만 TikTok 실패: $message';
  }

  @override
  String crossPostYouTubeFailed(String message) {
    return 'TikTok은 올렸지만 YouTube 실패: $message';
  }

  @override
  String get saveToGallery => '갤러리에 저장';

  @override
  String get saveToAlbum => '앨범에 저장';

  @override
  String get cancel => '취소';

  @override
  String get videoNotSelected => '동영상이 선택되지 않았습니다.';

  @override
  String videoPickError(String message) {
    return '동영상을 열 수 없습니다: $message';
  }

  @override
  String get videoPickEmpty =>
      '동영상을 열 수 없습니다. iCloud에만 있는 영상이면 사진 앱에서 먼저 다운로드한 뒤 다시 시도하세요.';

  @override
  String get permissionPhotosDenied => '사진 라이브러리 접근이 꺼져 있습니다. 설정에서 허용해 주세요.';

  @override
  String get permissionCameraDenied => '카메라 접근이 꺼져 있습니다. 설정에서 허용해 주세요.';

  @override
  String get openSettings => '설정';

  @override
  String get comingSoon => '준비 중';

  @override
  String get youtubeUploadNeedsSignIn =>
      'YouTube에 로그인한 뒤에 업로드할 수 있습니다. 로그인 연결이 아직 없어서 업로드를 시작하지 않았습니다.';

  @override
  String get trimStart => '시작 지점';

  @override
  String get trimEnd => '끝 지점';

  @override
  String get textOverlayHint => '탭 해서 텍스트 입력';

  @override
  String get uploadTitleHint => '동영상 제목';

  @override
  String get uploadDescriptionHint => '설명 (선택)';

  @override
  String get privacyPublic => '공개';

  @override
  String get privacyUnlisted => '일부 공개';

  @override
  String get privacyPrivate => '비공개';

  @override
  String get videoLoadError => '동영상을 불러올 수 없습니다.';

  @override
  String get editText => '텍스트 수정';

  @override
  String get deleteText => '삭제';

  @override
  String get deleteTextConfirm => '이 텍스트를 삭제할까요?';

  @override
  String get fontSize => '크기';

  @override
  String get textColor => '색상';

  @override
  String get textStyle => '스타일';

  @override
  String get textStyleCycle => '텍스트 스타일 변경';

  @override
  String get textTemplates => '워드아트';

  @override
  String get textTemplatePacks => '팩';

  @override
  String get textStudioTabTemplates => '텍스트';

  @override
  String get textStudioTabTextTemplates => '텍스트 템플릿';

  @override
  String get textStudioTabFonts => '글꼴';

  @override
  String get textStudioTabStyle => '스타일';

  @override
  String get textStudioTabEffects => '편집효과';

  @override
  String get textStudioTabAnimation => '애니메이션';

  @override
  String get textStudioTabBubbles => '거품';

  @override
  String get textStudioDefault => '기본';

  @override
  String get textPackSection => '텍스트 템플릿 서버';

  @override
  String get textPackUrlLabel => '팩 서버 URL';

  @override
  String get textPackUrlBody =>
      '워드아트 팩용 Vercel URL (catalog.json + Lottie). 비우면 앱 내장 팩만 사용합니다.';

  @override
  String get textPackUrlSaved => '팩 서버가 업데이트되었습니다.';

  @override
  String get textPackUrlSavePartial =>
      '저장했지만 원격 카탈로그에 연결하지 못했습니다. 내장 팩은 계속 사용할 수 있습니다.';

  @override
  String get timelineClip => '클립';

  @override
  String get timelineText => '텍스트 트랙';

  @override
  String get selectedText => '선택된 텍스트';

  @override
  String get noTextSelected => '텍스트 바를 탭하면 시간을 편집할 수 있습니다';

  @override
  String durationTotal(String duration) {
    return '전체 $duration';
  }

  @override
  String trimmedDuration(String duration) {
    return '클립 $duration';
  }

  @override
  String get save => '저장';

  @override
  String get exporting => '동영상 내보내는 중…';

  @override
  String exportMinutesLeft(int minutes) {
    return '약 $minutes분 남음';
  }

  @override
  String get exportUnderMinuteLeft => '1분 안에 끝나요';

  @override
  String get convertingVideo => '영상을 변환하는 중…';

  @override
  String get loadFailedOffline => '불러오지 못했어요. 네트워크를 확인하고 다시 시도해 주세요.';

  @override
  String get openingVideo => '영상을 여는 중…';

  @override
  String get exportSuccess => '갤러리에 저장했습니다.';

  @override
  String get exportFailed => '내보내기에 실패했습니다.';

  @override
  String exportFailedWithMessage(String message) {
    return '내보내기 실패: $message';
  }

  @override
  String get saveCancelled => '저장을 취소했습니다.';

  @override
  String get hideTimeline => '타임라인 숨기기';

  @override
  String get showTimeline => '타임라인 보기';

  @override
  String get resumeEditing => '이어서 편집';

  @override
  String resumeEditingSubtitle(int count, String updated) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '텍스트 $count개 · $updated 수정',
      zero: '텍스트 없음 · $updated 수정',
    );
    return '$_temp0';
  }

  @override
  String get draftBadge => '작성 중';

  @override
  String get startNewClip => '새 클립 만들기';

  @override
  String get exportShareHint => '공유한 뒤, 다음 클립을 만들러 돌아와 보세요.';

  @override
  String get pushDraftTitle => '클립을 이어서 완성하세요';

  @override
  String get pushDraftBody24 => '편집하던 프로젝트가 남아 있어요. EasyCut에서 이어서 작업해 보세요.';

  @override
  String get pushDraftBody72 => '아직 미완성이에요. 열고 내보내기만 하면 끝나요.';

  @override
  String get pushShareTitle => '올릴 준비 됐나요?';

  @override
  String get pushShareBody =>
      '내보낸 영상이 저장돼 있어요. YouTube·Instagram·TikTok으로 공유해 보세요.';

  @override
  String get pushCatalogTitle => '새 편집 도구';

  @override
  String get pushCatalogBody => '새로운 전환·텍스트 스타일이 추가됐어요. 다음 클립에 써 보세요.';

  @override
  String get projectsSection => '프로젝트';

  @override
  String get projectsEdit => '편집';

  @override
  String get projectsDone => '완료';

  @override
  String get deleteSelected => '삭제';

  @override
  String get noProjectsYet => '아직 프로젝트가 없습니다. 위에서 영상을 선택해 시작하세요.';

  @override
  String projectListSubtitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '텍스트 $count개',
      zero: '텍스트 없음',
    );
    return '$_temp0';
  }

  @override
  String get deleteProject => '프로젝트 삭제';

  @override
  String get deleteProjectConfirm => '이 프로젝트를 삭제할까요? 되돌릴 수 없습니다.';

  @override
  String deleteProjectsConfirm(int count) {
    return '프로젝트 $count개를 삭제할까요? 되돌릴 수 없습니다.';
  }

  @override
  String get projectNotFound => '저장된 프로젝트를 찾을 수 없습니다.';

  @override
  String get settingsTitle => '설정';

  @override
  String get settingsNotificationsSection => '알림';

  @override
  String get settingsNotificationsMasterTitle => '알림 받기';

  @override
  String get settingsNotificationsMasterBody =>
      'EasyCut 리마인더입니다. 끄면 모든 알림이 중지됩니다.';

  @override
  String get settingsNotificationsDraftTitle => '미완성 초안';

  @override
  String get settingsNotificationsDraftBody => '편집 중이던 클립을 이어서 만들도록 알려 줍니다.';

  @override
  String get settingsNotificationsShareTitle => '공유 알림';

  @override
  String get settingsNotificationsShareBody => '보내기 후 SNS에 올리도록 안내합니다.';

  @override
  String get settingsNotificationsCatalogTitle => '새 콘텐츠';

  @override
  String get settingsNotificationsCatalogBody => '새 전환·텍스트 스타일이 추가되면 알려 줍니다.';

  @override
  String get noticesTitle => '공지';

  @override
  String get noticesNewTooltip => '새 공지가 있어요';

  @override
  String get noticesEmpty => '아직 올라온 소식이 없어요.';

  @override
  String get noticesFailed => '소식을 불러오지 못했어요. 네트워크를 확인하고 다시 시도해 주세요.';

  @override
  String get settingsNotificationsNoticeTitle => '공지';

  @override
  String get settingsNotificationsNoticeBody => '앱 개선이나 문제 해결 소식을 알려 줍니다.';

  @override
  String get notificationPrefSheetTitle => '알림을 받을까요?';

  @override
  String get notificationPrefSheetBody =>
      '편집하던 영상과 새 소식을 알려 드려요. 받을 알림은 설정에서 고를 수 있어요.';

  @override
  String get notificationPrefSheetAllow => '알림 받기';

  @override
  String get notificationPrefSheetLater => '나중에';

  @override
  String get exportQualitySection => '내보내기 화질';

  @override
  String get exportQualityRecommendedTitle => '고화질';

  @override
  String get exportQualityRecommendedBody => '선명한 화질 · 적절한 파일 크기';

  @override
  String get exportQualityRecommendedBadge => '추천';

  @override
  String get exportQualityHighTitle => '최고 화질';

  @override
  String get exportQualityHighBody => '부드러운 영상 · 큰 파일 크기';

  @override
  String get exportQualitySmallerTitle => '일반 화질';

  @override
  String get exportQualitySmallerBody => '빠른 내보내기 · 작은 파일 크기';

  @override
  String get addMusic => '음악 추가';

  @override
  String get recordVoice => '녹음';

  @override
  String get startVoiceRecording => '녹음 시작';

  @override
  String get stopVoiceRecording => '정지';

  @override
  String get voiceRecordingTitle => '녹음';

  @override
  String get voiceRecordPermissionDenied => '녹음하려면 마이크 권한이 필요합니다.';

  @override
  String get voiceRecordTooShort => '녹음이 너무 짧습니다.';

  @override
  String get voiceRecordFailed => '녹음을 저장하지 못했습니다.';

  @override
  String get importMusicFile => '오디오 파일 가져오기';

  @override
  String get searchMusicHint => '저작권 없는 음악 검색';

  @override
  String get searchSfxHint => '사운드 효과 검색';

  @override
  String get musicTabMusic => '음악';

  @override
  String get musicTabSfx => '효과음';

  @override
  String get musicGenreAll => '전체';

  @override
  String get musicGenreTravel => '여행';

  @override
  String get musicGenreBeauty => '뷰티';

  @override
  String get musicGenreFashion => '패션';

  @override
  String get musicGenreHappy => '신나는';

  @override
  String get musicGenreEnergetic => '에너지';

  @override
  String get musicGenreChill => '잔잔한';

  @override
  String get musicGenreCinematic => '시네마틱';

  @override
  String get musicGenreRomantic => '로맨틱';

  @override
  String get musicGenreSports => '스포츠';

  @override
  String get musicGenreNature => '자연';

  @override
  String get musicGenreCooking => '요리';

  @override
  String get musicGenreCorporate => '비즈니스';

  @override
  String get musicGenreHipHop => '힙합';

  @override
  String get musicGenrePop => '팝';

  @override
  String get musicGenreKids => '키즈';

  @override
  String get sfxGenreWhoosh => '우시';

  @override
  String get sfxGenreTransition => '전환';

  @override
  String get sfxGenreImpact => '임팩트';

  @override
  String get sfxGenreGlitch => '글리치';

  @override
  String get sfxGenreNotification => '알림';

  @override
  String get sfxGenreGame => '게임';

  @override
  String get sfxGenreTech => '테크';

  @override
  String get sfxGenreUi => 'UI';

  @override
  String get musicCatalogAttribution =>
      '상업 이용 가능 · 저작자 표시 불필요 (Pixabay / Mixkit).';

  @override
  String get musicCatalogUnavailable =>
      '음악 목록을 불러오지 못했어요. 잠시 후 다시 시도하거나 내 파일을 가져오세요.';

  @override
  String get musicLocalOnlyHint => '기기에서 MP3, M4A, WAV 파일을 가져오세요.';

  @override
  String get musicNoResults => '검색 결과가 없습니다.';

  @override
  String musicImportFailed(String message) {
    return '음악을 추가하지 못했습니다: $message';
  }

  @override
  String get useMusicTrack => '사용';

  @override
  String get musicPreviewFailed => '미리듣기를 재생할 수 없습니다.';

  @override
  String get removeMusic => '음악 제거';

  @override
  String get retry => '다시 시도';

  @override
  String get musicCatalogSection => '음악 카탈로그';

  @override
  String get musicCatalogReady => 'Pixabay Music';

  @override
  String get musicCatalogBody => '상업 이용 가능 · 저작자 표시 불필요 (Pixabay / Mixkit).';

  @override
  String get splitVideo => '분할';

  @override
  String get transition => '전환';

  @override
  String get transitionSheetTitle => '전환 효과';

  @override
  String get transitionSheetSubtitle => '재생 위치에서 가장 가까운 컷에 적용됩니다.';

  @override
  String get transitionNone => '없음';

  @override
  String get transitionCatalogUnavailable => '전환 효과를 불러올 수 없습니다.';

  @override
  String get transitionApplied => '전환이 적용되었습니다.';

  @override
  String get transitionNeedsCuts => '전환을 추가하려면 먼저 클립을 분할하세요.';

  @override
  String get transitionDuration => '길이';

  @override
  String get splitOutOfRange => '재생 위치를 클립 안으로 옮긴 뒤 분할하세요.';

  @override
  String get splitTooShort => '각 구간은 최소 1초 이상이어야 합니다.';

  @override
  String get splitFailed => '클립을 분할하지 못했습니다.';

  @override
  String get onboardingSkip => '건너뛰기';

  @override
  String get onboardingNext => '다음';

  @override
  String get onboardingDone => '알겠어요';

  @override
  String get onboardingSplitTitle => '재생 위치에서 자르기';

  @override
  String get onboardingSplitBody => '원하는 순간으로 스크럽한 뒤 자르기를 누르면 클립이 나뉩니다.';

  @override
  String get onboardingTransitionTitle => '전환은 클립 사이에';

  @override
  String get onboardingTransitionBody =>
      '자른 뒤 타임라인에서 클립 사이 표시를 누르면 전환 효과를 넣을 수 있어요.';

  @override
  String get onboardingTextTitle => '텍스트는 화면에서 움직이세요';

  @override
  String get onboardingTextBody =>
      '텍스트를 추가한 뒤 미리보기에서 드래그하고, 핀치로 크기를 바꿔요. 나오는 타이밍은 타임라인에서 조절합니다.';

  @override
  String get onboardingDockTitle => '핸들로 미리보기 키우기';

  @override
  String get onboardingDockBody =>
      '영상과 타임라인 사이 바를 위·아래로 끌면 도구를 숨기거나 미리보기를 크게 볼 수 있어요.';

  @override
  String get onboardingReorderTitle => '길게 눌러 순서 바꾸기';

  @override
  String get onboardingReorderBody =>
      '잘린 클립을 타임라인에서 길게 누른 뒤 끌면 재생 순서를 바꿀 수 있어요.';

  @override
  String get onboardingCutTransitionTitle => '전환을 추가해 보세요';

  @override
  String get onboardingCutTransitionBody =>
      '타임라인의 전환 버튼을 눌러 클립 사이에 전환 효과를 넣어 보세요.';

  @override
  String get onboardingTextDeleteTitle => '삭제';

  @override
  String get onboardingTextDeleteBody => '빨간 ✕를 누르면 이 텍스트가 영상에서 사라져요.';

  @override
  String get onboardingTextEditTitle => '스타일 편집';

  @override
  String get onboardingTextEditBody => '연필 버튼을 누르면 템플릿·색·효과를 바꿀 수 있어요.';

  @override
  String get onboardingTextDuplicateTitle => '복제';

  @override
  String get onboardingTextDuplicateBody => '같은 텍스트를 하나 더 만들어 빠르게 배치할 수 있어요.';

  @override
  String get onboardingTextResizeTitle => '크기·회전';

  @override
  String get onboardingTextResizeBody => '모서리 핸들을 끌면 크기와 각도를 조절할 수 있어요.';

  @override
  String get onboardingTextStudioTextTitle => '텍스트';

  @override
  String get onboardingTextStudioTextBody => '기본 텍스트나 스타일 효과를 골라 적용해요.';

  @override
  String get onboardingTextStudioTemplatesTitle => '텍스트 템플릿';

  @override
  String get onboardingTextStudioTemplatesBody =>
      '레이아웃과 애니메이션이 있는 디자인을 한 번에 적용할 수 있어요.';

  @override
  String splitSuccess(String time) {
    return '$time에서 분할됨';
  }

  @override
  String get cannotDeleteLastSegment => '최소 한 개의 클립 구간은 남겨야 합니다.';

  @override
  String get undo => '실행 취소';

  @override
  String get redo => '다시 실행';

  @override
  String get uploadVisibility => '공개 범위';

  @override
  String get uploadThumbnail => '썸네일';

  @override
  String get uploadThumbnailSelect => '썸네일 선택';

  @override
  String get uploadThumbnailEdit => '썸네일 편집';

  @override
  String get uploadThumbnailAuto => '자동';

  @override
  String get uploadThumbnailFromPhoto => '사진에서 선택';

  @override
  String get thumbnailText => '글자';

  @override
  String get thumbnailLayout => '배치';

  @override
  String get thumbnailFilter => '필터';

  @override
  String get thumbnailMyPhoto => '내 사진';

  @override
  String get thumbnailPhotoFailed => '사진을 불러오지 못했어요.';

  @override
  String get thumbnailTextTitle => '제목';

  @override
  String get thumbnailTextAccent => '강조';

  @override
  String get thumbnailTextCaption => '자막';

  @override
  String get thumbnailTextBox => '상자';

  @override
  String get thumbnailLayoutFill => '꽉 채우기';

  @override
  String get thumbnailLayoutWhole => '사진 전체';

  @override
  String get thumbnailLayoutTitleBand => '위에 제목 칸';

  @override
  String get uploadPlaylist => '재생목록';

  @override
  String get uploadPlaylistNone => '재생목록에 넣지 않음';

  @override
  String get uploadPlaylistLoad => '재생목록 불러오기';

  @override
  String get uploadPlaylistEmpty => '이 채널에 재생목록이 없습니다.';

  @override
  String get uploadPlaylistFailed => '재생목록을 불러오지 못했습니다.';

  @override
  String get uploadAudience => '시청자층';

  @override
  String get uploadAudienceNotForKids => '아동용이 아님';

  @override
  String get uploadAudienceForKids => '아동용';

  @override
  String get uploadAudienceHelp => 'YouTube에 필수로 알려야 합니다. 아동용은 기능이 제한됩니다.';

  @override
  String get uploadAgeRestriction => '연령 제한';

  @override
  String get uploadAgeRestrictionHelp =>
      '18세 이상만 시청할 수 있습니다. 아동용이면 사용할 수 없습니다.';

  @override
  String get uploadMoreDetails => '더보기';

  @override
  String get uploadFewerDetails => '간략히 보기';

  @override
  String get uploadShortsCaption => '동영상 설명 추가';

  @override
  String get uploadLocation => '위치';

  @override
  String get uploadLocationHint => '장소 이름';

  @override
  String get uploadLocationNotFound => '위치를 찾지 못했습니다.';

  @override
  String get uploadRelatedVideo => '관련 동영상';

  @override
  String get uploadRelatedVideoHint => 'YouTube 링크 또는 영상 ID';

  @override
  String get uploadRelatedVideoInvalid => '관련 동영상 주소를 확인해 주세요.';

  @override
  String get uploadPaidPromotion => '유료 프로모션 및 브랜드';

  @override
  String get uploadPaidPromotionHelp =>
      '유료 제품 배치가 있으면 켜세요. 업로드할 때 YouTube에 표시됩니다.';

  @override
  String get uploadAlteredContent => 'AI 사용';

  @override
  String get uploadAlteredContentHelp => '실제처럼 보이게 바꾼 합성 영상이면 켜세요.';

  @override
  String get uploadTags => '태그';

  @override
  String get uploadTagsHint => '쉼표로 구분';

  @override
  String get exportComplete => '내보내기 완료';

  @override
  String get savedToDevice => '장치에 저장됨';

  @override
  String get shareContentTitle => '컨텐츠 공유';

  @override
  String get shareMyContent => '내 컨텐츠 공유';

  @override
  String get sharePickFromAlbumHint => '앨범에서 영상을 골라 공유하세요.';

  @override
  String get share => '공유';

  @override
  String shareAppMessage(String url) {
    return 'EasyCut으로 짧은 영상을 빠르게 편집해 보세요.\n$url';
  }

  @override
  String get exportDone => '완료';

  @override
  String get shareToYouTube => 'YouTube';

  @override
  String get shareMore => '기타';

  @override
  String get shareAppMissing => '해당 앱이 설치되어 있지 않습니다.';

  @override
  String get saveToFile => '파일에 저장';

  @override
  String get savedToFile => '파일로 저장했어요.';

  @override
  String get saveToFileFailed => '파일로 저장하지 못했어요.';

  @override
  String savedAsFile(String name) {
    return '$name 저장됨';
  }

  @override
  String get showInFinder => 'Finder에서 보기';

  @override
  String get exportFileSaveFailed =>
      '고른 폴더에 저장하지 못했어요. \'파일에 저장\'을 눌러 다시 저장해 주세요.';

  @override
  String get shareWebDragHint => 'Finder에 파일을 열어 뒀어요. 열린 웹페이지에 끌어다 놓아 올려 주세요.';

  @override
  String get shareFacebookOpened => '목록에서 Facebook을 선택해 게시를 완료하세요.';

  @override
  String get shareFacebookPosted => 'Facebook에 게시했어요';

  @override
  String get shareFacebookCancelled => 'Facebook 게시를 취소했습니다.';

  @override
  String shareFacebookFailed(String message) {
    return 'Facebook에 게시하지 못했어요. $message';
  }

  @override
  String uploadPartialFailure(String videoId, String message) {
    return '영상은 업로드되었습니다 ($videoId). 다음 단계가 실패했습니다: $message';
  }

  @override
  String get canvasRatio => '비율';

  @override
  String get canvasRatioOriginal => '원본';

  @override
  String get textColorCustom => '직접 선택';

  @override
  String get textColorDone => '완료';

  @override
  String get overlayFontBasic => '기본';

  @override
  String get overlayFontNotoSans => '노토 산스';

  @override
  String get overlayFontGaegu => '개구';

  @override
  String get overlayFontBlackHan => '블랙한';

  @override
  String get overlayFontDoHyeon => '도현';

  @override
  String get overlayFontGothicA1 => '고딕 A1';

  @override
  String get overlayFontRoboto => '로보토';

  @override
  String get overlayFontJua => '주아';

  @override
  String get overlayFontBagelFat => '베이글';

  @override
  String get overlayFontSongMyung => '송명';

  @override
  String get overlayFontHiMelody => '하이멜로디';

  @override
  String get overlayFontStylish => '스타일리시';

  @override
  String get overlayFontNanumPen => '나눔손글씨';

  @override
  String get overlayFontGasoek => '가석';

  @override
  String get overlayFontCycleHint => '글꼴 변경';

  @override
  String get textFont => 'Font';

  @override
  String projectDefaultName(int n) {
    return '프로젝트 $n';
  }

  @override
  String get projectNameTitle => '프로젝트 이름';

  @override
  String get projectNameHint => '프로젝트 이름을 입력하세요';

  @override
  String proTitle(String appName) {
    return '$appName Pro';
  }

  @override
  String get proSubtitle => '모든 효과를 풀고 더 돋보이는 클립을 만드세요.';

  @override
  String get proBenefitEffects => '모든 Pro 전환·텍스트 효과';

  @override
  String get proBenefitNoAds => '광고 없이 저장';

  @override
  String get proBenefitFuture => '새로 추가되는 Pro 기능';

  @override
  String get proSubscribe => 'Pro 시작하기';

  @override
  String get proRestore => '구매 복원';

  @override
  String get proAnnualBadge => '가장 저렴';

  @override
  String get proLegal => '구독은 자동으로 갱신되며, 스토어 계정 설정에서 언제든 해지할 수 있어요.';

  @override
  String get proStoreUnavailable => '아직 스토어가 연결되지 않았어요.';

  @override
  String get proDebugToggle => '테스트용 Pro (디버그 전용)';

  @override
  String get proActive => 'Pro 사용 중';

  @override
  String planActive(String plan) {
    return '$plan 사용 중';
  }

  @override
  String planActiveWithPeriod(String plan, String period) {
    return '$plan · $period 사용 중';
  }

  @override
  String get planCurrentSubscription => '현재 구독 중';

  @override
  String get planSwitchToAnnual => '연간으로 전환';

  @override
  String get planSwitchToMonthly => '월간으로 전환';

  @override
  String planUpgradeCta(String plan) {
    return '$plan으로 업그레이드';
  }

  @override
  String planDowngradeCta(String plan) {
    return '$plan으로 변경';
  }

  @override
  String planDowngradeHint(String current) {
    return '현재 결제 기간이 끝난 뒤에 적용됩니다. 그전까지는 $current이(가) 유지됩니다.';
  }

  @override
  String get planPeriodDowngradeBlocked => '연간에서 월간으로 바꾸려면 스토어에서 구독을 관리하세요.';

  @override
  String get planManageSubscription => '구독 관리';

  @override
  String get planUpgradeBadge => '업그레이드';

  @override
  String get planDowngradeBadge => '갱신 시 적용';

  @override
  String planUpgradeSheetTitle(String plan) {
    return '$plan으로 업그레이드';
  }

  @override
  String get planUpgradeToday => '오늘';

  @override
  String get planUpgradeAfter => '업그레이드 후';

  @override
  String get planUpgradeContinue => '계속';

  @override
  String get planUpgradeLegal =>
      '계속하면 요금제가 바로 업그레이드되고 오늘 결제됩니다. 남은 기간은 스토어에서 차감·정산됩니다. 다음 갱신부터는 새 요금이 적용됩니다.';

  @override
  String planUpgradePriceDetail(String plan, String price, String period) {
    return '$plan, $price · $period';
  }

  @override
  String get proInactive => '무료 플랜';

  @override
  String get proPurchaseFailed => '결제가 완료되지 않았어요. 다시 시도해 주세요.';

  @override
  String get proRestoreNone => '복원할 구매 내역이 없어요.';

  @override
  String proRestoreDone(String plan) {
    return '구독이 복원됐어요. 지금 $plan 이용 중이에요.';
  }

  @override
  String get proSection => '구독';

  @override
  String get premiumExportTitle => '유료 효과가 들어 있어요';

  @override
  String get premiumExportBodySubscription => '구독하면 이 효과를 그대로 넣어 저장할 수 있어요.';

  @override
  String get subscribeAndSave => '구독하고 저장';

  @override
  String get premiumExportStripPaid => '유료 효과 빼고 저장';

  @override
  String get premiumExportFreeToday => '오늘 무료로 저장 (하루 1번)';

  @override
  String get premiumExportBodyFreeToday =>
      '하루 1번은 이 효과를 그대로 넣어 무료로 저장할 수 있어요. 구독하면 언제든 저장돼요.';

  @override
  String get premiumExportFreeTodayUsed =>
      '오늘 무료 저장은 이미 썼어요. 내일 다시 1번 무료로 저장할 수 있어요.';

  @override
  String premiumExportBody(int max) {
    return '효과마다 광고를 보면 저장할 수 있어요. 광고는 최대 $max개만 보면 돼요.';
  }

  @override
  String get premiumExportWithPro => '구독하고 광고 없이 저장';

  @override
  String get premiumExportWatchAd => '광고 보고 사용';

  @override
  String premiumExportWatchAdsCount(int count, int credits) {
    return '광고 $count회 보기 (크레딧 $credits)';
  }

  @override
  String premiumExportSpendCredits(int credits, int balance) {
    return '크레딧 $credits 사용 (잔액 $balance)';
  }

  @override
  String premiumExportCreditCost(int credits, int balance) {
    return '이 내보내기는 크레딧 $credits이 필요합니다. 잔액: $balance.';
  }

  @override
  String get premiumExportStrip => '광고 안 본 유료 효과 빼고 저장';

  @override
  String get premiumExportEffectUnlocked => '사용 가능';

  @override
  String get premiumExportContinue => '이어서 저장';

  @override
  String get premiumAdNotFinished => '광고를 끝까지 봐야 이 효과를 쓸 수 있어요.';

  @override
  String get premiumAdUnavailable => '광고를 불러오지 못했어요. 한 번 더 눌러 주세요.';

  @override
  String get premiumCreditsSpendFailed => '크레딧이 부족합니다. 광고를 더 보거나 구독하세요.';

  @override
  String get loginRequiredForSubscribe => '구독하려면 로그인해 주세요.';

  @override
  String get accountSection => '계정';

  @override
  String get accountSignIn => '로그인';

  @override
  String get accountSignOut => '로그아웃';

  @override
  String accountSignedInAs(String name) {
    return '$name으로 로그인됨';
  }

  @override
  String get accountDelete => '계정 삭제';

  @override
  String get accountDeleteTitle => '계정을 삭제할까요?';

  @override
  String get accountDeleteBody =>
      '서버에 저장된 EasyCut 계정 데이터(프로필, 크레딧 연결, 푸시 등록)가 영구 삭제됩니다. App Store/Google Play 구독은 자동 해지되지 않으니 스토어에서 관리하세요. 이 작업은 되돌릴 수 없습니다.';

  @override
  String get accountDeleteConfirm => '계정 삭제';

  @override
  String get accountDeleteFailed => '계정을 삭제하지 못했습니다. 다시 로그인한 뒤 시도해 주세요.';

  @override
  String get accountDeleteNeedsRelogin => '보안을 위해 계정을 삭제하려면 다시 로그인해 주세요.';

  @override
  String proCreditsGranted(int count) {
    return '크레딧 $count개가 들어왔어요. AI 자막 같은 AI 기능에 쓸 수 있어요.';
  }

  @override
  String creditsBalanceLabel(int balance) {
    return '크레딧 $balance';
  }

  @override
  String get planPlusLabel => 'Plus';

  @override
  String get planProLabel => 'Pro';

  @override
  String get planStudioLabel => 'Studio';

  @override
  String get planBillingMonthly => '월간';

  @override
  String get planBillingAnnual => '연간';

  @override
  String get planAnnualSaveBadge => '연간 구독하면 2개월 무료';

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
    return '매월 크레딧 $credits으로 프리미엄 효과를 쓰세요.';
  }

  @override
  String planProSubtitle(int credits) {
    return 'Pro 효과와 매월 크레딧 $credits.';
  }

  @override
  String planStudioSubtitle(int credits) {
    return '헤비 크리에이터용 매월 크레딧 $credits.';
  }

  @override
  String planPlusBenefit1(int credits) {
    return '매월 크레딧 $credits 지급';
  }

  @override
  String get planPlusBenefit2 => '모든 프리미엄 전환·텍스트 효과';

  @override
  String get planPlusBenefit3 => '저장 시 크레딧 사용 · 부족하면 광고로 충전';

  @override
  String planProBenefit1(int credits) {
    return '매월 크레딧 $credits 지급';
  }

  @override
  String get planProBenefit2 => '모든 프리미엄 전환·텍스트 효과';

  @override
  String get planProBenefit3 => 'Plus보다 많은 월간 크레딧';

  @override
  String get planProBenefit4 => '저장 시 크레딧 사용 · 부족하면 광고로 충전';

  @override
  String planStudioBenefit1(int credits) {
    return '매월 크레딧 $credits 지급';
  }

  @override
  String get planStudioBenefit2 => '모든 프리미엄 전환·텍스트 효과';

  @override
  String get planStudioBenefit3 => 'Plus보다 많은 월간 크레딧';

  @override
  String get planStudioBenefit4 => 'Studio 크리에이티브 추가 기능과 새 도구 우선 이용';

  @override
  String get planStudioBenefit5 => '저장 시 크레딧 사용 · 부족하면 광고로 충전';

  @override
  String planSubscribeCta(String plan) {
    return '$plan 구독하기';
  }

  @override
  String get planChooseTitle => '요금제 선택';

  @override
  String get planCompareTitle => '요금제 비교';

  @override
  String get planComparePlusEffects => 'Plus 효과';

  @override
  String get planCompareProEffects => 'Pro 효과';

  @override
  String get planCompareAi => '더 높은 크레딧 등급';

  @override
  String get planCompareCredits => '월 크레딧';

  @override
  String get planCompareStudioExtras => 'Studio 추가 기능';

  @override
  String get proBenefitAi => 'Pro·Studio는 더 많은 월간 크레딧';

  @override
  String get uploadAccountTitle => '업로드할 YouTube 계정';

  @override
  String get uploadAccountNone => '아직 연결된 계정이 없어요';

  @override
  String get uploadAccountConnect => '계정 연결';

  @override
  String get uploadAccountSwitch => '계정 변경';

  @override
  String get uploadErrorTitle => '업로드하지 못했어요';

  @override
  String get connectErrorTitle => '계정을 연결하지 못했어요';

  @override
  String get uploadErrSuspended =>
      '이 Google 계정의 YouTube 채널이 정지되어 영상을 올릴 수 없어요. 다른 계정으로 로그인해 주세요.';

  @override
  String get uploadErrNoChannel =>
      '이 Google 계정에는 아직 YouTube 채널이 없어요. YouTube 앱에서 채널을 만든 뒤 다시 시도하거나, 다른 계정으로 로그인해 주세요.';

  @override
  String get uploadErrUploadLimit =>
      '이 채널은 오늘 올릴 수 있는 영상 수를 모두 썼어요. 24시간 뒤에 다시 시도해 주세요.';

  @override
  String get uploadErrQuota =>
      '지금은 YouTube 업로드 요청이 많아 처리하지 못했어요. 잠시 후 다시 시도해 주세요.';

  @override
  String get uploadErrAuth => '로그인이 만료됐어요. 다시 로그인해 주세요.';

  @override
  String get uploadErrPermission => 'YouTube 업로드 권한을 허용해야 영상을 올릴 수 있어요.';

  @override
  String get uploadErrNetwork => '인터넷 연결이 불안정해요. 연결을 확인하고 다시 시도해 주세요.';

  @override
  String get uploadErrUnknown => '잠시 후 다시 시도해 주세요. 문제가 계속되면 아래 코드를 알려 주세요.';

  @override
  String uploadErrCode(String code) {
    return '오류 코드: $code';
  }

  @override
  String get uploadSwitchAccountAction => '다른 계정으로 로그인';

  @override
  String uploadPartialDone(String steps) {
    return '영상은 올라갔지만 다음 설정은 적용하지 못했어요: $steps. YouTube 스튜디오에서 직접 바꿀 수 있어요.';
  }

  @override
  String get uploadStepThumbnail => '썸네일';

  @override
  String get uploadStepPlaylist => '재생목록';

  @override
  String get uploadStepAgeRestriction => '연령 제한';

  @override
  String get uploadStepLocation => '위치';

  @override
  String get uploadOk => '확인';

  @override
  String get uploadDoneTitle => 'YouTube에 올렸어요';

  @override
  String get uploadDoneProcessing =>
      'YouTube에서 처리하는 데 몇 분 걸릴 수 있어서 바로 재생되지 않을 수 있어요.';

  @override
  String get uploadDoneShortsThumbnail =>
      '쇼츠 썸네일은 YouTube 처리가 끝난 뒤 적용돼요. 그 전에는 다른 장면이 보일 수 있어요. 길면 15분쯤 걸려요. 앱을 나가도 괜찮아요.';

  @override
  String uploadDoneVisibility(String visibility) {
    return '공개 범위: $visibility';
  }

  @override
  String get uploadDoneOpen => 'YouTube에서 보기';

  @override
  String get uploadDoneCopy => '링크 복사';

  @override
  String get uploadDoneCopied => '링크를 복사했어요';

  @override
  String get uploadDoneShare => '공유';

  @override
  String get uploadDoneClose => '완료';

  @override
  String shareAppPosted(String app) {
    return '$app에 올렸어요';
  }

  @override
  String shareAppCancelled(String app) {
    return '$app 게시를 취소했어요.';
  }

  @override
  String shareAppFailed(String app, String message) {
    return '$app에 올리지 못했어요. $message';
  }

  @override
  String get tiktokUploadTitle => 'TikTok에 올리기';

  @override
  String get tiktokAccountTitle => '올릴 TikTok 계정';

  @override
  String get tiktokCaptionHint => '설명, #해시태그, @멘션';

  @override
  String get tiktokPrivacyChoose => '공개 범위를 선택하세요';

  @override
  String get tiktokPrivacyPublic => '전체 공개';

  @override
  String get tiktokPrivacyFriends => '친구 (서로 팔로우)';

  @override
  String get tiktokPrivacyFollowers => '팔로워';

  @override
  String get tiktokPrivacySelf => '나만 보기';

  @override
  String get tiktokInteractionTitle => '다른 사람이 할 수 있는 것';

  @override
  String get tiktokAllowComment => '댓글';

  @override
  String get tiktokAllowDuet => '듀엣';

  @override
  String get tiktokAllowStitch => '스티치';

  @override
  String get tiktokInteractionOff => 'TikTok 설정에서 꺼져 있어요';

  @override
  String get tiktokDisclose => '콘텐츠 공개';

  @override
  String get tiktokDiscloseHelp => '상품, 브랜드, 서비스를 홍보하는 영상이면 켜세요.';

  @override
  String get tiktokYourBrand => '내 브랜드';

  @override
  String get tiktokYourBrandHelp => '본인이나 내 사업을 홍보해요. \'홍보 콘텐츠\'로 표시돼요.';

  @override
  String get tiktokBrandedContent => '브랜드 콘텐츠';

  @override
  String get tiktokBrandedContentHelp =>
      '다른 브랜드나 제3자를 홍보해요. \'유료 파트너십\'으로 표시돼요.';

  @override
  String get tiktokDiscloseNeedOne => '하나 이상 선택해야 게시할 수 있어요.';

  @override
  String get tiktokBrandedNotPrivate => '브랜드 콘텐츠는 \'나만 보기\'로 올릴 수 없어요.';

  @override
  String tiktokConsent(String policies) {
    return '게시하면 TikTok의 $policies에 동의하게 됩니다.';
  }

  @override
  String get tiktokMusicPolicy => '음악 사용 확인';

  @override
  String get tiktokBrandPolicy => '브랜드 콘텐츠 정책';

  @override
  String get tiktokAnd => ' 및 ';

  @override
  String get tiktokPost => '게시';

  @override
  String get tiktokPostAndYouTube => 'TikTok·YouTube에 게시';

  @override
  String tiktokUploading(int percent) {
    return '업로드 중 $percent%';
  }

  @override
  String get tiktokProcessing => 'TikTok에서 처리 중…';

  @override
  String youtubeExporting(int percent) {
    return '준비 중 $percent%';
  }

  @override
  String youtubeUploading(int percent) {
    return '업로드 중 $percent%';
  }

  @override
  String get youtubeFinishing => '마무리 중…';

  @override
  String crossPostUploadingYouTube(int percent) {
    return 'YouTube $percent%';
  }

  @override
  String crossPostUploadingTikTok(int percent) {
    return 'TikTok $percent%';
  }

  @override
  String get crossPostProcessingTikTok => 'TikTok에서 처리 중…';

  @override
  String get tiktokDoneTitle => 'TikTok에 올렸어요';

  @override
  String get tiktokDoneProcessing => '프로필에 나타나기까지 몇 분 걸릴 수 있어요.';

  @override
  String get tiktokOpen => 'TikTok에서 보기';

  @override
  String get tiktokFinishInApp => 'TikTok 앱에서 마무리하기';

  @override
  String tiktokTooLong(int max) {
    return '이 계정은 $max초까지 올릴 수 있어요.';
  }

  @override
  String get tiktokConnectHelp => 'TikTok 계정을 연결하면 여기서 바로 올릴 수 있어요.';

  @override
  String get tiktokErrServer => 'TikTok 연결 설정이 아직 끝나지 않았어요. 잠시 후 다시 시도해 주세요.';

  @override
  String get tiktokErrDenied => 'TikTok 게시 권한을 허용해야 올릴 수 있어요.';

  @override
  String get tiktokErrAuth => 'TikTok 로그인이 만료됐어요. 다시 연결해 주세요.';

  @override
  String get tiktokErrPrivateOnly =>
      'EasyCut이 TikTok 심사를 통과하기 전에는 비공개 계정에서만 올릴 수 있어요. TikTok 앱 → 설정 및 개인정보 → 개인정보에서 \'비공개 계정\'을 켠 뒤 다시 시도해 주세요.';

  @override
  String get tiktokErrSpam => 'TikTok이 지금은 게시를 제한했어요. 나중에 다시 시도해 주세요.';

  @override
  String get tiktokErrBanned => '이 TikTok 계정은 지금 게시할 수 없어요. 다른 계정으로 연결해 주세요.';

  @override
  String get tiktokErrPrivacyMismatch =>
      '이 계정에서는 그 공개 범위를 쓸 수 없어요. 다른 범위를 선택해 주세요.';

  @override
  String get tiktokErrFailed => 'TikTok이 영상을 처리하지 못했어요.';

  @override
  String get tiktokSwitchAccount => '다른 계정으로 연결';

  @override
  String get gallerySystemPickerHint => '갤러리에서 사진과 동영상을 고르세요. 선택한 순서대로 추가됩니다.';

  @override
  String get gallerySystemPickerOpen => '갤러리 열기';

  @override
  String get editorExit => '나가기';

  @override
  String get editorExitConfirm => '편집을 종료하시겠습니까?';

  @override
  String get editorExitConfirmOk => '나가기';

  @override
  String get addMediaSourceTitle => '추가하기';

  @override
  String get addMediaSourceGallery => '갤러리';

  @override
  String get addMediaSourceGalleryHint => '휴대폰의 사진·동영상';

  @override
  String get addMediaSourceBackgrounds => '배경';

  @override
  String get addMediaSourceBackgroundsHint => '인트로·아웃트로용 배경 이미지';

  @override
  String get shareCatalogOffline => '네트워크에 연결되어 있지 않아 공유 목록을 불러오지 못했어요.';

  @override
  String get adNeedsNetwork => '광고를 보려면 인터넷 연결이 필요해요. 연결을 확인하고 다시 시도해 주세요.';

  @override
  String get adNeedsNetworkTitle => '네트워크 연결 없음';

  @override
  String get backgroundsOffline => '네트워크에 연결되어 있지 않아 배경을 불러오지 못했어요.';

  @override
  String get timelineAddEnding => '엔딩';

  @override
  String get timelineAutoCaptions => 'AI 자막';

  @override
  String get autoCaptionsTitle => 'AI 자동 자막';

  @override
  String get subscriptionManage => '구독 관리';

  @override
  String subscriptionManageHint(String store) {
    return '$store에서 변경하거나 해지할 수 있어요';
  }

  @override
  String subscriptionOtherStore(String device, String store) {
    return '$device($store)에서 구독했어요. 변경이나 해지는 그 기기에서 해 주세요.';
  }

  @override
  String planManagedElsewhereCta(String device) {
    return '$device에서 변경';
  }

  @override
  String subscriptionOtherStoreTitle(String device) {
    return '$device에서 구독 중';
  }

  @override
  String get autoCaptionsIntro =>
      '영상 속 말소리를 인식해서 자막을 넣어 드려요. 영상의 소리만 서버로 보내 인식하고, 저장하지 않아요.';

  @override
  String get autoCaptionsStart => '자막 만들기';

  @override
  String autoCaptionsDone(int count) {
    return '자막 $count개를 추가했어요';
  }

  @override
  String get autoCaptionsNoSpeech => '영상에서 말소리를 찾지 못했어요.';

  @override
  String get autoCaptionsFailed => '자막을 만들지 못했어요. 네트워크를 확인하고 다시 시도해 주세요.';

  @override
  String get autoCaptionsKeepOpen => '끝날 때까지 앱을 열어 두세요.';

  @override
  String get autoCaptionsLanguage => '말하는 언어';

  @override
  String get autoCaptionsLanguageAuto => '자동 감지';

  @override
  String get captionSetupTitle => '구간과 스타일';

  @override
  String get captionSetupHint => '자막을 끌어서 위치를 정하고, 누르면 스타일을 바꿀 수 있어요.';

  @override
  String captionSetupStyle(String style) {
    return '스타일: $style';
  }

  @override
  String get captionRangeAll => '전체';

  @override
  String get captionRangeFromHere => '현재 위치부터';

  @override
  String get captionRangeEarlier => '1초 앞당기기';

  @override
  String get captionRangeLater => '1초 늦추기';

  @override
  String captionRangeMaxNote(int minutes) {
    return '한 번에 최대 $minutes분까지 만들 수 있어요.';
  }

  @override
  String get autoCaptionsStyleDefault => '기본';

  @override
  String get autoCaptionsLanguageHint => '언어를 고르면 자막이 더 정확해져요.';

  @override
  String get autoCaptionsFailedRecognize => '자막을 만들지 못했어요. 다시 시도해 주세요.';

  @override
  String get autoCaptionsWatchAd => '자막 생성하는 동안 광고 시청';

  @override
  String autoCaptionsTooLong(int minutes) {
    return 'AI 자동 자막은 한 번에 $minutes분까지 만들 수 있어요. 구간을 줄인 뒤 다시 시도해 주세요.';
  }

  @override
  String get autoCaptionsAdNotFinished => '광고를 끝까지 보면 자막을 만들 수 있어요.';

  @override
  String get autoCaptionsOffline => '네트워크에 연결되어 있지 않아 자막을 만들 수 없어요.';

  @override
  String get autoCaptionsPreparing => '영상 소리 준비 중…';

  @override
  String get autoCaptionsWorking => '자막 만드는 중…';

  @override
  String get timelineEditAllTexts => '텍스트 편집';

  @override
  String get timelineVoice => '음성';

  @override
  String get textBatchEditTitle => '텍스트 편집';

  @override
  String get textBatchEditSave => '저장';

  @override
  String get textBatchHint =>
      '글은 눌러서 바로 고칠 수 있어요. 오른쪽 \'위치·스타일\' 버튼을 누르면 영상 위에서 위치, 크기, 스타일을 바꾸고 모든 텍스트에 똑같이 적용할 수 있어요.';

  @override
  String get textBatchMoveAll => '자막 위치 일괄 수정';

  @override
  String get textBatchStyleButton => '위치·스타일';

  @override
  String get textBatchEditSticker => '스티커';

  @override
  String get textBatchEditDiscardTitle => '수정한 내용을 버릴까요?';

  @override
  String get textBatchEditDiscard => '버리기';

  @override
  String get textBatchEditKeepEditing => '계속 편집';

  @override
  String get textStyleApplyToAll => '다른 자막에도 적용';

  @override
  String textBatchEditDone(int count) {
    return '텍스트 $count개를 수정했어요';
  }

  @override
  String get autoCaptionsStylePreview => '자막은 이렇게 보여요';

  @override
  String autoCaptionsCreateWithCredits(int cost, String ending) {
    String _temp0 = intl.Intl.selectLogic(ending, {
      'closed': '으로',
      'other': '로',
    });
    return '크레딧 $cost$_temp0 자막 생성';
  }

  @override
  String get autoCaptionsCreateWithAd => '광고 보고 자막 생성';

  @override
  String autoCaptionsUseCredits(int cost, int balance) {
    return '크레딧 $cost개로 만들기 ($balance개 보유)';
  }

  @override
  String get autoCaptionsSubscribeToUse => '구독하고 AI 자막 쓰기';

  @override
  String get autoCaptionsSubscribersOnly =>
      'AI 자막은 구독자 전용이에요. 구독하면 매달 크레딧이 들어와요.';

  @override
  String autoCaptionsCreditsShortSubscribed(int cost, int balance) {
    return '이번 달 크레딧이 부족해요 (필요 $cost · 잔액 $balance). 다음 달 1일에 다시 채워져요.';
  }

  @override
  String autoCaptionsCreditsShortFree(int cost, int balance) {
    return '크레딧이 부족해요 (필요 $cost · 잔액 $balance). 구독하면 매월 크레딧을 받아 광고 없이 만들 수 있어요.';
  }

  @override
  String autoCaptionsSubscribeForCredits(int credits) {
    return '구독하고 매월 $credits 받기';
  }

  @override
  String get autoCaptionsCreditsShort => '크레딧이 부족해요. 광고를 보고 만들 수 있어요.';

  @override
  String get autoCaptionsFreeUsed =>
      '이 폰에서는 무료 자막을 이미 사용했어요. 다시 눌러 다른 방법으로 만들어 주세요.';

  @override
  String get autoCaptionsRetryFree => '광고 없이 자막 만들기';

  @override
  String get autoCaptionsRetryFreeNote =>
      '지난번에 광고를 보고도 자막을 받지 못해서 이번 한 번은 광고 없이 만들어요.';

  @override
  String get autoCaptionsFirstFree => '광고 없이 바로 만들기';

  @override
  String get autoCaptionsFirstFreeNote => '첫 AI 자막은 광고 없이 만들어요.';

  @override
  String get autoCaptionsNoSpeechSaved =>
      '말소리를 찾지 못했어요. 광고 시청은 저장돼서 다음 AI 자동 자막은 광고 없이 만들 수 있어요.';

  @override
  String get autoCaptionsNoSpeechRefunded => '말소리를 찾지 못해 크레딧을 돌려드렸어요.';

  @override
  String get autoCaptionsNoSpeechFreeRun =>
      '말소리를 찾지 못했어요. 다음 AI 자동 자막 한 번은 크레딧 없이 만들 수 있어요.';

  @override
  String get autoCaptionsFailedSaved =>
      '자막을 만들지 못했어요. 광고 시청은 저장돼서 다시 시도하면 광고 없이 만들어요.';

  @override
  String get autoCaptionsCreditsShortTitle => '크레딧이 부족해요';

  @override
  String get captionKindTitle => '어떤 자막을 만들까요?';

  @override
  String get captionKindScene => 'AI가 자막 써 주기';

  @override
  String get captionKindSceneBody => '화면을 보고 써요';

  @override
  String get captionKindSpeech => '말소리 받아 적기';

  @override
  String get captionKindSpeechBody => '말한 그대로 옮겨요';

  @override
  String get captionKindSpeechSample => '오늘은 여행 첫날!';

  @override
  String get captionReviewTitle => '자막 확인';

  @override
  String get captionReviewFinish => '여기서 마치기';

  @override
  String get captionReviewDone => '완료';

  @override
  String get sceneCaptionsNoAudio => '소리가 없는 영상이라 AI가 화면을 보고 자막을 써 드려요.';

  @override
  String get sceneCaptionsPrivacy =>
      '영상 화면과 소리를 Google AI로 보낼 수 있으며, 저장하지 않아요.';

  @override
  String get sceneCaptionsTone => '말투';

  @override
  String get sceneCaptionsToneInfo => '정보형';

  @override
  String get sceneCaptionsToneMood => '감성형';

  @override
  String get sceneCaptionsToneFun => '재미형';

  @override
  String get sceneCaptionsFocus => 'AI에게 하고 싶은 말 (선택)';

  @override
  String get sceneCaptionsFocusHint => '예) 사람들의 행동 위주로';

  @override
  String get sceneCaptionsPreparing => '영상 화면 준비 중…';

  @override
  String sceneCaptionsDone(int count) {
    return '자막 $count개를 추가했어요. AI가 쓴 내용이라 사실과 다를 수 있으니 확인해 주세요.';
  }

  @override
  String get editorToolText => '텍스트';

  @override
  String get editorToolSticker => '스티커';

  @override
  String get editorToolMusic => '음악';

  @override
  String get editorToolVoice => '녹음';

  @override
  String get editorToolSplit => '분할';

  @override
  String get editorToolEdit => '편집';

  @override
  String get editorToolSpeed => '속도';

  @override
  String get editorToolDelete => '삭제';

  @override
  String get editorToolDuplicate => '복제';

  @override
  String get editorToolDuck => '말할 때 줄이기';

  @override
  String get homeNewVideo => '새 영상 편집';

  @override
  String get homeEmptyCaptionsHint => '영상만 고르면 AI가 자막을 써 줘요';

  @override
  String get homeEmptyCaptions => '내 영상에 자막 달기';

  @override
  String get homeToolFiles => '파일';

  @override
  String get homeToolRecord => '촬영';

  @override
  String get homeToolShare => '공유';

  @override
  String get homeToolCaptions => 'AI 자막';

  @override
  String get homeBannerAllInOne => '고르기만 하면 영상 완성';

  @override
  String get homeBannerCaptions => '자막은 AI가 써 줄게요';

  @override
  String get homeBannerAutoCut => '음악에 딱 맞춰 편집';

  @override
  String get homeBannerVideoTitle => '첫눈 오는 날';

  @override
  String get homeBannerVideoCaption => '목도리 꽁꽁';

  @override
  String get homeBannerTalk1 => '안녕하세요!';

  @override
  String get homeBannerTalk2 => '오늘 진짜 신나요';

  @override
  String get cameraAccessDenied =>
      '카메라 접근이 꺼져 있어요. 설정에서 카메라를 허용하면 바로 촬영할 수 있어요.';

  @override
  String get videoPickFailed =>
      '영상을 불러오지 못했어요. 다시 시도해 주세요. 계속 안 되면 다른 영상을 골라 보세요.';

  @override
  String get exportFailedRetry =>
      '내보내기에 실패했어요. 잠시 후 다시 시도해 주세요. 계속 실패하면 앱을 껐다 켠 뒤 다시 해 보세요.';

  @override
  String get icloudDownloadTitle => 'iCloud에서 받는 중';

  @override
  String get icloudDownloadBody =>
      '이 영상은 iCloud에 있어서 휴대폰으로 받고 있어요. 영상이 길면 시간이 조금 걸려요.';

  @override
  String icloudDownloadProgress(int percent) {
    return '$percent%';
  }

  @override
  String icloudDownloadProgressMany(int current, int total, int percent) {
    return '$current/$total개 · $percent%';
  }

  @override
  String get icloudDownloadFailed =>
      'iCloud에서 영상을 받지 못했어요. 인터넷 연결을 확인하고 다시 시도해 주세요.';

  @override
  String get exportSourceMissingTitle => '원본 영상을 찾을 수 없어요';

  @override
  String exportSourceMissingBody(int count) {
    return '사진 앱에서 지워졌거나 열 수 없는 영상이 $count개 있어요. 선택된 클립을 지우거나 다른 영상으로 바꾼 뒤 다시 내보내 주세요.';
  }

  @override
  String get exportSourceMissingOk => '확인';

  @override
  String get showcaseCaption1 => '웅장한 기둥이 멋져요';

  @override
  String get homeToolPhoto => '사진 편집';

  @override
  String get photoEditTitle => '사진 편집';

  @override
  String get photoToolCollage => '콜라주';

  @override
  String get photoToolCollageDesc => '여러 장을 한 장으로 모아요';

  @override
  String get photoToolCanvas => '캔버스';

  @override
  String get photoToolCanvasDesc => '사진을 원하는 비율에 맞춰요';

  @override
  String get photoToolBatch => '일괄 편집';

  @override
  String get photoToolBatchDesc => '여러 장에 같은 보정을 한 번에';

  @override
  String get photoOpenFiles => '열기';

  @override
  String get photoDropHint => '사진을 여기로 끌어다 놓아도 돼요';

  @override
  String get photoDropOnlyImages => '사진 파일만 넣을 수 있어요';

  @override
  String get photoLayout => '배치';

  @override
  String get photoRatio => '비율';

  @override
  String get photoRatioOriginal => '원본';

  @override
  String get photoSpacing => '간격';

  @override
  String get photoSpacingNone => '없음';

  @override
  String get photoSpacingThin => '좁게';

  @override
  String get photoSpacingWide => '넓게';

  @override
  String get photoBackground => '배경';

  @override
  String get photoBgBlur => '흐림';

  @override
  String get photoBgWhite => '흰색';

  @override
  String get photoBgBlack => '검정';

  @override
  String get photoCorners => '모서리';

  @override
  String get photoCornersSquare => '각지게';

  @override
  String get photoCornersRound => '둥글게';

  @override
  String get photoSize => '크기';

  @override
  String get photoFilter => '필터';

  @override
  String get photoBrightness => '밝기';

  @override
  String get photoContrast => '대비';

  @override
  String get photoSwapHint => '사진을 누르고 다른 칸을 누르면 자리가 바뀌어요';

  @override
  String get photoSaving => '저장 중…';

  @override
  String get photoSaveFailed => '저장하지 못했어요. 다시 시도해 주세요.';

  @override
  String get photoLoadFailed => '사진을 불러오지 못했어요.';

  @override
  String get photoSavedTitle => '앨범에 저장했어요';

  @override
  String get photoSavedToFileTitle => '파일로 저장했어요';

  @override
  String get photoDone => '완료';

  @override
  String get photoMakeAnother => '하나 더 만들기';

  @override
  String photoSavingProgress(int done, int total) {
    return '저장 중 $done/$total';
  }

  @override
  String photoSavedCount(int count) {
    return '사진 $count장';
  }

  @override
  String photoCollageNeedMore(int count) {
    return '콜라주는 사진을 $count장 이상 골라 주세요';
  }

  @override
  String galleryMaxReached(int count) {
    return '최대 $count장까지 고를 수 있어요';
  }

  @override
  String get photoSaveGateTitle => '사진 저장';

  @override
  String get photoSaveGateBody =>
      '광고를 보면 무료로 저장할 수 있어요. Plus 이상 구독하면 광고 없이 바로 저장돼요.';

  @override
  String get photoSaveWithAd => '광고 보고 저장';

  @override
  String get photoSaveSubscribe => '구독하고 광고 없이 저장';

  @override
  String get photoSaveAdNotFinished => '광고를 끝까지 보면 저장할 수 있어요.';

  @override
  String get photoShareTitle => '사진 공유';

  @override
  String get textBatchNarration => '음성으로 만들기';

  @override
  String get textBatchNarrationHint =>
      '글을 다 고친 뒤 눌러 주세요. 목소리가 글을 읽어서 오디오 트랙에 넣어줘요.';

  @override
  String get narrationSheetTitle => '음성으로 만들기';

  @override
  String narrationSheetIntro(int count) {
    return '텍스트 $count개를 목소리로 읽어서 오디오 트랙에 넣어요. 각 텍스트가 나오는 시점에 맞춰져요.';
  }

  @override
  String get narrationEngineDevice => '기기 음성';

  @override
  String get narrationEngineCloud => 'AI 음성';

  @override
  String get narrationEngineDeviceNote => '이 기기에 설치된 목소리로 읽어요. 기기마다 목소리가 달라요.';

  @override
  String get narrationEngineCloudNote => '사람처럼 자연스러운 AI 목소리로 읽어요.';

  @override
  String get narrationGender => '목소리';

  @override
  String get narrationGenderFemale => '여성';

  @override
  String get narrationGenderMale => '남성';

  @override
  String get narrationTone => '톤';

  @override
  String get narrationToneCalm => '차분한';

  @override
  String get narrationToneBright => '밝은';

  @override
  String get narrationToneWarm => '따뜻한';

  @override
  String get narrationToneFirm => '또렷한';

  @override
  String get narrationPreview => '미리 듣기';

  @override
  String get narrationPreviewStop => '정지';

  @override
  String get narrationPreviewFailed => '미리 듣기를 재생하지 못했어요.';

  @override
  String get narrationMake => '음성 만들기';

  @override
  String get narrationWatchAd => '광고 보고 만들기';

  @override
  String get narrationSubscribeToUse => '구독하고 AI 음성 쓰기';

  @override
  String get narrationSubscribersOnly => 'AI 음성은 구독자 전용이에요. 구독하면 매달 크레딧이 들어와요.';

  @override
  String narrationCloudLimit(int maxTexts, int maxChars, int totalChars) {
    return 'AI 음성은 한 번에 텍스트 $maxTexts개, 하나에 $maxChars자, 모두 $totalChars자까지 읽어요. 텍스트를 나누거나 기기 음성을 써 주세요.';
  }

  @override
  String get narrationNoTexts => '읽을 텍스트가 없어요';

  @override
  String get narrationProgressTitle => '음성 만드는 중';

  @override
  String narrationProgress(int done, int total) {
    return '$done / $total개 완료';
  }

  @override
  String get narrationWaiting => '요청이 많아 잠시 기다리는 중이에요…';

  @override
  String narrationDone(int count) {
    return '음성 $count개를 오디오 트랙에 넣었어요';
  }

  @override
  String get narrationFailed => '음성을 만들지 못했어요. 잠시 후 다시 시도해 주세요.';

  @override
  String get narrationNetwork => '음성을 만들지 못했어요. 네트워크를 확인하고 다시 시도해 주세요.';

  @override
  String get narrationNoVoice =>
      '이 기기에서 쓸 수 있는 음성이 없어요. 설정에서 텍스트 음성 변환(TTS)을 켜 주세요.';

  @override
  String get narrationAdNotFinished => '광고를 끝까지 보면 음성을 만들 수 있어요.';

  @override
  String get narrationOffline => '네트워크에 연결되어 있지 않아 음성을 만들 수 없어요.';

  @override
  String narrationLengthMinSec(int minutes, int seconds) {
    return '$minutes분 $seconds초';
  }

  @override
  String narrationLengthMin(int minutes) {
    return '$minutes분';
  }

  @override
  String narrationLengthSec(int seconds) {
    return '$seconds초';
  }

  @override
  String narrationEstimate(String length) {
    return '예상 길이 약 $length';
  }

  @override
  String captionsAdLimit(String length) {
    return '광고로는 영상 $length까지 만들 수 있어요. 더 길면 크레딧으로 만들어요.';
  }

  @override
  String narrationCreditsPerBlock(String length, int cost) {
    return 'AI 음성은 음성 $length마다 $cost 크레딧이에요.';
  }

  @override
  String narrationAdLimit(String length) {
    return '광고로는 음성 약 $length까지 만들 수 있어요. 더 길면 크레딧으로 만들어요.';
  }

  @override
  String get exportShortsTooLongTitle => '유튜브에 일반 동영상으로 올라가요';

  @override
  String exportShortsTooLongBody(String length) {
    return '이 영상은 $length 길이라 쇼츠(3분 이하)가 아닌 일반 동영상으로 올라가요. 세로 영상은 양옆에 여백이 생기고, 홈 화면 미리보기에서는 위아래가 잘려 보일 수 있어요. 쇼츠로 올리려면 2분 59초 이하로 줄여 주세요.';
  }

  @override
  String get exportShortsTrim => '쇼츠로 줄이기';

  @override
  String get exportShortsKeep => '그대로 내보내기';

  @override
  String get exportShortsTrimHint => '재생 위치를 2분 59초에 맞췄어요. 이 뒤를 잘라 주세요.';

  @override
  String get backgroundExportContinues =>
      '내보내기는 백그라운드에서 계속돼요. 화면의 동그라미에서 진행 상황을 볼 수 있어요.';

  @override
  String get backgroundUploadContinues =>
      '업로드는 백그라운드에서 계속돼요. 화면의 동그라미에서 진행 상황을 볼 수 있어요.';

  @override
  String get backgroundTaskBusy => '진행 중인 내보내기나 업로드가 끝나면 다시 시도해 주세요.';

  @override
  String backgroundExportRunning(int percent) {
    return '내보내는 중 $percent%';
  }

  @override
  String backgroundUploadRunning(int percent) {
    return '업로드 중 $percent%';
  }

  @override
  String get backgroundExportDone => '내보내기가 끝났어요';

  @override
  String get backgroundYouTubeDone => '유튜브에 올렸어요';

  @override
  String get backgroundTikTokDone => '틱톡에 올렸어요';

  @override
  String get backgroundExportFailed => '내보내기를 마치지 못했어요. 다시 시도해 주세요.';

  @override
  String get backgroundUploadFailed => '업로드를 마치지 못했어요. 다시 시도해 주세요.';

  @override
  String get backgroundTaskOpen => '열기';

  @override
  String get backgroundWorkExportTitle => '영상을 내보내는 중';

  @override
  String get backgroundWorkYouTubeTitle => '유튜브에 올리는 중';

  @override
  String get backgroundWorkTikTokTitle => '틱톡에 올리는 중';

  @override
  String get backgroundWorkSubtitle => '다른 앱을 써도 계속돼요';

  @override
  String get backgroundWorkHintAlways => '다른 앱을 써도 계속돼요.';

  @override
  String get backgroundWorkHintUnlocked => '다른 앱을 써도 계속돼요.\n화면을 잠그면 멈출 수 있어요.';

  @override
  String get backgroundWorkHintInApp => '다른 앱을 쓰거나 화면을 잠그면 멈출 수 있어요.';

  @override
  String get backgroundWorkPausedTitle => '잠시 멈췄어요';

  @override
  String get backgroundWorkPausedSubtitle => '앱을 열면 이어서 진행돼요';

  @override
  String textBatchLayoutApplied(int count) {
    return '텍스트 $count개에 같은 위치, 크기, 스타일을 적용했어요';
  }

  @override
  String get autoCut => '자동 컷';

  @override
  String get autoCutHint => '영상만 고르면 완성본을 만들어 줘요';

  @override
  String get autoCutThemeTitle => '어떤 느낌으로 만들까요?';

  @override
  String get autoCutEdit => '편집하기';

  @override
  String get autoCutMaking => '좋은 장면을 골라 만드는 중';

  @override
  String get autoCutAgain => '다시 만들기';

  @override
  String get autoCutChangeVideo => '영상 바꾸기';

  @override
  String get projectSave => '프로젝트 저장';

  @override
  String get projectSaved => '저장했어요. 홈에서 다시 열 수 있어요.';

  @override
  String get projectUnsavedTitle => '프로젝트를 저장할까요?';

  @override
  String get projectSaveAndExit => '저장하고 나가기';

  @override
  String get projectUnsavedExit => '저장하지 않고 나가면 사라져요.';

  @override
  String get autoCutPlay => '재생';

  @override
  String get autoCutPause => '일시정지';

  @override
  String get autoCutNoMusic => '음악을 가져오지 못해서 음악 없이 만들었어요.';

  @override
  String get autoCutNoFootage => '영상이 너무 짧아요. 1초가 넘는 영상을 골라 주세요.';

  @override
  String get autoCutFailed => '만들지 못했어요. 한 번 더 시도해 주세요.';

  @override
  String get autoCutAi => 'AI가 골라주기';

  @override
  String get autoCutAiFree => '무료';

  @override
  String get autoCutAiHint =>
      'AI가 영상을 보고 좋은 순간과 어울리는 테마를 고르고, 제목과 짧은 문구까지 넣어 줘요. 지금 만든 영상은 그대로 있어서 언제든 돌아갈 수 있어요.';

  @override
  String get autoCutAiMaking => 'AI가 영상을 보고 만드는 중';

  @override
  String get autoCutAiWatchAd => '만드는 동안 광고 시청';

  @override
  String get autoCutAiSubscribeToUse => '구독하고 AI 자동 컷 쓰기';

  @override
  String get autoCutAiSubscribersOnly =>
      'AI 자동 컷은 구독자 전용이에요. 구독하면 매달 크레딧이 들어와요.';

  @override
  String get autoCutAiFailed => 'AI가 영상을 만들지 못했어요. 한 번 더 시도해 주세요.';

  @override
  String get autoCutAiFailedSaved =>
      'AI가 영상을 만들지 못했어요. 다시 누르면 이번에는 광고 없이 만들어요.';

  @override
  String get autoCutAiOffline => 'AI에 연결하지 못했어요. 네트워크를 확인하고 다시 시도해 주세요.';

  @override
  String get autoCutAiAdNotFinished => '광고를 끝까지 보면 AI가 만든 영상을 볼 수 있어요.';

  @override
  String get autoCutAiFreeUsed =>
      '이 폰에서는 무료 AI 자동 컷을 이미 사용했어요. 다시 눌러 다른 방법으로 만들어 주세요.';

  @override
  String get allInOne => 'AI 뚝딱';

  @override
  String get allInOneHint => '영상과 사진만 고르면 AI가 완성본을 만들어 줘요';

  @override
  String get allInOneIntro => '만든 뒤에는 자유롭게 고칠 수 있어요.';

  @override
  String get allInOneEditorIntro => '직접 넣은 텍스트와 음악은 그대로 두고, 실행 취소 한 번이면 되돌아와요.';

  @override
  String get allInOneHeadline => '장면 · 제목 · 자막 · 음악까지 AI가 완성';

  @override
  String get allInOneRatioVerticalNote => '쇼츠 · 9:16';

  @override
  String get allInOneRatioOriginalNote => '찍은 그대로';

  @override
  String get allInOneRatioProjectNote => '지금 비율 그대로';

  @override
  String get allInOneVoiceFemale => '여성 목소리';

  @override
  String get allInOneVoiceMale => '남성 목소리';

  @override
  String get allInOneOnCaptions => '자막';

  @override
  String get allInOneOnMusic => '음악';

  @override
  String get allInOneOnClosing => '마무리';

  @override
  String allInOneUseCredits(int cost) {
    return '크레딧 $cost개로 만들기';
  }

  @override
  String allInOneCreditsLeft(int balance) {
    return '$balance개 보유';
  }

  @override
  String allInOneAdPerDay(int count) {
    return '하루 $count번';
  }

  @override
  String get allInOneStepLooking => '영상 살펴보기';

  @override
  String get allInOneStepListening => '말소리 듣기';

  @override
  String get allInOneStepPlanning => '장면과 자막 구성';

  @override
  String get allInOneStepSpeaking => '나레이션 만들기';

  @override
  String get allInOneStepFinishing => '마무리';

  @override
  String get allInOneLengthNote => '길이를 안 적으면 3분 이내로 만들어요.';

  @override
  String get allInOneRatioVertical => '세로';

  @override
  String get allInOneRatioOriginal => '원본';

  @override
  String get allInOneDetails => '세부 설정';

  @override
  String get allInOneWishHint => '예) 30초로 신나게, 강아지 위주로';

  @override
  String get allInOneTitleSection => '제목';

  @override
  String get allInOneTitleStays => '계속 위에 두기';

  @override
  String get allInOneTitleStart => '처음 5초만';

  @override
  String get allInOneCaptionPlace => '자막 위치';

  @override
  String get allInOnePlaceTop => '위';

  @override
  String get allInOnePlaceCenter => '가운데';

  @override
  String get allInOnePlaceBottom => '아래';

  @override
  String get allInOneAdd => '넣을 것';

  @override
  String get allInOneNarration => 'AI 나레이션';

  @override
  String get allInOneNarrationBody => '사람이 말하지 않는 구간만 읽어 줘요';

  @override
  String get allInOneSoundWords => '의성어·의태어';

  @override
  String get allInOneSoundWordsBody => '‘철썩’, ‘두근두근’ 같은 말을 화면 옆에 띄워요';

  @override
  String get allInOneSpeechBody => '사람이 하는 말을 자막으로 보여줘요';

  @override
  String get allInOneMusic => '어울리는 음악';

  @override
  String get allInOneClosing => '마무리 넣기';

  @override
  String get allInOneClosingBody => '영상이 끝나면 배경에 마무리 말을 띄우고 음악을 줄여요';

  @override
  String allInOneLongNote(String length) {
    return '$length이 넘는 영상은 AI가 전체를 훑어본 뒤 좋은 부분을 골라 만들어요.';
  }

  @override
  String allInOneTooLong(String length) {
    return '영상이 모두 합쳐 $length을 넘어서 만들 수 없어요. 영상을 줄인 뒤 다시 해 주세요.';
  }

  @override
  String get allInOneFirstFree => '무료로 만들기';

  @override
  String get allInOneFirstFreeNote => '첫 AI 뚝딱은 무료예요.';

  @override
  String get allInOneRetryFree => '무료로 다시 만들기';

  @override
  String get allInOneRetryFreeNote => '지난번에 완성하지 못해서 이번에는 무료예요.';

  @override
  String get allInOneSubscribeToUse => '구독하고 AI 뚝딱 쓰기';

  @override
  String get allInOneSubscribersOnly => 'AI 뚝딱은 구독자 전용이에요. 구독하면 매달 크레딧이 들어와요.';

  @override
  String get allInOneLooking => '영상을 살펴보는 중';

  @override
  String get allInOneListening => '말소리를 듣는 중';

  @override
  String get allInOnePlanning => 'AI가 영상을 구성하는 중';

  @override
  String get allInOneSpeaking => '나레이션을 만드는 중';

  @override
  String get allInOneFinishing => '마무리하는 중';

  @override
  String get allInOneDoneTitle => '영상이 완성됐어요';

  @override
  String get allInOneDoneUnderstood => '이해했어요';

  @override
  String get allInOneDonePlay => '영상 보기';

  @override
  String get allInOneDone => 'AI가 틀릴 수 있으니 자막을 확인해 주세요.';

  @override
  String allInOneMoveCaptions(String page, String button) {
    return '자막 위치를 모두 바꾸려면 타임라인 자막 줄의 ‘$page’에서 ‘$button’을 눌러 주세요.';
  }

  @override
  String get allInOneNoMusic => '음악은 가져오지 못했어요.';

  @override
  String get allInOneNoVoice => '나레이션은 만들지 못했어요.';

  @override
  String get allInOneNoSpeech => '말소리를 알아듣지 못해 말 자막과 나레이션은 넣지 않았어요.';

  @override
  String get allInOneFailed => 'AI가 영상을 완성하지 못했어요. 한 번 더 시도해 주세요.';

  @override
  String get allInOneFailedSaved => '영상을 완성하지 못했어요. 다음 한 번은 무료로 만들 수 있어요.';

  @override
  String get allInOneOffline => 'AI에 연결하지 못했어요. 네트워크를 확인하고 다시 시도해 주세요.';

  @override
  String get allInOneWatchAd => '광고 보고 만들기';

  @override
  String get allInOneWithAd => '광고 보고 만들기';

  @override
  String allInOneAdNote(int count) {
    return '광고로는 하루 $count번 만들 수 있어요. 만드는 동안 광고가 나와요.';
  }

  @override
  String get allInOneAdUsed => '오늘은 광고로 만들기를 다 썼어요. 내일 다시 쓸 수 있어요.';

  @override
  String get allInOneAdNotFinished => '광고를 끝까지 보면 영상을 만들 수 있어요.';

  @override
  String get allInOneFreeUsed => '이 폰에서는 무료 AI 뚝딱을 이미 사용했어요.';

  @override
  String get editorToolEffect => '효과';

  @override
  String get beatEffects => '박자 효과';

  @override
  String get effectTabLooks => '색감';

  @override
  String get effectNone => '없음';

  @override
  String autoCutSeconds(int seconds) {
    return '$seconds초';
  }

  @override
  String autoCutAboutSeconds(int seconds) {
    return '약 $seconds초';
  }

  @override
  String get homeCutVideo => '미디어 자르기';

  @override
  String get homeCutVideoHint => '자르기 · 나누기 · 음악 추출';

  @override
  String get videoCutAdd => '영상 추가';

  @override
  String get videoCutExample => '예시';

  @override
  String get videoCutExampleResult => '이렇게 저장돼요';

  @override
  String get videoCutSave => '영상 저장';

  @override
  String get videoCutSound => '음악 추출';

  @override
  String get videoCutStart => '시작';

  @override
  String get videoCutEnd => '끝';

  @override
  String get videoCutEarlier => '0.1초 앞으로';

  @override
  String get videoCutLater => '0.1초 뒤로';

  @override
  String get videoCutVideoBusy => '영상을 저장하고 있어요';

  @override
  String get videoCutSoundBusy => '음악을 추출하고 있어요';

  @override
  String get videoCutSaved => '앨범에 저장했어요. 다른 부분도 이어서 자를 수 있어요.';

  @override
  String get videoCutSoundSaved => '음악 폴더에 저장했어요.';

  @override
  String get videoCutNoSound => '소리가 없는 영상이에요.';

  @override
  String get videoCutFailed => '저장하지 못했어요. 다시 시도해 주세요.';

  @override
  String get editorToolFrame => '크롭·회전';

  @override
  String get clipFrameTurn => '90° 회전';

  @override
  String get clipFrameFree => '자유';

  @override
  String get clipFrameReset => '초기화';

  @override
  String get videoCutKeep => '남기기';

  @override
  String get videoCutRemove => '빼기';

  @override
  String get videoCutSplit => '나누기';

  @override
  String get videoCutKeepHint => '고른 구간만 남겨요. 앞뒤를 잘라낼 때 쓰세요.';

  @override
  String get videoCutRemoveHint => '고른 구간을 빼고 앞뒤를 하나로 이어요.';

  @override
  String get videoCutSplitHint => '영상을 여러 개로 나눠 따로 저장해요.';

  @override
  String get videoCutSplitHere => '여기서 나누기';

  @override
  String videoCutSplitEvery(int seconds) {
    return '$seconds초마다 나누기';
  }

  @override
  String get videoCutSplitShorter => '간격 줄이기';

  @override
  String get videoCutSplitLonger => '간격 늘리기';

  @override
  String get videoCutSplitClear => '모두 지우기';

  @override
  String videoCutSaveParts(int count) {
    return '영상 $count개 저장';
  }

  @override
  String videoCutPartBusy(int index, int count) {
    return '$count개 중 $index번째 영상을 저장하고 있어요';
  }

  @override
  String videoCutPartsSaved(int count) {
    return '영상 $count개를 앨범에 저장했어요.';
  }

  @override
  String videoCutPartsSavedFiles(int count) {
    return '영상 $count개를 폴더에 저장했어요.';
  }

  @override
  String videoCutPartsStopped(int count, int total) {
    return '$total개 중 $count개까지 저장했어요.';
  }

  @override
  String sceneDeleteTitle(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'captions': '이 장면의 자막도 삭제할까요?',
      'captionsVoice': '이 장면의 자막과 음성도 삭제할까요?',
      'texts': '이 장면의 텍스트도 삭제할까요?',
      'textsVoice': '이 장면의 텍스트와 음성도 삭제할까요?',
      'voice': '이 장면의 음성도 삭제할까요?',
      'other': '이 장면의 텍스트와 음성도 삭제할까요?',
    });
    return '$_temp0';
  }

  @override
  String sceneDeleteAll(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'captions': '자막도 삭제',
      'captionsVoice': '자막과 음성도 삭제',
      'texts': '텍스트도 삭제',
      'textsVoice': '텍스트와 음성도 삭제',
      'voice': '음성도 삭제',
      'other': '텍스트와 음성도 삭제',
    });
    return '$_temp0';
  }

  @override
  String get sceneDeleteVideo => '영상만 삭제';
}
