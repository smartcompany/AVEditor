// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get appTitle => 'EasyCut';

  @override
  String get pickFromGallery => '从相册选择';

  @override
  String get addTimelineMedia => '添加视频或照片';

  @override
  String get galleryPickerTitle => '相册';

  @override
  String get galleryPickerHint => '点按选择，点右上角图标可放大查看。';

  @override
  String get galleryBackgroundsHint => '点按即可选择。';

  @override
  String get galleryPurposeCaptions => '选择视频，AI 帮你生成字幕';

  @override
  String get galleryPurposeAllInOne => '只需选择视频，AI 帮你完成剪辑';

  @override
  String get galleryPurposeFirstFree => '首次免费';

  @override
  String get galleryKindVideos => '视频';

  @override
  String get galleryKindPhotos => '照片';

  @override
  String get galleryKindLivePhotos => '实况照片';

  @override
  String get galleryEmptyVideos => '这里没有视频。';

  @override
  String get galleryEmptyPhotos => '这里没有照片。';

  @override
  String get galleryEmptyLivePhotos => '这里没有实况照片。';

  @override
  String get galleryAlbumRecents => '最近项目';

  @override
  String get galleryAlbumRecentlySaved => '最近存储';

  @override
  String get galleryAlbumFavorites => '个人收藏';

  @override
  String get galleryAlbumSelfies => '自拍';

  @override
  String get galleryAlbumPortrait => '人像';

  @override
  String get galleryAlbumScreenshots => '截屏';

  @override
  String get galleryAlbumScreenRecordings => '屏幕录制';

  @override
  String get galleryAlbumPanoramas => '全景照片';

  @override
  String get galleryAlbumTimelapse => '延时摄影';

  @override
  String get galleryAlbumSlomo => '慢动作';

  @override
  String get galleryAlbumCinematic => '电影效果';

  @override
  String get galleryAlbumBursts => '连拍快照';

  @override
  String get galleryAlbumLongExposure => '长曝光';

  @override
  String get galleryAlbumAnimated => '动图';

  @override
  String get galleryAlbumSpatial => '空间';

  @override
  String gallerySelectedCount(int count) {
    return '已选 $count 项';
  }

  @override
  String get galleryAddSelected => '添加';

  @override
  String galleryAddSelectedCount(int count) {
    return '添加（$count）';
  }

  @override
  String get gallerySelect => '选择';

  @override
  String get galleryDeselect => '取消选择';

  @override
  String get gallerySelectToggle => '切换选择';

  @override
  String get galleryPreviewOpen => '预览';

  @override
  String get galleryPhotoPreview => '照片';

  @override
  String get galleryVideoPreview => '视频';

  @override
  String get galleryBackToGrid => '返回';

  @override
  String get galleryManageAccess => '添加媒体';

  @override
  String get galleryRetry => '重试';

  @override
  String get galleryPickWithoutAccess => '在照片选择器中选择';

  @override
  String get galleryPickWithoutAccessHint => '无需授权也能选择。只有你选中的内容会提供给应用。';

  @override
  String get galleryTabGallery => '相册';

  @override
  String get galleryTabBackgrounds => '背景';

  @override
  String get galleryBackgroundsEmpty => '暂无背景模板。';

  @override
  String galleryBackgroundsLoadFailed(String error) {
    return '无法加载背景：$error';
  }

  @override
  String get pickFromFiles => '选择视频文件';

  @override
  String get recordVideo => '拍摄视频';

  @override
  String get youtubeSignIn => 'YouTube 登录';

  @override
  String get youtubeSignedIn => '已连接 YouTube';

  @override
  String get youtubeSignOut => '退出登录';

  @override
  String get editorTitle => '编辑';

  @override
  String get addText => '添加文字';

  @override
  String get addSticker => '添加贴纸';

  @override
  String get stickerSearchHint => '搜索 Giphy 贴纸';

  @override
  String get stickerPoweredByGiphy => 'Powered by GIPHY';

  @override
  String get stickerApiKeyMissing => '未配置 Giphy API 密钥。';

  @override
  String get stickerLoadFailed => '无法加载贴纸。';

  @override
  String get stickerDownloadFailed => '无法下载该贴纸。';

  @override
  String get stickerEmpty => '未找到贴纸。';

  @override
  String get addTemplateText => '添加模板文字';

  @override
  String get rotateVideo => '旋转视频';

  @override
  String get export => '导出';

  @override
  String get uploadShorts => '上传到 YouTube';

  @override
  String get uploadShortsAndTikTok => '上传到 YouTube 和 TikTok';

  @override
  String get crossPostAlsoTikTok => '同时发布到 TikTok';

  @override
  String get crossPostAlsoYouTube => '同时上传到 YouTube';

  @override
  String get shareTileWithTikTok => '可同时发到 TikTok';

  @override
  String get shareTileWithYouTube => '可同时发到 YouTube';

  @override
  String get crossPostTikTokOk => '也已发布到 TikTok';

  @override
  String get crossPostTikTokOkPrivate => '也已发布到 TikTok（仅自己可见 · 应用审核前限制）';

  @override
  String get crossPostYouTubeOk => '也已上传到 YouTube';

  @override
  String crossPostTikTokFailed(String message) {
    return 'YouTube 已上传，但 TikTok 失败：$message';
  }

  @override
  String crossPostYouTubeFailed(String message) {
    return 'TikTok 已发布，但 YouTube 失败：$message';
  }

  @override
  String get saveToGallery => '保存到相册';

  @override
  String get saveToAlbum => '保存到相册';

  @override
  String get cancel => '取消';

  @override
  String get videoNotSelected => '未选择视频。';

  @override
  String videoPickError(String message) {
    return '无法打开视频：$message';
  }

  @override
  String get videoPickEmpty => '无法打开此视频。如果文件仍在 iCloud，请先在“照片”中下载后再试。';

  @override
  String get permissionPhotosDenied => '照片库访问已关闭，请在设置中开启。';

  @override
  String get permissionCameraDenied => '相机访问已关闭，请在设置中开启。';

  @override
  String get openSettings => '设置';

  @override
  String get comingSoon => '即将推出';

  @override
  String get youtubeUploadNeedsSignIn => '上传前需要登录 YouTube。登录尚未接通，因此没有开始上传。';

  @override
  String get trimStart => '修剪起点';

  @override
  String get trimEnd => '修剪终点';

  @override
  String get textOverlayHint => '点按输入文字';

  @override
  String get uploadTitleHint => '视频标题';

  @override
  String get uploadDescriptionHint => '描述（可选）';

  @override
  String get privacyPublic => '公开';

  @override
  String get privacyUnlisted => '不公开列出';

  @override
  String get privacyPrivate => '私密';

  @override
  String get videoLoadError => '无法加载视频。';

  @override
  String get editText => '编辑文字';

  @override
  String get deleteText => '删除';

  @override
  String get deleteTextConfirm => '删除此文字？';

  @override
  String get fontSize => '大小';

  @override
  String get textColor => '颜色';

  @override
  String get textStyle => '样式';

  @override
  String get textStyleCycle => '切换文字样式';

  @override
  String get textTemplates => '艺术字';

  @override
  String get textTemplatePacks => '素材包';

  @override
  String get textStudioTabTemplates => '文字';

  @override
  String get textStudioTabTextTemplates => '文字模板';

  @override
  String get textStudioTabFonts => '字体';

  @override
  String get textStudioTabStyle => '样式';

  @override
  String get textStudioTabEffects => '编辑效果';

  @override
  String get textStudioTabAnimation => '动画';

  @override
  String get textStudioTabBubbles => '气泡';

  @override
  String get textStudioDefault => '默认';

  @override
  String get textPackSection => '文字模板服务器';

  @override
  String get textPackUrlLabel => '素材包基础 URL';

  @override
  String get textPackUrlBody =>
      '用于艺术字素材包的 Vercel 地址（catalog.json + Lottie）。留空则仅使用内置素材。';

  @override
  String get textPackUrlSaved => '素材包服务器已更新。';

  @override
  String get textPackUrlSavePartial => '已保存，但无法连接远程目录。内置素材仍可用。';

  @override
  String get timelineClip => '片段';

  @override
  String get timelineText => '文字轨道';

  @override
  String get selectedText => '选中的文字';

  @override
  String get noTextSelected => '点击文字条可编辑时间';

  @override
  String durationTotal(String duration) {
    return '全长 $duration';
  }

  @override
  String trimmedDuration(String duration) {
    return '片段 $duration';
  }

  @override
  String get save => '保存';

  @override
  String get exporting => '正在导出视频…';

  @override
  String exportMinutesLeft(int minutes) {
    return '约剩 $minutes 分钟';
  }

  @override
  String get exportUnderMinuteLeft => '不到 1 分钟';

  @override
  String get convertingVideo => '正在转换视频…';

  @override
  String get loadFailedOffline => '加载失败。请检查网络后重试。';

  @override
  String get openingVideo => '正在打开视频…';

  @override
  String get exportSuccess => '已保存到相册。';

  @override
  String get exportFailed => '导出失败。';

  @override
  String exportFailedWithMessage(String message) {
    return '导出失败：$message';
  }

  @override
  String get saveCancelled => '已取消保存。';

  @override
  String get hideTimeline => '隐藏时间轴';

  @override
  String get showTimeline => '显示时间轴';

  @override
  String get resumeEditing => '继续编辑';

  @override
  String resumeEditingSubtitle(int count, String updated) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个文字层 · 更新于 $updated',
      zero: '无文字层 · 更新于 $updated',
    );
    return '$_temp0';
  }

  @override
  String get draftBadge => '草稿';

  @override
  String get startNewClip => '再做一个';

  @override
  String get exportShareHint => '分享后，回来再做下一条。';

  @override
  String get pushDraftTitle => '继续完成你的片段';

  @override
  String get pushDraftBody24 => '你有未完成的编辑项目。打开 EasyCut 接着做吧。';

  @override
  String get pushDraftBody72 => '还没完成——打开后导出即可。';

  @override
  String get pushShareTitle => '准备发布了吗？';

  @override
  String get pushShareBody => '导出视频已保存。分享到 YouTube、Instagram 或 TikTok。';

  @override
  String get pushCatalogTitle => '新编辑素材';

  @override
  String get pushCatalogBody => '新的转场和文字样式已上线，下一条试试吧。';

  @override
  String get projectsSection => '项目';

  @override
  String get projectsEdit => '编辑';

  @override
  String get projectsDone => '完成';

  @override
  String get deleteSelected => '删除';

  @override
  String get noProjectsYet => '还没有项目。请先在上方选择视频开始。';

  @override
  String projectListSubtitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个文字层',
      zero: '无文字层',
    );
    return '$_temp0';
  }

  @override
  String get deleteProject => '删除项目';

  @override
  String get deleteProjectConfirm => '要删除此项目吗？此操作无法撤销。';

  @override
  String deleteProjectsConfirm(int count) {
    return '要删除 $count 个项目吗？此操作无法撤销。';
  }

  @override
  String get projectNotFound => '找不到已保存的项目。';

  @override
  String get settingsTitle => '设置';

  @override
  String get settingsNotificationsSection => '通知';

  @override
  String get settingsNotificationsMasterTitle => '接收通知';

  @override
  String get settingsNotificationsMasterBody => '来自 EasyCut 的提醒。关闭后将停止全部通知。';

  @override
  String get settingsNotificationsDraftTitle => '未完成草稿';

  @override
  String get settingsNotificationsDraftBody => '提醒你继续完成中途离开的剪辑。';

  @override
  String get settingsNotificationsShareTitle => '分享提醒';

  @override
  String get settingsNotificationsShareBody => '导出后提醒你发布到社交平台。';

  @override
  String get settingsNotificationsCatalogTitle => '新内容';

  @override
  String get settingsNotificationsCatalogBody => '有新转场或文字样式时通知你。';

  @override
  String get noticesTitle => '公告';

  @override
  String get noticesNewTooltip => '有新公告';

  @override
  String get noticesEmpty => '暂无消息。';

  @override
  String get noticesFailed => '无法加载消息。请检查网络后重试。';

  @override
  String get settingsNotificationsNoticeTitle => '公告';

  @override
  String get settingsNotificationsNoticeBody => '告知应用改进和问题修复的消息。';

  @override
  String get notificationPrefSheetTitle => '要接收通知吗？';

  @override
  String get notificationPrefSheetBody => '我们会提醒你未完成的视频和最新消息。可在设置中选择要接收的通知。';

  @override
  String get notificationPrefSheetAllow => '允许通知';

  @override
  String get notificationPrefSheetLater => '稍后';

  @override
  String get exportQualitySection => '导出画质';

  @override
  String get exportQualityRecommendedTitle => '高画质';

  @override
  String get exportQualityRecommendedBody => '画面清晰 · 文件大小适中';

  @override
  String get exportQualityRecommendedBadge => '推荐';

  @override
  String get exportQualityHighTitle => '最高画质';

  @override
  String get exportQualityHighBody => '画面流畅 · 文件较大';

  @override
  String get exportQualitySmallerTitle => '标准画质';

  @override
  String get exportQualitySmallerBody => '导出快 · 文件小';

  @override
  String get addMusic => '添加音乐';

  @override
  String get recordVoice => '录音';

  @override
  String get startVoiceRecording => '开始录音';

  @override
  String get stopVoiceRecording => '停止';

  @override
  String get voiceRecordingTitle => '录音';

  @override
  String get voiceRecordPermissionDenied => '录音需要麦克风权限。';

  @override
  String get voiceRecordTooShort => '录音太短。';

  @override
  String get voiceRecordFailed => '无法保存录音。';

  @override
  String get importMusicFile => '导入音频文件';

  @override
  String get searchMusicHint => '搜索免版税音乐';

  @override
  String get searchSfxHint => '搜索音效';

  @override
  String get musicTabMusic => '音乐';

  @override
  String get musicTabSfx => '音效';

  @override
  String get musicGenreAll => '全部';

  @override
  String get musicGenreTravel => '旅行';

  @override
  String get musicGenreBeauty => '美妆';

  @override
  String get musicGenreFashion => '时尚';

  @override
  String get musicGenreHappy => '欢快';

  @override
  String get musicGenreEnergetic => '动感';

  @override
  String get musicGenreChill => '轻松';

  @override
  String get musicGenreCinematic => '电影感';

  @override
  String get musicGenreRomantic => '浪漫';

  @override
  String get musicGenreSports => '运动';

  @override
  String get musicGenreNature => '自然';

  @override
  String get musicGenreCooking => '美食';

  @override
  String get musicGenreCorporate => '商务';

  @override
  String get musicGenreHipHop => '嘻哈';

  @override
  String get musicGenrePop => '流行';

  @override
  String get musicGenreKids => '儿童';

  @override
  String get sfxGenreWhoosh => '嗖嗖';

  @override
  String get sfxGenreTransition => '转场';

  @override
  String get sfxGenreImpact => '撞击';

  @override
  String get sfxGenreGlitch => '故障';

  @override
  String get sfxGenreNotification => '通知';

  @override
  String get sfxGenreGame => '游戏';

  @override
  String get sfxGenreTech => '科技';

  @override
  String get sfxGenreUi => '界面';

  @override
  String get musicCatalogAttribution => '可商用，无需署名（Pixabay / Mixkit）。';

  @override
  String get musicCatalogUnavailable => '无法加载音乐列表。请稍后重试，或导入自己的文件。';

  @override
  String get musicLocalOnlyHint => '从设备导入 MP3、M4A 或 WAV 文件。';

  @override
  String get musicNoResults => '未找到曲目。';

  @override
  String musicImportFailed(String message) {
    return '无法添加音乐：$message';
  }

  @override
  String get useMusicTrack => '使用';

  @override
  String get musicPreviewFailed => '无法预览此曲目。';

  @override
  String get removeMusic => '移除音乐';

  @override
  String get retry => '重试';

  @override
  String get musicCatalogSection => '音乐曲库';

  @override
  String get musicCatalogReady => 'Pixabay Music';

  @override
  String get musicCatalogBody => '可商用，无需署名（Pixabay / Mixkit）。';

  @override
  String get splitVideo => '分割';

  @override
  String get transition => '转场';

  @override
  String get transitionSheetTitle => '转场效果';

  @override
  String get transitionSheetSubtitle => '应用到离播放头最近的剪辑处。';

  @override
  String get transitionNone => '无';

  @override
  String get transitionCatalogUnavailable => '无法加载转场效果。';

  @override
  String get transitionApplied => '已应用转场。';

  @override
  String get transitionNeedsCuts => '请先分割片段再添加转场。';

  @override
  String get transitionDuration => '时长';

  @override
  String get splitOutOfRange => '请将播放头移到片段内再分割。';

  @override
  String get splitTooShort => '每段至少需要 1 秒。';

  @override
  String get splitFailed => '无法分割片段。';

  @override
  String get onboardingSkip => '跳过';

  @override
  String get onboardingNext => '下一步';

  @override
  String get onboardingDone => '知道了';

  @override
  String get onboardingSplitTitle => '在播放头处分割';

  @override
  String get onboardingSplitBody => '先拖到想切的位置，再点分割即可分开片段。';

  @override
  String get onboardingTransitionTitle => '转场在片段之间';

  @override
  String get onboardingTransitionBody => '分割后，点时间线上片段之间的标记即可添加转场。';

  @override
  String get onboardingTextTitle => '在画面上移动文字';

  @override
  String get onboardingTextBody => '添加文字后，在预览区拖动；双指缩放。出现时机在时间线上调整。';

  @override
  String get onboardingDockTitle => '拖动手柄放大预览';

  @override
  String get onboardingDockBody => '上下拖动视频与时间线之间的横条，可隐藏工具或放大预览。';

  @override
  String get onboardingReorderTitle => '长按可调整顺序';

  @override
  String get onboardingReorderBody => '在时间线上长按已分割的片段并拖动，即可改变播放顺序。';

  @override
  String get onboardingCutTransitionTitle => '试着添加转场';

  @override
  String get onboardingCutTransitionBody => '点时间线上的转场按钮，在片段之间加入转场效果。';

  @override
  String get onboardingTextDeleteTitle => '删除';

  @override
  String get onboardingTextDeleteBody => '点红色 ✕ 可从视频中移除这段文字。';

  @override
  String get onboardingTextEditTitle => '编辑样式';

  @override
  String get onboardingTextEditBody => '点铅笔可更换模板、颜色和效果。';

  @override
  String get onboardingTextDuplicateTitle => '复制';

  @override
  String get onboardingTextDuplicateBody => '复制这段文字，方便快速再放一份。';

  @override
  String get onboardingTextResizeTitle => '缩放与旋转';

  @override
  String get onboardingTextResizeBody => '拖动角上手柄即可调整大小和角度。';

  @override
  String get onboardingTextStudioTextTitle => '文字';

  @override
  String get onboardingTextStudioTextBody => '选择纯文字或带样式的效果应用到文字上。';

  @override
  String get onboardingTextStudioTemplatesTitle => '文字模板';

  @override
  String get onboardingTextStudioTemplatesBody => '一键应用带布局和动画的成品设计。';

  @override
  String splitSuccess(String time) {
    return '已在 $time 分割';
  }

  @override
  String get cannotDeleteLastSegment => '至少必须保留一个片段。';

  @override
  String get undo => '撤销';

  @override
  String get redo => '重做';

  @override
  String get uploadVisibility => '公开范围';

  @override
  String get uploadThumbnail => '缩略图';

  @override
  String get uploadThumbnailSelect => '选择缩略图';

  @override
  String get uploadThumbnailEdit => '编辑缩略图';

  @override
  String get uploadThumbnailAuto => '自动';

  @override
  String get uploadThumbnailFromPhoto => '从照片选择';

  @override
  String get thumbnailText => '文字';

  @override
  String get thumbnailLayout => '布局';

  @override
  String get thumbnailFilter => '滤镜';

  @override
  String get thumbnailMyPhoto => '照片';

  @override
  String get thumbnailPhotoFailed => '无法打开照片。';

  @override
  String get thumbnailTextTitle => '标题';

  @override
  String get thumbnailTextAccent => '强调';

  @override
  String get thumbnailTextCaption => '字幕';

  @override
  String get thumbnailTextBox => '色块';

  @override
  String get thumbnailLayoutFill => '铺满';

  @override
  String get thumbnailLayoutWhole => '完整显示';

  @override
  String get thumbnailLayoutTitleBand => '顶部标题栏';

  @override
  String get uploadPlaylist => '播放列表';

  @override
  String get uploadPlaylistNone => '不加入播放列表';

  @override
  String get uploadPlaylistLoad => '加载播放列表';

  @override
  String get uploadPlaylistEmpty => '此频道没有播放列表。';

  @override
  String get uploadPlaylistFailed => '无法加载播放列表。';

  @override
  String get uploadAudience => '观众';

  @override
  String get uploadAudienceNotForKids => '非儿童向';

  @override
  String get uploadAudienceForKids => '儿童向';

  @override
  String get uploadAudienceHelp => 'YouTube 要求声明。儿童向视频功能会受限。';

  @override
  String get uploadAgeRestriction => '年龄限制';

  @override
  String get uploadAgeRestrictionHelp => '仅 18 岁以上可观看。儿童向内容不能使用。';

  @override
  String get uploadMoreDetails => '更多';

  @override
  String get uploadFewerDetails => '收起';

  @override
  String get uploadShortsCaption => '添加视频说明';

  @override
  String get uploadLocation => '位置';

  @override
  String get uploadLocationHint => '地点名称';

  @override
  String get uploadLocationNotFound => '找不到该地点。';

  @override
  String get uploadRelatedVideo => '相关视频';

  @override
  String get uploadRelatedVideoHint => 'YouTube 链接或视频 ID';

  @override
  String get uploadRelatedVideoInvalid => '请检查相关视频地址。';

  @override
  String get uploadPaidPromotion => '付费推广和品牌';

  @override
  String get uploadPaidPromotionHelp => '视频含有付费产品植入时打开。上传时会发给 YouTube。';

  @override
  String get uploadAlteredContent => 'AI 或合成内容';

  @override
  String get uploadAlteredContentHelp => '画面是逼真的合成或改动影像时打开。';

  @override
  String get uploadTags => '标签';

  @override
  String get uploadTagsHint => '用逗号分隔';

  @override
  String get exportComplete => '导出完成';

  @override
  String get savedToDevice => '已保存到设备';

  @override
  String get shareContentTitle => '分享内容';

  @override
  String get shareMyContent => '分享我的内容';

  @override
  String get sharePickFromAlbumHint => '从相册选择视频进行分享。';

  @override
  String get share => '分享';

  @override
  String shareAppMessage(String url) {
    return '用 EasyCut 快速剪辑短视频。\n$url';
  }

  @override
  String get exportDone => '完成';

  @override
  String get shareToYouTube => 'YouTube';

  @override
  String get shareMore => '更多';

  @override
  String get shareAppMissing => '未安装该应用。';

  @override
  String get saveToFile => '保存到文件';

  @override
  String get savedToFile => '已保存到文件。';

  @override
  String get saveToFileFailed => '无法保存文件。';

  @override
  String savedAsFile(String name) {
    return '已保存 $name';
  }

  @override
  String get showInFinder => '在“访达”中显示';

  @override
  String get exportFileSaveFailed => '无法保存到所选文件夹。请点按“保存到文件”重试。';

  @override
  String get shareWebDragHint => '已在访达中显示文件。请将它拖到刚打开的网页上传。';

  @override
  String get shareFacebookOpened => '请在列表中选择 Facebook 以完成发布。';

  @override
  String get shareFacebookPosted => '已发布到 Facebook';

  @override
  String get shareFacebookCancelled => '已取消 Facebook 发布。';

  @override
  String shareFacebookFailed(String message) {
    return '无法发布到 Facebook。$message';
  }

  @override
  String uploadPartialFailure(String videoId, String message) {
    return '视频已上传 ($videoId)。后续步骤失败: $message';
  }

  @override
  String get canvasRatio => '比例';

  @override
  String get canvasRatioOriginal => '原始';

  @override
  String get textColorCustom => '自定义';

  @override
  String get textColorDone => '完成';

  @override
  String get overlayFontBasic => '基础';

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
  String get overlayFontCycleHint => '更换字体';

  @override
  String get textFont => 'Font';

  @override
  String projectDefaultName(int n) {
    return '项目 $n';
  }

  @override
  String get projectNameTitle => '项目名称';

  @override
  String get projectNameHint => '输入项目名称';

  @override
  String proTitle(String appName) {
    return '$appName Pro';
  }

  @override
  String get proSubtitle => '解锁全部特效，让你的短视频更出彩。';

  @override
  String get proBenefitEffects => '全部 Pro 转场与文字特效';

  @override
  String get proBenefitNoAds => '无广告导出';

  @override
  String get proBenefitFuture => '后续新增的 Pro 功能';

  @override
  String get proSubscribe => '开始 Pro';

  @override
  String get proRestore => '恢复购买';

  @override
  String get proAnnualBadge => '最划算';

  @override
  String get proLegal => '订阅将自动续订，可随时在商店账户设置中取消。';

  @override
  String get proStoreUnavailable => '尚未连接应用商店。';

  @override
  String get proDebugToggle => '测试 Pro（仅调试）';

  @override
  String get proActive => 'Pro 已开通';

  @override
  String planActive(String plan) {
    return '$plan 已开通';
  }

  @override
  String planActiveWithPeriod(String plan, String period) {
    return '$plan · $period 已开通';
  }

  @override
  String get planCurrentSubscription => '当前方案';

  @override
  String get planSwitchToAnnual => '切换到年付';

  @override
  String get planSwitchToMonthly => '切换到月付';

  @override
  String planUpgradeCta(String plan) {
    return '升级到 $plan';
  }

  @override
  String planDowngradeCta(String plan) {
    return '改为 $plan';
  }

  @override
  String planDowngradeHint(String current) {
    return '将在当前周期结束后生效。在此之前仍保留 $current。';
  }

  @override
  String get planPeriodDowngradeBlocked => '要从年付改为月付，请在商店中管理订阅。';

  @override
  String get planManageSubscription => '管理订阅';

  @override
  String get planUpgradeBadge => '升级';

  @override
  String get planDowngradeBadge => '续订时生效';

  @override
  String planUpgradeSheetTitle(String plan) {
    return '升级到 $plan';
  }

  @override
  String get planUpgradeToday => '当前';

  @override
  String get planUpgradeAfter => '升级后';

  @override
  String get planUpgradeContinue => '继续';

  @override
  String get planUpgradeLegal => '继续将立即升级方案，并在今天扣款。当前方案剩余时长由商店折抵。下次续订起按新价格计费。';

  @override
  String planUpgradePriceDetail(String plan, String price, String period) {
    return '$plan，$price · $period';
  }

  @override
  String get proInactive => '免费版';

  @override
  String get proPurchaseFailed => '购买未完成，请重试。';

  @override
  String get proRestoreNone => '没有可恢复的购买。';

  @override
  String proRestoreDone(String plan) {
    return '订阅已恢复。您正在使用 $plan。';
  }

  @override
  String get proSection => '订阅';

  @override
  String get premiumExportTitle => '此视频包含付费特效';

  @override
  String get premiumExportBodySubscription => '订阅后即可保留这些效果保存。';

  @override
  String get subscribeAndSave => '订阅并保存';

  @override
  String get premiumExportStripPaid => '去掉付费效果后保存';

  @override
  String get premiumExportFreeToday => '今天免费保存（每天 1 次）';

  @override
  String get premiumExportBodyFreeToday => '每天可免费保存 1 次，并保留这些效果。订阅后随时都能保存。';

  @override
  String get premiumExportFreeTodayUsed => '今天的免费保存已用完，明天可再免费保存 1 次。';

  @override
  String premiumExportBody(int max) {
    return '为每个特效观看广告即可保存，最多只需看 $max 个广告。';
  }

  @override
  String get premiumExportWithPro => '订阅后无广告保存';

  @override
  String get premiumExportWatchAd => '看广告后使用';

  @override
  String premiumExportWatchAdsCount(int count, int credits) {
    return '观看 $count 次广告（$credits 积分）';
  }

  @override
  String premiumExportSpendCredits(int credits, int balance) {
    return '使用 $credits 积分（余额 $balance）';
  }

  @override
  String premiumExportCreditCost(int credits, int balance) {
    return '本次导出需要 $credits 积分。余额：$balance。';
  }

  @override
  String get premiumExportStrip => '去除未看广告的付费特效后保存';

  @override
  String get premiumExportEffectUnlocked => '已解锁';

  @override
  String get premiumExportContinue => '继续保存';

  @override
  String get premiumAdNotFinished => '完整观看广告后即可解锁此特效。';

  @override
  String get premiumAdUnavailable => '广告加载失败，请再点一次。';

  @override
  String get premiumCreditsSpendFailed => '积分不足。请继续观看广告或订阅。';

  @override
  String get loginRequiredForSubscribe => '订阅前请先登录。';

  @override
  String get accountSection => '账户';

  @override
  String get accountSignIn => '登录';

  @override
  String get accountSignOut => '退出登录';

  @override
  String accountSignedInAs(String name) {
    return '已登录为 $name';
  }

  @override
  String get accountDelete => '删除账户';

  @override
  String get accountDeleteTitle => '要删除账户吗？';

  @override
  String get accountDeleteBody =>
      '这将永久删除我们服务器上的 EasyCut 账户数据（个人资料、积分关联与推送注册）。App Store / Google Play 订阅不会自动取消，请在商店中管理。此操作无法撤销。';

  @override
  String get accountDeleteConfirm => '删除账户';

  @override
  String get accountDeleteFailed => '无法删除账户。请重新登录后再试。';

  @override
  String get accountDeleteNeedsRelogin => '出于安全考虑，删除账户前请重新登录。';

  @override
  String proCreditsGranted(int count) {
    return '已到账 $count 积分，可用于 AI 字幕等 AI 功能。';
  }

  @override
  String creditsBalanceLabel(int balance) {
    return '积分 $balance';
  }

  @override
  String get planPlusLabel => 'Plus';

  @override
  String get planProLabel => 'Pro';

  @override
  String get planStudioLabel => 'Studio';

  @override
  String get planBillingMonthly => '月付';

  @override
  String get planBillingAnnual => '年付';

  @override
  String get planAnnualSaveBadge => '选年付，相当于送 2 个月';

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
    return '每月 $credits 积分，用于高级效果。';
  }

  @override
  String planProSubtitle(int credits) {
    return '每月 $credits 积分，解锁 Pro 效果。';
  }

  @override
  String planStudioSubtitle(int credits) {
    return '重度创作者每月 $credits 积分。';
  }

  @override
  String planPlusBenefit1(int credits) {
    return '每月发放 $credits 积分';
  }

  @override
  String get planPlusBenefit2 => '全部高级转场与文字效果';

  @override
  String get planPlusBenefit3 => '导出消耗积分 · 不足时可看广告补充';

  @override
  String planProBenefit1(int credits) {
    return '每月发放 $credits 积分';
  }

  @override
  String get planProBenefit2 => '全部高级转场与文字效果';

  @override
  String get planProBenefit3 => '比 Plus 更多的每月积分';

  @override
  String get planProBenefit4 => '导出消耗积分 · 不足时可看广告补充';

  @override
  String planStudioBenefit1(int credits) {
    return '每月发放 $credits 积分';
  }

  @override
  String get planStudioBenefit2 => '全部高级转场与文字效果';

  @override
  String get planStudioBenefit3 => '比 Plus 更多的每月积分';

  @override
  String get planStudioBenefit4 => 'Studio 创作扩展与新工具优先体验';

  @override
  String get planStudioBenefit5 => '导出消耗积分 · 不足时可看广告补充';

  @override
  String planSubscribeCta(String plan) {
    return '订阅 $plan';
  }

  @override
  String get planChooseTitle => '选择方案';

  @override
  String get planCompareTitle => '方案对比';

  @override
  String get planComparePlusEffects => 'Plus 效果';

  @override
  String get planCompareProEffects => 'Pro 效果';

  @override
  String get planCompareAi => '更高积分档位';

  @override
  String get planCompareCredits => '每月积分';

  @override
  String get planCompareStudioExtras => 'Studio 附加功能';

  @override
  String get proBenefitAi => 'Pro 与 Studio 提供更多每月积分';

  @override
  String get uploadAccountTitle => '上传到的 YouTube 账号';

  @override
  String get uploadAccountNone => '尚未连接账号';

  @override
  String get uploadAccountConnect => '连接';

  @override
  String get uploadAccountSwitch => '切换';

  @override
  String get uploadErrorTitle => '无法上传';

  @override
  String get connectErrorTitle => '无法连接账号';

  @override
  String get uploadErrSuspended =>
      '此 Google 账号的 YouTube 频道已被停用，无法上传视频。请使用其他账号登录。';

  @override
  String get uploadErrNoChannel =>
      '此 Google 账号还没有 YouTube 频道。请在 YouTube 应用中创建频道后重试，或使用其他账号登录。';

  @override
  String get uploadErrUploadLimit => '此频道已达到今日上传上限，请在 24 小时后重试。';

  @override
  String get uploadErrQuota => 'YouTube 当前繁忙，暂时无法上传。请稍后重试。';

  @override
  String get uploadErrAuth => '登录已过期，请重新登录。';

  @override
  String get uploadErrPermission => '需要允许 YouTube 上传权限才能上传视频。';

  @override
  String get uploadErrNetwork => '网络连接不稳定，请检查网络后重试。';

  @override
  String get uploadErrUnknown => '请稍后重试。如果问题持续，请告诉我们下面的代码。';

  @override
  String uploadErrCode(String code) {
    return '错误代码：$code';
  }

  @override
  String get uploadSwitchAccountAction => '使用其他账号登录';

  @override
  String uploadPartialDone(String steps) {
    return '视频已上传，但以下设置未能应用：$steps。你可以在 YouTube 工作室中修改。';
  }

  @override
  String get uploadStepThumbnail => '缩略图';

  @override
  String get uploadStepPlaylist => '播放列表';

  @override
  String get uploadStepAgeRestriction => '年龄限制';

  @override
  String get uploadStepLocation => '位置';

  @override
  String get uploadOk => '确定';

  @override
  String get uploadDoneTitle => '已上传到 YouTube';

  @override
  String get uploadDoneProcessing => 'YouTube 处理可能需要几分钟，可能无法立即播放。';

  @override
  String get uploadDoneShortsThumbnail =>
      'Shorts 缩略图会在 YouTube 处理完成后生效，在此之前可能显示其他画面，最长约需 15 分钟。可以离开应用。';

  @override
  String uploadDoneVisibility(String visibility) {
    return '公开范围：$visibility';
  }

  @override
  String get uploadDoneOpen => '在 YouTube 上观看';

  @override
  String get uploadDoneCopy => '复制链接';

  @override
  String get uploadDoneCopied => '链接已复制';

  @override
  String get uploadDoneShare => '分享';

  @override
  String get uploadDoneClose => '完成';

  @override
  String shareAppPosted(String app) {
    return '已分享到 $app';
  }

  @override
  String shareAppCancelled(String app) {
    return '已取消 $app 发布。';
  }

  @override
  String shareAppFailed(String app, String message) {
    return '无法分享到 $app。$message';
  }

  @override
  String get tiktokUploadTitle => '发布到 TikTok';

  @override
  String get tiktokAccountTitle => '发布到的 TikTok 账号';

  @override
  String get tiktokCaptionHint => '说明、#话题、@提及';

  @override
  String get tiktokPrivacyChoose => '请选择谁可以观看';

  @override
  String get tiktokPrivacyPublic => '所有人';

  @override
  String get tiktokPrivacyFriends => '朋友（互相关注）';

  @override
  String get tiktokPrivacyFollowers => '粉丝';

  @override
  String get tiktokPrivacySelf => '仅自己';

  @override
  String get tiktokInteractionTitle => '允许他人';

  @override
  String get tiktokAllowComment => '评论';

  @override
  String get tiktokAllowDuet => '合拍';

  @override
  String get tiktokAllowStitch => '拼接';

  @override
  String get tiktokInteractionOff => '已在 TikTok 设置中关闭';

  @override
  String get tiktokDisclose => '披露视频内容';

  @override
  String get tiktokDiscloseHelp => '如果视频推广商品、品牌或服务，请开启。';

  @override
  String get tiktokYourBrand => '你的品牌';

  @override
  String get tiktokYourBrandHelp => '推广你自己或你的业务。将标注为“推广内容”。';

  @override
  String get tiktokBrandedContent => '品牌内容';

  @override
  String get tiktokBrandedContentHelp => '推广其他品牌或第三方。将标注为“付费合作”。';

  @override
  String get tiktokDiscloseNeedOne => '请至少选择一项才能发布。';

  @override
  String get tiktokBrandedNotPrivate => '品牌内容不能设为“仅自己”。';

  @override
  String tiktokConsent(String policies) {
    return '发布即表示你同意 TikTok 的$policies。';
  }

  @override
  String get tiktokMusicPolicy => '音乐使用确认';

  @override
  String get tiktokBrandPolicy => '品牌内容政策';

  @override
  String get tiktokAnd => '和';

  @override
  String get tiktokPost => '发布';

  @override
  String get tiktokPostAndYouTube => '发布到 TikTok 和 YouTube';

  @override
  String tiktokUploading(int percent) {
    return '正在上传 $percent%';
  }

  @override
  String get tiktokProcessing => 'TikTok 正在处理…';

  @override
  String youtubeExporting(int percent) {
    return '准备中 $percent%';
  }

  @override
  String youtubeUploading(int percent) {
    return '正在上传 $percent%';
  }

  @override
  String get youtubeFinishing => '收尾中…';

  @override
  String crossPostUploadingYouTube(int percent) {
    return 'YouTube $percent%';
  }

  @override
  String crossPostUploadingTikTok(int percent) {
    return 'TikTok $percent%';
  }

  @override
  String get crossPostProcessingTikTok => 'TikTok 正在处理…';

  @override
  String get tiktokDoneTitle => '已发布到 TikTok';

  @override
  String get tiktokDoneProcessing => '可能需要几分钟才会显示在你的主页上。';

  @override
  String get tiktokOpen => '在 TikTok 中查看';

  @override
  String get tiktokFinishInApp => '改在 TikTok 应用中完成';

  @override
  String tiktokTooLong(int max) {
    return '此账号最多可发布 $max 秒的视频。';
  }

  @override
  String get tiktokConnectHelp => '连接 TikTok 账号后即可直接在此发布。';

  @override
  String get tiktokErrServer => 'TikTok 连接尚未设置完成，请稍后重试。';

  @override
  String get tiktokErrDenied => '需要允许发布到 TikTok 才能继续。';

  @override
  String get tiktokErrAuth => 'TikTok 登录已过期，请重新连接。';

  @override
  String get tiktokErrPrivateOnly =>
      '在 EasyCut 通过 TikTok 审核之前，只能从私密账号发布。请在 TikTok 应用的“设置和隐私”→“隐私”中开启“私密账号”，然后重试。';

  @override
  String get tiktokErrSpam => 'TikTok 暂时限制了发布，请稍后重试。';

  @override
  String get tiktokErrBanned => '此 TikTok 账号目前无法发布，请换一个账号。';

  @override
  String get tiktokErrPrivacyMismatch => '此账号不能使用该公开范围，请选择其他范围。';

  @override
  String get tiktokErrFailed => 'TikTok 无法处理该视频。';

  @override
  String get tiktokSwitchAccount => '使用其他账号';

  @override
  String get gallerySystemPickerHint => '从相册选择照片和视频，将按选择顺序添加。';

  @override
  String get gallerySystemPickerOpen => '打开相册';

  @override
  String get editorExit => '退出';

  @override
  String get editorExitConfirm => '要结束编辑吗？';

  @override
  String get editorExitConfirmOk => '退出';

  @override
  String get addMediaSourceTitle => '添加';

  @override
  String get addMediaSourceGallery => '相册';

  @override
  String get addMediaSourceGalleryHint => '手机里的照片和视频';

  @override
  String get addMediaSourceBackgrounds => '背景';

  @override
  String get addMediaSourceBackgroundsHint => '片头/片尾用的背景图片';

  @override
  String get shareCatalogOffline => '未连接网络,无法加载分享选项。';

  @override
  String get adNeedsNetwork => '观看广告需要网络连接。请检查网络后重试。';

  @override
  String get adNeedsNetworkTitle => '无网络连接';

  @override
  String get backgroundsOffline => '未连接网络，无法加载背景。';

  @override
  String get timelineAddEnding => '片尾';

  @override
  String get timelineAutoCaptions => 'AI 字幕';

  @override
  String get autoCaptionsTitle => 'AI 自动字幕';

  @override
  String get subscriptionManage => '管理订阅';

  @override
  String subscriptionManageHint(String store) {
    return '可在 $store 中更改或取消';
  }

  @override
  String subscriptionOtherStore(String device, String store) {
    return '您是在 $device（$store）上订阅的。如需更改或取消，请在该设备上操作。';
  }

  @override
  String planManagedElsewhereCta(String device) {
    return '在 $device 上更改';
  }

  @override
  String subscriptionOtherStoreTitle(String device) {
    return '已在 $device 上订阅';
  }

  @override
  String get autoCaptionsIntro => '识别视频中的语音，并添加字幕。仅将音频发送到服务器进行识别，不会保存。';

  @override
  String get autoCaptionsStart => '生成字幕';

  @override
  String autoCaptionsDone(int count) {
    return '已添加 $count 条字幕';
  }

  @override
  String get autoCaptionsNoSpeech => '未在视频中找到语音。';

  @override
  String get autoCaptionsFailed => '无法生成字幕。请检查网络后重试。';

  @override
  String get autoCaptionsKeepOpen => '完成前请保持应用打开。';

  @override
  String get autoCaptionsLanguage => '说话语言';

  @override
  String get autoCaptionsLanguageAuto => '自动检测';

  @override
  String get captionSetupTitle => '范围和样式';

  @override
  String get captionSetupHint => '拖动字幕调整位置，点按即可更改样式。';

  @override
  String captionSetupStyle(String style) {
    return '样式：$style';
  }

  @override
  String get captionRangeAll => '全部';

  @override
  String get captionRangeFromHere => '从当前位置开始';

  @override
  String get captionRangeEarlier => '提前 1 秒';

  @override
  String get captionRangeLater => '延后 1 秒';

  @override
  String captionRangeMaxNote(int minutes) {
    return '每次最多可生成 $minutes 分钟。';
  }

  @override
  String get autoCaptionsStyleDefault => '基础';

  @override
  String get autoCaptionsLanguageHint => '选择语言可让字幕更准确。';

  @override
  String get autoCaptionsFailedRecognize => '无法生成字幕。请重试。';

  @override
  String get autoCaptionsWatchAd => '生成字幕期间观看广告';

  @override
  String autoCaptionsTooLong(int minutes) {
    return 'AI 自动字幕每次最多可生成 $minutes 分钟。请缩短范围后重试。';
  }

  @override
  String get autoCaptionsAdNotFinished => '看完广告即可生成字幕。';

  @override
  String get autoCaptionsOffline => '未连接网络，无法生成字幕。';

  @override
  String get autoCaptionsPreparing => '正在准备音频…';

  @override
  String get autoCaptionsWorking => '正在生成字幕…';

  @override
  String get timelineEditAllTexts => '编辑文字';

  @override
  String get timelineVoice => '语音';

  @override
  String get textBatchEditTitle => '编辑文字';

  @override
  String get textBatchEditSave => '保存';

  @override
  String get textBatchHint =>
      '点按文字即可直接修改。点按右侧的“位置和样式”，可以在视频上调整位置、大小和样式，并应用到所有文字。';

  @override
  String get textBatchMoveAll => '批量修改字幕位置';

  @override
  String get textBatchStyleButton => '位置和样式';

  @override
  String get textBatchEditSticker => '贴纸';

  @override
  String get textBatchEditDiscardTitle => '放弃所做的修改？';

  @override
  String get textBatchEditDiscard => '放弃';

  @override
  String get textBatchEditKeepEditing => '继续编辑';

  @override
  String get textStyleApplyToAll => '也应用到其他字幕';

  @override
  String textBatchEditDone(int count) {
    return '已修改 $count 条文字';
  }

  @override
  String get autoCaptionsStylePreview => '字幕将这样显示';

  @override
  String autoCaptionsCreateWithCredits(int cost, String ending) {
    return '用 $cost 积分生成字幕';
  }

  @override
  String get autoCaptionsCreateWithAd => '看广告生成字幕';

  @override
  String autoCaptionsUseCredits(int cost, int balance) {
    return '用 $cost 积分制作（现有 $balance）';
  }

  @override
  String get autoCaptionsSubscribeToUse => '订阅以使用 AI 字幕';

  @override
  String get autoCaptionsSubscribersOnly => 'AI 字幕仅限订阅用户。订阅后每月可获得积分。';

  @override
  String autoCaptionsCreditsShortSubscribed(int cost, int balance) {
    return '本月积分不足（需要 $cost · 余额 $balance）。下月 1 日补充。';
  }

  @override
  String autoCaptionsCreditsShortFree(int cost, int balance) {
    return '积分不足（需要 $cost · 余额 $balance）。订阅即可每月获得积分，免广告生成。';
  }

  @override
  String autoCaptionsSubscribeForCredits(int credits) {
    return '订阅每月获得 $credits';
  }

  @override
  String get autoCaptionsCreditsShort => '积分不足。可以观看广告来生成。';

  @override
  String get autoCaptionsFreeUsed => '此手机的免费字幕已使用过。请再次点按，选择其他方式生成。';

  @override
  String get autoCaptionsRetryFree => '免广告生成字幕';

  @override
  String get autoCaptionsRetryFreeNote => '上次看了广告却没有得到字幕，这次免广告生成。';

  @override
  String get autoCaptionsFirstFree => '免广告立即生成';

  @override
  String get autoCaptionsFirstFreeNote => '首次 AI 字幕无需看广告。';

  @override
  String get autoCaptionsNoSpeechSaved => '未找到语音。已保存本次广告观看，下次AI 自动字幕无需看广告。';

  @override
  String get autoCaptionsNoSpeechRefunded => '未找到语音，积分已退还。';

  @override
  String get autoCaptionsNoSpeechFreeRun => '未找到语音。下一次AI 自动字幕可免费生成一次。';

  @override
  String get autoCaptionsFailedSaved => '无法生成字幕。已保存本次广告观看，重试时无需看广告。';

  @override
  String get autoCaptionsCreditsShortTitle => '积分不足';

  @override
  String get captionKindTitle => '想做哪种字幕？';

  @override
  String get captionKindScene => 'AI 写字幕';

  @override
  String get captionKindSceneBody => '看画面来写';

  @override
  String get captionKindSpeech => '语音转字幕';

  @override
  String get captionKindSpeechBody => '原样记录说的话';

  @override
  String get captionKindSpeechSample => '今天是旅行第一天';

  @override
  String get captionReviewTitle => '检查字幕';

  @override
  String get captionReviewFinish => '到此完成';

  @override
  String get captionReviewDone => '完成';

  @override
  String get sceneCaptionsNoAudio => '此视频没有声音，由 AI 看画面写字幕。';

  @override
  String get sceneCaptionsPrivacy => '视频画面和声音可能会发送给 Google AI，不会保存。';

  @override
  String get sceneCaptionsTone => '语气';

  @override
  String get sceneCaptionsToneInfo => '资讯';

  @override
  String get sceneCaptionsToneMood => '文艺';

  @override
  String get sceneCaptionsToneFun => '搞笑';

  @override
  String get sceneCaptionsFocus => '想对 AI 说的话（可选）';

  @override
  String get sceneCaptionsFocusHint => '例：以人们的动作为主';

  @override
  String get sceneCaptionsPreparing => '正在准备画面…';

  @override
  String sceneCaptionsDone(int count) {
    return '已添加 $count 条字幕。内容由 AI 撰写，请核对是否属实。';
  }

  @override
  String get editorToolText => '文字';

  @override
  String get editorToolSticker => '贴纸';

  @override
  String get editorToolMusic => '音乐';

  @override
  String get editorToolVoice => '录音';

  @override
  String get editorToolSplit => '分割';

  @override
  String get editorToolEdit => '编辑';

  @override
  String get editorToolSpeed => '速度';

  @override
  String get editorToolDelete => '删除';

  @override
  String get editorToolDuplicate => '复制';

  @override
  String get editorToolDuck => '说话时降低音量';

  @override
  String get homeNewVideo => '编辑视频';

  @override
  String get homeEmptyCaptionsHint => '选好视频，AI 就会帮你写字幕';

  @override
  String get homeEmptyCaptions => '给我的视频加字幕';

  @override
  String get homeToolFiles => '文件';

  @override
  String get homeToolRecord => '拍摄';

  @override
  String get homeToolShare => '分享';

  @override
  String get homeToolCaptions => 'AI 字幕';

  @override
  String get homeBannerAllInOne => '选好素材就能成片';

  @override
  String get homeBannerCaptions => '字幕交给 AI 来写';

  @override
  String get homeBannerAutoCut => '跟着音乐自动卡点';

  @override
  String get homeBannerVideoTitle => '初雪的日子';

  @override
  String get homeBannerVideoCaption => '裹紧小围巾';

  @override
  String get homeBannerTalk1 => '大家好！';

  @override
  String get homeBannerTalk2 => '今天超开心';

  @override
  String get cameraAccessDenied => '相机权限已关闭。在设置中允许使用相机即可开始拍摄。';

  @override
  String get videoPickFailed => '无法打开视频。请重试，如果仍然失败，请选择其他视频。';

  @override
  String get exportFailedRetry => '导出失败。请稍后重试。如果一直失败，请重启应用后再试。';

  @override
  String get icloudDownloadTitle => '正在从 iCloud 下载';

  @override
  String get icloudDownloadBody => '此视频存储在 iCloud 中，正在下载到手机。较长的视频可能需要一点时间。';

  @override
  String icloudDownloadProgress(int percent) {
    return '$percent%';
  }

  @override
  String icloudDownloadProgressMany(int current, int total, int percent) {
    return '第 $current/$total 个 · $percent%';
  }

  @override
  String get icloudDownloadFailed => '无法从 iCloud 下载视频。请检查网络连接后重试。';

  @override
  String get exportSourceMissingTitle => '找不到原始视频';

  @override
  String exportSourceMissingBody(int count) {
    return '有 $count 个视频已从照片中删除或无法打开。请删除所选片段或换成其他视频后再导出。';
  }

  @override
  String get exportSourceMissingOk => '确定';

  @override
  String get showcaseCaption1 => '亚美尼亚唯一的希腊罗马式神庙';

  @override
  String get homeToolPhoto => '照片编辑';

  @override
  String get photoEditTitle => '照片编辑';

  @override
  String get photoToolCollage => '拼图';

  @override
  String get photoToolCollageDesc => '把多张照片合成一张';

  @override
  String get photoToolCanvas => '画布';

  @override
  String get photoToolCanvasDesc => '把照片调整为任意比例';

  @override
  String get photoToolBatch => '批量编辑';

  @override
  String get photoToolBatchDesc => '一次给多张照片同样的调整';

  @override
  String get photoOpenFiles => '打开';

  @override
  String get photoDropHint => '也可以把照片拖到这里';

  @override
  String get photoDropOnlyImages => '只能添加照片文件';

  @override
  String get photoLayout => '布局';

  @override
  String get photoRatio => '比例';

  @override
  String get photoRatioOriginal => '原图';

  @override
  String get photoSpacing => '间距';

  @override
  String get photoSpacingNone => '无';

  @override
  String get photoSpacingThin => '窄';

  @override
  String get photoSpacingWide => '宽';

  @override
  String get photoBackground => '背景';

  @override
  String get photoBgBlur => '模糊';

  @override
  String get photoBgWhite => '白色';

  @override
  String get photoBgBlack => '黑色';

  @override
  String get photoCorners => '边角';

  @override
  String get photoCornersSquare => '直角';

  @override
  String get photoCornersRound => '圆角';

  @override
  String get photoSize => '大小';

  @override
  String get photoFilter => '滤镜';

  @override
  String get photoBrightness => '亮度';

  @override
  String get photoContrast => '对比度';

  @override
  String get photoSwapHint => '点一张照片，再点另一个格子即可交换';

  @override
  String get photoSaving => '正在保存…';

  @override
  String get photoSaveFailed => '保存失败，请重试。';

  @override
  String get photoLoadFailed => '无法加载照片。';

  @override
  String get photoSavedTitle => '已保存到相册';

  @override
  String get photoSavedToFileTitle => '已保存为文件';

  @override
  String get photoDone => '完成';

  @override
  String get photoMakeAnother => '再做一张';

  @override
  String photoSavingProgress(int done, int total) {
    return '正在保存 $done/$total';
  }

  @override
  String photoSavedCount(int count) {
    return '$count 张照片';
  }

  @override
  String photoCollageNeedMore(int count) {
    return '拼图需要至少选择 $count 张照片';
  }

  @override
  String galleryMaxReached(int count) {
    return '最多可选 $count 张';
  }

  @override
  String get photoSaveGateTitle => '保存照片';

  @override
  String get photoSaveGateBody => '观看广告即可免费保存。订阅 Plus 及以上即可无广告直接保存。';

  @override
  String get photoSaveWithAd => '看广告后保存';

  @override
  String get photoSaveSubscribe => '订阅后无广告保存';

  @override
  String get photoSaveAdNotFinished => '看完广告即可保存。';

  @override
  String get photoShareTitle => '分享照片';

  @override
  String get textBatchNarration => '转为语音';

  @override
  String get textBatchNarrationHint => '改好文字后再点按。语音会朗读文字并添加为音频。';

  @override
  String get narrationSheetTitle => '转为语音';

  @override
  String narrationSheetIntro(int count) {
    return '用语音朗读 $count 条文字并添加到音轨，与每条文字的出现时间对齐。';
  }

  @override
  String get narrationEngineDevice => '设备语音';

  @override
  String get narrationEngineCloud => 'AI 语音';

  @override
  String get narrationEngineDeviceNote => '使用此设备上安装的语音朗读，不同设备的声音会有所不同。';

  @override
  String get narrationEngineCloudNote => '使用自然逼真的 AI 语音朗读。';

  @override
  String get narrationGender => '声音';

  @override
  String get narrationGenderFemale => '女声';

  @override
  String get narrationGenderMale => '男声';

  @override
  String get narrationTone => '语气';

  @override
  String get narrationToneCalm => '沉稳';

  @override
  String get narrationToneBright => '明亮';

  @override
  String get narrationToneWarm => '温暖';

  @override
  String get narrationToneFirm => '清晰';

  @override
  String get narrationPreview => '试听';

  @override
  String get narrationPreviewStop => '停止';

  @override
  String get narrationPreviewFailed => '无法播放试听。';

  @override
  String get narrationMake => '生成语音';

  @override
  String get narrationWatchAd => '观看广告后生成';

  @override
  String get narrationSubscribeToUse => '订阅以使用 AI 语音';

  @override
  String get narrationSubscribersOnly => 'AI 语音仅限订阅用户使用。订阅后每月可获得点数。';

  @override
  String narrationCloudLimit(int maxTexts, int maxChars, int totalChars) {
    return 'AI 语音一次最多朗读 $maxTexts 条文字，每条 $maxChars 字，总共 $totalChars 字。请拆分文字或使用设备语音。';
  }

  @override
  String get narrationNoTexts => '没有可朗读的文字';

  @override
  String get narrationProgressTitle => '正在生成语音';

  @override
  String narrationProgress(int done, int total) {
    return '已完成 $done / $total';
  }

  @override
  String get narrationWaiting => '当前请求较多，请稍候…';

  @override
  String narrationDone(int count) {
    return '已将 $count 段语音添加到音轨';
  }

  @override
  String get narrationFailed => '无法生成语音，请稍后重试。';

  @override
  String get narrationNetwork => '无法生成语音。请检查网络后重试。';

  @override
  String get narrationNoVoice => '此设备上没有可用的语音。请在设置中开启文字转语音（TTS）。';

  @override
  String get narrationAdNotFinished => '看完广告即可生成语音。';

  @override
  String get narrationOffline => '未连接网络，无法生成语音。';

  @override
  String narrationLengthMinSec(int minutes, int seconds) {
    return '$minutes分$seconds秒';
  }

  @override
  String narrationLengthMin(int minutes) {
    return '$minutes分钟';
  }

  @override
  String narrationLengthSec(int seconds) {
    return '$seconds秒';
  }

  @override
  String narrationEstimate(String length) {
    return '预计时长约 $length';
  }

  @override
  String captionsAdLimit(String length) {
    return '观看广告最多可处理 $length 的视频，更长的需使用点数。';
  }

  @override
  String narrationCreditsPerBlock(String length, int cost) {
    return 'AI 语音每 $length 语音消耗 $cost 点数。';
  }

  @override
  String narrationAdLimit(String length) {
    return '观看广告最多可生成约 $length 的语音，更长的需使用点数。';
  }

  @override
  String get exportShortsTooLongTitle => '将作为 YouTube 普通视频发布';

  @override
  String exportShortsTooLongBody(String length) {
    return '此视频时长 $length，会作为普通视频发布，而不是 Shorts（3 分钟以内）。竖屏视频两侧会有留边，首页预览可能会裁掉上下部分。若要作为 Shorts 发布，请缩短到 2:59 以内。';
  }

  @override
  String get exportShortsTrim => '缩短为 Shorts';

  @override
  String get exportShortsKeep => '仍然导出';

  @override
  String get exportShortsTrimHint => '已将播放位置移到 2:59，请剪掉之后的部分。';

  @override
  String get backgroundExportContinues => '导出会在后台继续进行。可通过屏幕上的圆圈查看进度。';

  @override
  String get backgroundUploadContinues => '上传会在后台继续进行。可通过屏幕上的圆圈查看进度。';

  @override
  String get backgroundTaskBusy => '请在当前的导出或上传完成后再试。';

  @override
  String backgroundExportRunning(int percent) {
    return '正在导出 $percent%';
  }

  @override
  String backgroundUploadRunning(int percent) {
    return '正在上传 $percent%';
  }

  @override
  String get backgroundExportDone => '导出完成';

  @override
  String get backgroundYouTubeDone => '已发布到 YouTube';

  @override
  String get backgroundTikTokDone => '已发布到 TikTok';

  @override
  String get backgroundExportFailed => '导出未能完成，请重试。';

  @override
  String get backgroundUploadFailed => '上传未能完成，请重试。';

  @override
  String get backgroundTaskOpen => '打开';

  @override
  String get backgroundWorkExportTitle => '正在导出视频';

  @override
  String get backgroundWorkYouTubeTitle => '正在发布到 YouTube';

  @override
  String get backgroundWorkTikTokTitle => '正在发布到 TikTok';

  @override
  String get backgroundWorkSubtitle => '使用其他应用时也会继续';

  @override
  String get backgroundWorkHintAlways => '使用其他应用时也会继续。';

  @override
  String get backgroundWorkHintUnlocked => '使用其他应用时也会继续。\n锁定屏幕可能会暂停。';

  @override
  String get backgroundWorkHintInApp => '使用其他应用或锁定屏幕可能会暂停。';

  @override
  String get backgroundWorkPausedTitle => '已暂停';

  @override
  String get backgroundWorkPausedSubtitle => '打开应用即可继续';

  @override
  String textBatchLayoutApplied(int count) {
    return '已将相同的位置、大小和样式应用到 $count 条文字';
  }

  @override
  String get autoCut => '自动剪辑';

  @override
  String get autoCutHint => '选好视频就能自动成片';

  @override
  String get autoCutThemeTitle => '选择主题';

  @override
  String get autoCutEdit => '去编辑';

  @override
  String get autoCutMaking => '正在挑选精彩画面';

  @override
  String get autoCutAgain => '重新生成';

  @override
  String get autoCutChangeVideo => '更换视频';

  @override
  String get projectSave => '保存项目';

  @override
  String get projectSaved => '已保存，可在首页再次打开。';

  @override
  String get projectUnsavedTitle => '要保存此项目吗？';

  @override
  String get projectSaveAndExit => '保存并退出';

  @override
  String get projectUnsavedExit => '不保存就退出，它将会消失。';

  @override
  String get autoCutPlay => '播放';

  @override
  String get autoCutPause => '暂停';

  @override
  String get autoCutNoMusic => '无法获取音乐，已生成无配乐版本。';

  @override
  String get autoCutNoFootage => '视频太短，请选择1秒以上的视频。';

  @override
  String get autoCutFailed => '生成失败，请再试一次。';

  @override
  String get autoCutAi => 'AI 帮你选';

  @override
  String get autoCutAiFree => '免费';

  @override
  String get autoCutAiHint =>
      'AI 会看你的视频，挑出精彩瞬间和合适的主题，还会加上标题和短句。现在的视频会保留，随时可以切回来。';

  @override
  String get autoCutAiMaking => 'AI 正在看视频并制作';

  @override
  String get autoCutAiWatchAd => '制作时观看广告';

  @override
  String get autoCutAiSubscribeToUse => '订阅后使用 AI 自动剪辑';

  @override
  String get autoCutAiSubscribersOnly => 'AI 自动剪辑仅限订阅用户使用。订阅后每月都会获得积分。';

  @override
  String get autoCutAiFailed => 'AI 没能做出视频，请再试一次。';

  @override
  String get autoCutAiFailedSaved => 'AI 没能做出视频。再点一次，这次无需看广告。';

  @override
  String get autoCutAiOffline => '无法连接到 AI，请检查网络后重试。';

  @override
  String get autoCutAiAdNotFinished => '看完广告即可查看 AI 制作的视频。';

  @override
  String get autoCutAiFreeUsed => '这部手机已用过免费的 AI 自动剪辑。请再点一次，用其他方式制作。';

  @override
  String get allInOne => 'AI 一键成片';

  @override
  String get allInOneHint => '只需选择视频和照片，AI 就能做出成片';

  @override
  String get allInOneIntro => '完成后可以随意修改。';

  @override
  String get allInOneEditorIntro => '你添加的文字和音乐会保留，撤销一次即可恢复。';

  @override
  String get allInOneHeadline => '画面、标题、字幕、音乐，AI 全部完成';

  @override
  String get allInOneRatioVerticalNote => '短视频 · 9:16';

  @override
  String get allInOneRatioOriginalNote => '保持拍摄比例';

  @override
  String get allInOneRatioProjectNote => '保持当前比例';

  @override
  String get allInOneVoiceFemale => '女声';

  @override
  String get allInOneVoiceMale => '男声';

  @override
  String get allInOneOnCaptions => '字幕';

  @override
  String get allInOneOnMusic => '音乐';

  @override
  String get allInOneOnClosing => '结尾';

  @override
  String allInOneUseCredits(int cost) {
    return '用 $cost 积分制作';
  }

  @override
  String allInOneCreditsLeft(int balance) {
    return '现有 $balance';
  }

  @override
  String allInOneAdPerDay(int count) {
    return '每天 $count 次';
  }

  @override
  String get allInOneStepLooking => '浏览视频';

  @override
  String get allInOneStepListening => '识别说话声';

  @override
  String get allInOneStepPlanning => '编排画面和字幕';

  @override
  String get allInOneStepSpeaking => '制作旁白';

  @override
  String get allInOneStepFinishing => '收尾';

  @override
  String get allInOneLengthNote => '不写时长时，成片控制在 3 分钟以内。';

  @override
  String get allInOneRatioVertical => '竖屏';

  @override
  String get allInOneRatioOriginal => '原始';

  @override
  String get allInOneDetails => '更多设置';

  @override
  String get allInOneWishHint => '例：30秒，欢快一点，以狗狗为主';

  @override
  String get allInOneTitleSection => '标题';

  @override
  String get allInOneTitleStays => '一直显示在上方';

  @override
  String get allInOneTitleStart => '仅前 5 秒';

  @override
  String get allInOneCaptionPlace => '字幕位置';

  @override
  String get allInOnePlaceTop => '上';

  @override
  String get allInOnePlaceCenter => '中';

  @override
  String get allInOnePlaceBottom => '下';

  @override
  String get allInOneAdd => '添加内容';

  @override
  String get allInOneNarration => 'AI 旁白';

  @override
  String get allInOneNarrationBody => '只在没有人说话的部分朗读';

  @override
  String get allInOneSoundWords => '拟声词';

  @override
  String get allInOneSoundWordsBody => '在画面旁弹出“哗啦”“扑通”这样的词';

  @override
  String get allInOneSpeechBody => '把人说的话显示为字幕';

  @override
  String get allInOneMusic => '合适的音乐';

  @override
  String get allInOneClosing => '结尾寄语';

  @override
  String get allInOneClosingBody => '视频结束时在背景上显示结束语，音乐渐弱';

  @override
  String allInOneLongNote(String length) {
    return '超过$length的视频，AI 会先浏览全部内容，再挑选精彩部分制作。';
  }

  @override
  String allInOneTooLong(String length) {
    return '视频总长超过$length，无法制作。请缩短后再试。';
  }

  @override
  String get allInOneFirstFree => '免费制作';

  @override
  String get allInOneFirstFreeNote => '首次使用 AI 一键成片免费。';

  @override
  String get allInOneRetryFree => '免费重新制作';

  @override
  String get allInOneRetryFreeNote => '上次没有完成，所以这次免费。';

  @override
  String get allInOneSubscribeToUse => '订阅后使用 AI 一键成片';

  @override
  String get allInOneSubscribersOnly => 'AI 一键成片仅限订阅用户。订阅后每月会获得积分。';

  @override
  String get allInOneLooking => '正在浏览视频';

  @override
  String get allInOneListening => '正在识别说话声';

  @override
  String get allInOnePlanning => 'AI 正在编排视频';

  @override
  String get allInOneSpeaking => '正在制作旁白';

  @override
  String get allInOneFinishing => '正在收尾';

  @override
  String get allInOneDoneTitle => '视频已完成';

  @override
  String get allInOneDoneUnderstood => '知道了';

  @override
  String get allInOneDonePlay => '观看视频';

  @override
  String get allInOneDone => 'AI 可能出错，请检查字幕。';

  @override
  String allInOneMoveCaptions(String page, String button) {
    return '要一次移动所有字幕，请在时间轴字幕行的“$page”中点按“$button”。';
  }

  @override
  String get allInOneNoMusic => '未能获取音乐。';

  @override
  String get allInOneNoVoice => '未能制作旁白。';

  @override
  String get allInOneNoSpeech => '未能识别说话声，因此没有语音字幕和旁白。';

  @override
  String get allInOneFailed => 'AI 未能完成视频，请再试一次。';

  @override
  String get allInOneFailedSaved => '未能完成视频。下一次可以免费制作。';

  @override
  String get allInOneOffline => '无法连接 AI。请检查网络后重试。';

  @override
  String get allInOneWatchAd => '看广告制作';

  @override
  String get allInOneWithAd => '看广告制作';

  @override
  String allInOneAdNote(int count) {
    return '每天可通过看广告制作 $count 次。制作时会播放广告。';
  }

  @override
  String get allInOneAdUsed => '今天的广告制作次数已用完，明天可再次使用。';

  @override
  String get allInOneAdNotFinished => '看完广告即可制作视频。';

  @override
  String get allInOneFreeUsed => '这部手机已用过免费的 AI 一键成片。';

  @override
  String get editorToolEffect => '特效';

  @override
  String get beatEffects => '节拍特效';

  @override
  String get effectTabLooks => '滤镜';

  @override
  String get effectNone => '无';

  @override
  String autoCutSeconds(int seconds) {
    return '$seconds秒';
  }

  @override
  String autoCutAboutSeconds(int seconds) {
    return '约$seconds秒';
  }

  @override
  String get homeCutVideo => '音视频截取';

  @override
  String get homeCutVideoHint => '截取 · 分割 · 提取音乐';

  @override
  String get videoCutAdd => '添加视频';

  @override
  String get videoCutExample => '示例';

  @override
  String get videoCutExampleResult => '保存的效果';

  @override
  String get videoCutSave => '保存视频';

  @override
  String get videoCutSound => '提取音乐';

  @override
  String get videoCutStart => '开始';

  @override
  String get videoCutEnd => '结束';

  @override
  String get videoCutEarlier => '提前0.1秒';

  @override
  String get videoCutLater => '延后0.1秒';

  @override
  String get videoCutVideoBusy => '正在保存视频';

  @override
  String get videoCutSoundBusy => '正在提取音乐';

  @override
  String get videoCutSaved => '已保存到相册。可以继续截取其他片段。';

  @override
  String get videoCutSoundSaved => '已保存到音乐文件夹。';

  @override
  String get videoCutNoSound => '该视频没有声音。';

  @override
  String get videoCutFailed => '保存失败，请重试。';

  @override
  String get editorToolFrame => '裁剪旋转';

  @override
  String get clipFrameTurn => '旋转90°';

  @override
  String get clipFrameFree => '自由';

  @override
  String get clipFrameReset => '重置';

  @override
  String get videoCutKeep => '保留';

  @override
  String get videoCutRemove => '删除';

  @override
  String get videoCutSplit => '分割';

  @override
  String get videoCutKeepHint => '只保留所选片段。';

  @override
  String get videoCutRemoveHint => '删除所选片段，并连接前后部分。';

  @override
  String get videoCutSplitHint => '将视频分成多个并分别保存。';

  @override
  String get videoCutSplitHere => '在此分割';

  @override
  String videoCutSplitEvery(int seconds) {
    return '每$seconds秒分割';
  }

  @override
  String get videoCutSplitShorter => '缩短间隔';

  @override
  String get videoCutSplitLonger => '延长间隔';

  @override
  String get videoCutSplitClear => '全部清除';

  @override
  String videoCutSaveParts(int count) {
    return '保存$count个视频';
  }

  @override
  String videoCutPartBusy(int index, int count) {
    return '正在保存第$index个，共$count个';
  }

  @override
  String videoCutPartsSaved(int count) {
    return '已将$count个视频保存到相册。';
  }

  @override
  String videoCutPartsSavedFiles(int count) {
    return '已将$count个视频保存到文件夹。';
  }

  @override
  String videoCutPartsStopped(int count, int total) {
    return '已保存$total个中的$count个。';
  }

  @override
  String sceneDeleteTitle(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'captions': '要同时删除此场景的字幕吗？',
      'captionsVoice': '要同时删除此场景的字幕和语音吗？',
      'texts': '要同时删除此场景的文字吗？',
      'textsVoice': '要同时删除此场景的文字和语音吗？',
      'voice': '要同时删除此场景的语音吗？',
      'other': '要同时删除此场景的文字和语音吗？',
    });
    return '$_temp0';
  }

  @override
  String sceneDeleteAll(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'captions': '同时删除字幕',
      'captionsVoice': '同时删除字幕和语音',
      'texts': '同时删除文字',
      'textsVoice': '同时删除文字和语音',
      'voice': '同时删除语音',
      'other': '同时删除文字和语音',
    });
    return '$_temp0';
  }

  @override
  String get sceneDeleteVideo => '仅删除视频';
}
