// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Japanese (`ja`).
class AppLocalizationsJa extends AppLocalizations {
  AppLocalizationsJa([String locale = 'ja']) : super(locale);

  @override
  String get appTitle => 'EasyCut';

  @override
  String get pickFromGallery => 'ギャラリーから選択';

  @override
  String get addTimelineMedia => '動画または写真を追加';

  @override
  String get galleryPickerTitle => 'ギャラリー';

  @override
  String get galleryPickerHint => 'タップで選択、右上のアイコンで拡大表示。';

  @override
  String get galleryBackgroundsHint => 'タップで選択できます。';

  @override
  String get galleryPurposeCaptions => '動画を選ぶとAIが字幕を作ります';

  @override
  String get galleryPurposeAllInOne => '動画を選ぶだけでAIが仕上げます';

  @override
  String get galleryPurposeFirstFree => '初回無料';

  @override
  String get galleryKindVideos => 'ビデオ';

  @override
  String get galleryKindPhotos => '写真';

  @override
  String get galleryKindLivePhotos => 'Live Photos';

  @override
  String get galleryEmptyVideos => 'ここにはビデオがありません。';

  @override
  String get galleryEmptyPhotos => 'ここには写真がありません。';

  @override
  String get galleryEmptyLivePhotos => 'ここにはLive Photosがありません。';

  @override
  String get galleryAlbumRecents => '最近の項目';

  @override
  String get galleryAlbumRecentlySaved => '最近保存した項目';

  @override
  String get galleryAlbumFavorites => 'お気に入り';

  @override
  String get galleryAlbumSelfies => 'セルフィー';

  @override
  String get galleryAlbumPortrait => 'ポートレート';

  @override
  String get galleryAlbumScreenshots => 'スクリーンショット';

  @override
  String get galleryAlbumScreenRecordings => '画面収録';

  @override
  String get galleryAlbumPanoramas => 'パノラマ';

  @override
  String get galleryAlbumTimelapse => 'タイムラプス';

  @override
  String get galleryAlbumSlomo => 'スローモーション';

  @override
  String get galleryAlbumCinematic => 'シネマティック';

  @override
  String get galleryAlbumBursts => 'バースト';

  @override
  String get galleryAlbumLongExposure => '長時間露光';

  @override
  String get galleryAlbumAnimated => 'アニメーション';

  @override
  String get galleryAlbumSpatial => '空間';

  @override
  String gallerySelectedCount(int count) {
    return '$count件選択中';
  }

  @override
  String get galleryAddSelected => '追加';

  @override
  String galleryAddSelectedCount(int count) {
    return '追加（$count）';
  }

  @override
  String get gallerySelect => '選択';

  @override
  String get galleryDeselect => '選択解除';

  @override
  String get gallerySelectToggle => '選択を切り替え';

  @override
  String get galleryPreviewOpen => 'プレビュー';

  @override
  String get galleryPhotoPreview => '写真';

  @override
  String get galleryVideoPreview => '動画';

  @override
  String get galleryBackToGrid => '戻る';

  @override
  String get galleryManageAccess => 'メディアを追加';

  @override
  String get galleryRetry => '再試行';

  @override
  String get galleryPickWithoutAccess => '写真ピッカーで選ぶ';

  @override
  String get galleryPickWithoutAccessHint =>
      'アクセスを許可しなくても選べます。選んだ項目だけがアプリに渡されます。';

  @override
  String get galleryTabGallery => 'ギャラリー';

  @override
  String get galleryTabBackgrounds => '背景';

  @override
  String get galleryBackgroundsEmpty => '背景テンプレートがありません。';

  @override
  String galleryBackgroundsLoadFailed(String error) {
    return '背景を読み込めませんでした: $error';
  }

  @override
  String get pickFromFiles => '動画ファイルを選択';

  @override
  String get recordVideo => '動画を撮影';

  @override
  String get youtubeSignIn => 'YouTubeにログイン';

  @override
  String get youtubeSignedIn => 'YouTube接続済み';

  @override
  String get youtubeSignOut => 'ログアウト';

  @override
  String get editorTitle => '編集';

  @override
  String get addText => 'テキストを追加';

  @override
  String get addSticker => 'ステッカーを追加';

  @override
  String get stickerSearchHint => 'Giphyステッカーを検索';

  @override
  String get stickerPoweredByGiphy => 'Powered by GIPHY';

  @override
  String get stickerApiKeyMissing => 'Giphy APIキーが設定されていません。';

  @override
  String get stickerLoadFailed => 'ステッカーを読み込めませんでした。';

  @override
  String get stickerDownloadFailed => 'ステッカーをダウンロードできませんでした。';

  @override
  String get stickerEmpty => 'ステッカーがありません。';

  @override
  String get addTemplateText => 'テンプレートテキストを追加';

  @override
  String get rotateVideo => '動画を回転';

  @override
  String get export => '書き出し';

  @override
  String get uploadShorts => 'YouTubeにアップロード';

  @override
  String get uploadShortsAndTikTok => 'YouTubeとTikTokにアップロード';

  @override
  String get crossPostAlsoTikTok => 'TikTokにも投稿';

  @override
  String get crossPostAlsoYouTube => 'YouTubeにもアップロード';

  @override
  String get shareTileWithTikTok => 'TikTokと同時投稿可';

  @override
  String get shareTileWithYouTube => 'YouTubeと同時投稿可';

  @override
  String get crossPostTikTokOk => 'TikTokにも投稿しました';

  @override
  String get crossPostTikTokOkPrivate => 'TikTokにも投稿しました（自分のみ・審査前の制限）';

  @override
  String get crossPostYouTubeOk => 'YouTubeにもアップロードしました';

  @override
  String crossPostTikTokFailed(String message) {
    return 'YouTubeは完了、TikTokは失敗: $message';
  }

  @override
  String crossPostYouTubeFailed(String message) {
    return 'TikTokは完了、YouTubeは失敗: $message';
  }

  @override
  String get saveToGallery => 'ギャラリーに保存';

  @override
  String get saveToAlbum => 'アルバムに保存';

  @override
  String get cancel => 'キャンセル';

  @override
  String get videoNotSelected => '動画が選択されていません。';

  @override
  String videoPickError(String message) {
    return '動画を開けませんでした: $message';
  }

  @override
  String get videoPickEmpty =>
      '動画を開けませんでした。iCloud上のみの動画は、写真アプリでダウンロードしてから再度お試しください。';

  @override
  String get permissionPhotosDenied => '写真ライブラリへのアクセスがオフです。設定で許可してください。';

  @override
  String get permissionCameraDenied => 'カメラへのアクセスがオフです。設定で許可してください。';

  @override
  String get openSettings => '設定';

  @override
  String get comingSoon => '準備中';

  @override
  String get youtubeUploadNeedsSignIn =>
      'アップロードするにはYouTubeにログインしてください。ログイン接続はまだ準備中のため、アップロードは開始しません。';

  @override
  String get trimStart => '開始位置';

  @override
  String get trimEnd => '終了位置';

  @override
  String get textOverlayHint => 'タップして入力';

  @override
  String get uploadTitleHint => '動画タイトル';

  @override
  String get uploadDescriptionHint => '説明（任意）';

  @override
  String get privacyPublic => '公開';

  @override
  String get privacyUnlisted => '限定公開';

  @override
  String get privacyPrivate => '非公開';

  @override
  String get videoLoadError => '動画を読み込めませんでした。';

  @override
  String get editText => 'テキストを編集';

  @override
  String get deleteText => '削除';

  @override
  String get deleteTextConfirm => 'このテキストを削除しますか？';

  @override
  String get fontSize => 'サイズ';

  @override
  String get textColor => '色';

  @override
  String get textStyle => 'スタイル';

  @override
  String get textStyleCycle => 'テキストスタイルを切り替え';

  @override
  String get textTemplates => 'ワードアート';

  @override
  String get textTemplatePacks => 'パック';

  @override
  String get textStudioTabTemplates => 'テキスト';

  @override
  String get textStudioTabTextTemplates => 'テキストテンプレート';

  @override
  String get textStudioTabFonts => 'フォント';

  @override
  String get textStudioTabStyle => 'スタイル';

  @override
  String get textStudioTabEffects => '編集効果';

  @override
  String get textStudioTabAnimation => 'アニメーション';

  @override
  String get textStudioTabBubbles => '吹き出し';

  @override
  String get textStudioDefault => '基本';

  @override
  String get textPackSection => 'テキストテンプレートサーバー';

  @override
  String get textPackUrlLabel => 'パックのベース URL';

  @override
  String get textPackUrlBody =>
      'ワードアート用の Vercel URL（catalog.json + Lottie）。空欄なら内蔵パックのみです。';

  @override
  String get textPackUrlSaved => 'パックサーバーを更新しました。';

  @override
  String get textPackUrlSavePartial =>
      '保存しましたが、リモートカタログに接続できませんでした。内蔵パックは利用できます。';

  @override
  String get timelineClip => 'クリップ';

  @override
  String get timelineText => 'テキストトラック';

  @override
  String get selectedText => '選択中のテキスト';

  @override
  String get noTextSelected => 'テキストバーをタップして時間を編集';

  @override
  String durationTotal(String duration) {
    return '全体 $duration';
  }

  @override
  String trimmedDuration(String duration) {
    return 'クリップ $duration';
  }

  @override
  String get save => '保存';

  @override
  String get exporting => '動画を書き出し中…';

  @override
  String exportMinutesLeft(int minutes) {
    return '残り約$minutes分';
  }

  @override
  String get exportUnderMinuteLeft => '残り1分以内';

  @override
  String get convertingVideo => '動画を変換しています…';

  @override
  String get loadFailedOffline => '読み込めませんでした。ネットワークを確認して、もう一度お試しください。';

  @override
  String get openingVideo => '動画を開いています…';

  @override
  String get exportSuccess => 'ライブラリに保存しました。';

  @override
  String get exportFailed => '書き出しに失敗しました。';

  @override
  String exportFailedWithMessage(String message) {
    return '書き出し失敗: $message';
  }

  @override
  String get saveCancelled => '保存をキャンセルしました。';

  @override
  String get hideTimeline => 'タイムラインを隠す';

  @override
  String get showTimeline => 'タイムラインを表示';

  @override
  String get resumeEditing => '編集を再開';

  @override
  String resumeEditingSubtitle(int count, String updated) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'テキスト $count件 · $updated 更新',
      zero: 'テキストなし · $updated 更新',
    );
    return '$_temp0';
  }

  @override
  String get draftBadge => '下書き';

  @override
  String get startNewClip => '次のクリップを作る';

  @override
  String get exportShareHint => 'シェアしたら、次のクリップを作りに戻ってみましょう。';

  @override
  String get pushDraftTitle => 'クリップを仕上げよう';

  @override
  String get pushDraftBody24 => '編集中のプロジェクトが残っています。EasyCutで続きからどうぞ。';

  @override
  String get pushDraftBody72 => 'まだ未完成です。開いて書き出せば完了です。';

  @override
  String get pushShareTitle => '投稿の準備はできた？';

  @override
  String get pushShareBody =>
      '書き出した動画が保存されています。YouTube・Instagram・TikTokへシェアしましょう。';

  @override
  String get pushCatalogTitle => '新しい編集ツール';

  @override
  String get pushCatalogBody => '新しいトランジションとテキストスタイルが追加されました。';

  @override
  String get projectsSection => 'プロジェクト';

  @override
  String get projectsEdit => '編集';

  @override
  String get projectsDone => '完了';

  @override
  String get deleteSelected => '削除';

  @override
  String get noProjectsYet => 'プロジェクトはまだありません。上で動画を選んで始めてください。';

  @override
  String projectListSubtitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'テキスト $count件',
      zero: 'テキストなし',
    );
    return '$_temp0';
  }

  @override
  String get deleteProject => 'プロジェクトを削除';

  @override
  String get deleteProjectConfirm => 'このプロジェクトを削除しますか？元に戻せません。';

  @override
  String deleteProjectsConfirm(int count) {
    return 'プロジェクトを $count 件削除しますか？元に戻せません。';
  }

  @override
  String get projectNotFound => '保存されたプロジェクトが見つかりません。';

  @override
  String get settingsTitle => '設定';

  @override
  String get settingsNotificationsSection => '通知';

  @override
  String get settingsNotificationsMasterTitle => '通知を受け取る';

  @override
  String get settingsNotificationsMasterBody =>
      'EasyCutからのリマインダーです。オフにするとすべて止まります。';

  @override
  String get settingsNotificationsDraftTitle => '未完成の下書き';

  @override
  String get settingsNotificationsDraftBody => '編集途中のクリップを続けるようお知らせします。';

  @override
  String get settingsNotificationsShareTitle => '共有リマインダー';

  @override
  String get settingsNotificationsShareBody => '書き出し後、投稿するよう促します。';

  @override
  String get settingsNotificationsCatalogTitle => '新しいコンテンツ';

  @override
  String get settingsNotificationsCatalogBody => '新しいトランジションやテキストスタイルを知らせます。';

  @override
  String get noticesTitle => 'お知らせ';

  @override
  String get noticesNewTooltip => '新しいお知らせがあります';

  @override
  String get noticesEmpty => 'まだお知らせはありません。';

  @override
  String get noticesFailed => 'お知らせを読み込めませんでした。通信状況を確認してもう一度お試しください。';

  @override
  String get settingsNotificationsNoticeTitle => 'お知らせ';

  @override
  String get settingsNotificationsNoticeBody => 'アプリの改善や不具合の修正についてお知らせします。';

  @override
  String get notificationPrefSheetTitle => '通知を受け取りますか？';

  @override
  String get notificationPrefSheetBody =>
      '編集途中の動画や新しいお知らせを通知します。受け取る通知は設定で選べます。';

  @override
  String get notificationPrefSheetAllow => '通知を受け取る';

  @override
  String get notificationPrefSheetLater => 'あとで';

  @override
  String get exportQualitySection => '書き出し画質';

  @override
  String get exportQualityRecommendedTitle => '高画質';

  @override
  String get exportQualityRecommendedBody => '鮮明な画質 · ほどよいファイルサイズ';

  @override
  String get exportQualityRecommendedBadge => 'おすすめ';

  @override
  String get exportQualityHighTitle => '最高画質';

  @override
  String get exportQualityHighBody => 'なめらかな動き · 大きいファイル';

  @override
  String get exportQualitySmallerTitle => '標準画質';

  @override
  String get exportQualitySmallerBody => '書き出しが速い · 小さいファイル';

  @override
  String get addMusic => '音楽を追加';

  @override
  String get recordVoice => '録音';

  @override
  String get startVoiceRecording => '録音開始';

  @override
  String get stopVoiceRecording => '停止';

  @override
  String get voiceRecordingTitle => '録音';

  @override
  String get voiceRecordPermissionDenied => '録音するにはマイクの許可が必要です。';

  @override
  String get voiceRecordTooShort => '録音が短すぎます。';

  @override
  String get voiceRecordFailed => '録音を保存できませんでした。';

  @override
  String get importMusicFile => 'オーディオファイルを読み込む';

  @override
  String get searchMusicHint => '著作権フリー音楽を検索';

  @override
  String get searchSfxHint => '効果音を検索';

  @override
  String get musicTabMusic => '音楽';

  @override
  String get musicTabSfx => '効果音';

  @override
  String get musicGenreAll => 'すべて';

  @override
  String get musicGenreTravel => '旅行';

  @override
  String get musicGenreBeauty => 'ビューティー';

  @override
  String get musicGenreFashion => 'ファッション';

  @override
  String get musicGenreHappy => 'アップビート';

  @override
  String get musicGenreEnergetic => 'エネルギッシュ';

  @override
  String get musicGenreChill => 'チル';

  @override
  String get musicGenreCinematic => 'シネマティック';

  @override
  String get musicGenreRomantic => 'ロマンチック';

  @override
  String get musicGenreSports => 'スポーツ';

  @override
  String get musicGenreNature => '自然';

  @override
  String get musicGenreCooking => '料理';

  @override
  String get musicGenreCorporate => 'コーポレート';

  @override
  String get musicGenreHipHop => 'ヒップホップ';

  @override
  String get musicGenrePop => 'ポップ';

  @override
  String get musicGenreKids => 'キッズ';

  @override
  String get sfxGenreWhoosh => 'ウーシュ';

  @override
  String get sfxGenreTransition => 'トランジション';

  @override
  String get sfxGenreImpact => 'インパクト';

  @override
  String get sfxGenreGlitch => 'グリッチ';

  @override
  String get sfxGenreNotification => '通知';

  @override
  String get sfxGenreGame => 'ゲーム';

  @override
  String get sfxGenreTech => 'テック';

  @override
  String get sfxGenreUi => 'UI';

  @override
  String get musicCatalogAttribution => '商用利用可・クレジット不要（Pixabay / Mixkit）。';

  @override
  String get musicCatalogUnavailable =>
      '音楽一覧を読み込めませんでした。しばらくしてからもう一度試すか、ファイルを読み込んでください。';

  @override
  String get musicLocalOnlyHint => '端末から MP3、M4A、WAV ファイルを読み込んでください。';

  @override
  String get musicNoResults => '曲が見つかりません。';

  @override
  String musicImportFailed(String message) {
    return '音楽を追加できませんでした: $message';
  }

  @override
  String get useMusicTrack => '使う';

  @override
  String get musicPreviewFailed => 'プレビューを再生できません。';

  @override
  String get removeMusic => '音楽を削除';

  @override
  String get retry => '再試行';

  @override
  String get musicCatalogSection => '音楽カタログ';

  @override
  String get musicCatalogReady => 'Pixabay Music';

  @override
  String get musicCatalogBody => '商用利用可・クレジット不要（Pixabay / Mixkit）。';

  @override
  String get splitVideo => '分割';

  @override
  String get transition => 'トランジション';

  @override
  String get transitionSheetTitle => 'トランジション';

  @override
  String get transitionSheetSubtitle => '再生位置に最も近いカットに適用されます。';

  @override
  String get transitionNone => 'なし';

  @override
  String get transitionCatalogUnavailable => 'トランジションを読み込めませんでした。';

  @override
  String get transitionApplied => 'トランジションを適用しました。';

  @override
  String get transitionNeedsCuts => 'トランジションを追加するには、先にクリップを分割してください。';

  @override
  String get transitionDuration => '長さ';

  @override
  String get splitOutOfRange => 'クリップ内に再生位置を移動してから分割してください。';

  @override
  String get splitTooShort => '各パートは少なくとも1秒必要です。';

  @override
  String get splitFailed => 'クリップを分割できませんでした。';

  @override
  String get onboardingSkip => 'スキップ';

  @override
  String get onboardingNext => '次へ';

  @override
  String get onboardingDone => 'わかった';

  @override
  String get onboardingSplitTitle => '再生位置で分割';

  @override
  String get onboardingSplitBody => '切りたい位置にスクラブしてから分割をタップすると、クリップが分かれます。';

  @override
  String get onboardingTransitionTitle => 'トランジションはクリップの間';

  @override
  String get onboardingTransitionBody =>
      '分割後、タイムラインのクリップ間マーカーをタップするとトランジションを追加できます。';

  @override
  String get onboardingTextTitle => 'テキストはプレビューで動かす';

  @override
  String get onboardingTextBody =>
      'テキスト追加後、プレビュー上でドラッグ。ピンチで拡大縮小。表示タイミングはタイムラインで調整します。';

  @override
  String get onboardingDockTitle => 'ハンドルでプレビューを拡大';

  @override
  String get onboardingDockBody =>
      '動画とタイムラインの間のバーを上下にドラッグすると、ツールを隠したりプレビューを大きくできます。';

  @override
  String get onboardingReorderTitle => '長押しで並べ替え';

  @override
  String get onboardingReorderBody =>
      '分割したクリップをタイムラインで長押ししてドラッグすると、再生順を変えられます。';

  @override
  String get onboardingCutTransitionTitle => 'トランジションを追加してみよう';

  @override
  String get onboardingCutTransitionBody =>
      'タイムラインのトランジションボタンをタップして、クリップの間に効果を追加してみてください。';

  @override
  String get onboardingTextDeleteTitle => '削除';

  @override
  String get onboardingTextDeleteBody => '赤い ✕ でこのテキストを動画から削除します。';

  @override
  String get onboardingTextEditTitle => 'スタイル編集';

  @override
  String get onboardingTextEditBody => '鉛筆ボタンでテンプレート・色・効果を変更できます。';

  @override
  String get onboardingTextDuplicateTitle => '複製';

  @override
  String get onboardingTextDuplicateBody => '同じテキストをもう1つ作って素早く配置できます。';

  @override
  String get onboardingTextResizeTitle => '拡大・回転';

  @override
  String get onboardingTextResizeBody => '角のハンドルをドラッグしてサイズと角度を調整します。';

  @override
  String get onboardingTextStudioTextTitle => 'テキスト';

  @override
  String get onboardingTextStudioTextBody => 'シンプルな文字やスタイル効果を選んで適用します。';

  @override
  String get onboardingTextStudioTemplatesTitle => 'テキストテンプレート';

  @override
  String get onboardingTextStudioTemplatesBody =>
      'レイアウトとアニメーション付きのデザインをワンタップで適用できます。';

  @override
  String splitSuccess(String time) {
    return '$time で分割しました';
  }

  @override
  String get cannotDeleteLastSegment => '少なくとも1つのクリップ区間が必要です。';

  @override
  String get undo => '元に戻す';

  @override
  String get redo => 'やり直す';

  @override
  String get uploadVisibility => '公開範囲';

  @override
  String get uploadThumbnail => 'サムネイル';

  @override
  String get uploadThumbnailSelect => 'サムネイルを選択';

  @override
  String get uploadThumbnailEdit => 'サムネイルを編集';

  @override
  String get uploadThumbnailAuto => '自動';

  @override
  String get uploadThumbnailFromPhoto => '写真から選択';

  @override
  String get thumbnailText => '文字';

  @override
  String get thumbnailLayout => '配置';

  @override
  String get thumbnailFilter => 'フィルタ';

  @override
  String get thumbnailMyPhoto => '写真';

  @override
  String get thumbnailPhotoFailed => '写真を読み込めませんでした。';

  @override
  String get thumbnailTextTitle => 'タイトル';

  @override
  String get thumbnailTextAccent => '強調';

  @override
  String get thumbnailTextCaption => '字幕';

  @override
  String get thumbnailTextBox => 'ボックス';

  @override
  String get thumbnailLayoutFill => '全面';

  @override
  String get thumbnailLayoutWhole => '全体を表示';

  @override
  String get thumbnailLayoutTitleBand => '上にタイトル欄';

  @override
  String get uploadPlaylist => '再生リスト';

  @override
  String get uploadPlaylistNone => '再生リストに追加しない';

  @override
  String get uploadPlaylistLoad => '再生リストを読み込む';

  @override
  String get uploadPlaylistEmpty => 'このチャンネルに再生リストはありません。';

  @override
  String get uploadPlaylistFailed => '再生リストを読み込めませんでした。';

  @override
  String get uploadAudience => '視聴者層';

  @override
  String get uploadAudienceNotForKids => '子ども向けではない';

  @override
  String get uploadAudienceForKids => '子ども向け';

  @override
  String get uploadAudienceHelp => 'YouTubeへの申告が必要です。子ども向けは機能が制限されます。';

  @override
  String get uploadAgeRestriction => '年齢制限';

  @override
  String get uploadAgeRestrictionHelp => '18歳以上のみ視聴できます。子ども向けでは使えません。';

  @override
  String get uploadMoreDetails => 'もっと見る';

  @override
  String get uploadFewerDetails => '概要を閉じる';

  @override
  String get uploadShortsCaption => '動画の説明を追加';

  @override
  String get uploadLocation => '場所';

  @override
  String get uploadLocationHint => '場所の名前';

  @override
  String get uploadLocationNotFound => '場所が見つかりませんでした。';

  @override
  String get uploadRelatedVideo => '関連動画';

  @override
  String get uploadRelatedVideoHint => 'YouTubeリンクまたは動画ID';

  @override
  String get uploadRelatedVideoInvalid => '関連動画のアドレスを確認してください。';

  @override
  String get uploadPaidPromotion => '有料プロモーションとブランド';

  @override
  String get uploadPaidPromotionHelp =>
      '有料の製品紹介があるときにオンにします。アップロード時にYouTubeへ送られます。';

  @override
  String get uploadAlteredContent => 'AI・改変コンテンツ';

  @override
  String get uploadAlteredContentHelp => '実在のように見える合成・改変映像ならオンにします。';

  @override
  String get uploadTags => 'タグ';

  @override
  String get uploadTagsHint => 'カンマで区切る';

  @override
  String get exportComplete => '書き出し完了';

  @override
  String get savedToDevice => 'デバイスに保存しました';

  @override
  String get shareContentTitle => 'コンテンツを共有';

  @override
  String get shareMyContent => '自分のコンテンツを共有';

  @override
  String get sharePickFromAlbumHint => 'アルバムから動画を選んで共有します。';

  @override
  String get share => '共有';

  @override
  String shareAppMessage(String url) {
    return 'EasyCutでショート動画をすばやく編集しよう。\n$url';
  }

  @override
  String get exportDone => '完了';

  @override
  String get shareToYouTube => 'YouTube';

  @override
  String get shareMore => 'その他';

  @override
  String get shareAppMissing => 'そのアプリはインストールされていません。';

  @override
  String get saveToFile => 'ファイルに保存';

  @override
  String get savedToFile => 'ファイルに保存しました。';

  @override
  String get saveToFileFailed => 'ファイルに保存できませんでした。';

  @override
  String savedAsFile(String name) {
    return '$name を保存しました';
  }

  @override
  String get showInFinder => 'Finderで表示';

  @override
  String get exportFileSaveFailed =>
      '選んだフォルダに保存できませんでした。「ファイルに保存」からもう一度お試しください。';

  @override
  String get shareWebDragHint => 'Finderでファイルを表示しました。開いたWebページにドラッグして投稿してください。';

  @override
  String get shareFacebookOpened => '一覧からFacebookを選んで投稿を完了してください。';

  @override
  String get shareFacebookPosted => 'Facebookに投稿しました';

  @override
  String get shareFacebookCancelled => 'Facebookへの投稿をキャンセルしました。';

  @override
  String shareFacebookFailed(String message) {
    return 'Facebookに投稿できませんでした。$message';
  }

  @override
  String uploadPartialFailure(String videoId, String message) {
    return '動画はアップロードされました ($videoId)。その後の処理に失敗しました: $message';
  }

  @override
  String get canvasRatio => '比率';

  @override
  String get canvasRatioOriginal => 'オリジナル';

  @override
  String get textColorCustom => 'カスタム';

  @override
  String get textColorDone => '完了';

  @override
  String get overlayFontBasic => 'ベーシック';

  @override
  String get overlayFontNotoSans => 'Noto Sans';

  @override
  String get overlayFontGaegu => 'ガエグ';

  @override
  String get overlayFontBlackHan => 'ブラックハン';

  @override
  String get overlayFontDoHyeon => 'ドヒョン';

  @override
  String get overlayFontGothicA1 => 'ゴシック A1';

  @override
  String get overlayFontRoboto => 'Roboto';

  @override
  String get overlayFontJua => 'ジュア';

  @override
  String get overlayFontBagelFat => 'ベーグル';

  @override
  String get overlayFontSongMyung => 'ソンミョン';

  @override
  String get overlayFontHiMelody => 'ハイメロディ';

  @override
  String get overlayFontStylish => 'スタイリッシュ';

  @override
  String get overlayFontNanumPen => 'ナヌムペン';

  @override
  String get overlayFontGasoek => 'ガソク';

  @override
  String get overlayFontCycleHint => 'フォントを変更';

  @override
  String get textFont => 'Font';

  @override
  String projectDefaultName(int n) {
    return 'プロジェクト $n';
  }

  @override
  String get projectNameTitle => 'プロジェクト名';

  @override
  String get projectNameHint => 'プロジェクト名を入力';

  @override
  String proTitle(String appName) {
    return '$appName Pro';
  }

  @override
  String get proSubtitle => 'すべてのエフェクトを解放して、クリップを際立たせましょう。';

  @override
  String get proBenefitEffects => 'すべてのProトランジションとテキスト効果';

  @override
  String get proBenefitNoAds => '広告なしで書き出し';

  @override
  String get proBenefitFuture => '今後追加されるPro機能';

  @override
  String get proSubscribe => 'Proを始める';

  @override
  String get proRestore => '購入を復元';

  @override
  String get proAnnualBadge => 'お得';

  @override
  String get proLegal => 'サブスクリプションは自動更新されます。ストアのアカウント設定からいつでも解約できます。';

  @override
  String get proStoreUnavailable => 'ストアがまだ接続されていません。';

  @override
  String get proDebugToggle => 'テスト用Pro（デバッグのみ）';

  @override
  String get proActive => 'Pro利用中';

  @override
  String planActive(String plan) {
    return '$plan利用中';
  }

  @override
  String planActiveWithPeriod(String plan, String period) {
    return '$plan · $period利用中';
  }

  @override
  String get planCurrentSubscription => '現在のプラン';

  @override
  String get planSwitchToAnnual => '年額に変更';

  @override
  String get planSwitchToMonthly => '月額に変更';

  @override
  String planUpgradeCta(String plan) {
    return '$planにアップグレード';
  }

  @override
  String planDowngradeCta(String plan) {
    return '$planに変更';
  }

  @override
  String planDowngradeHint(String current) {
    return '現在の課金期間が終わるときに適用されます。それまでは$currentのままです。';
  }

  @override
  String get planPeriodDowngradeBlocked =>
      '年額から月額へ切り替えるには、ストアでサブスクリプションを管理してください。';

  @override
  String get planManageSubscription => 'サブスクリプションを管理';

  @override
  String get planUpgradeBadge => 'アップグレード';

  @override
  String get planDowngradeBadge => '更新時に適用';

  @override
  String planUpgradeSheetTitle(String plan) {
    return '$planにアップグレード';
  }

  @override
  String get planUpgradeToday => 'いま';

  @override
  String get planUpgradeAfter => 'アップグレード後';

  @override
  String get planUpgradeContinue => '続ける';

  @override
  String get planUpgradeLegal =>
      '続けるとプランがすぐにアップグレードされ、本日お支払いが発生します。残りの期間はストア側で精算されます。次回更新から新しい料金が適用されます。';

  @override
  String planUpgradePriceDetail(String plan, String price, String period) {
    return '$plan、$price · $period';
  }

  @override
  String get proInactive => '無料プラン';

  @override
  String get proPurchaseFailed => '購入を完了できませんでした。もう一度お試しください。';

  @override
  String get proRestoreNone => '復元できる購入はありません。';

  @override
  String proRestoreDone(String plan) {
    return 'サブスクリプションを復元しました。現在$planをご利用中です。';
  }

  @override
  String get proSection => 'サブスクリプション';

  @override
  String get premiumExportTitle => '有料エフェクトが含まれています';

  @override
  String get premiumExportBodySubscription => 'サブスクに登録すると、このエフェクトのまま保存できます。';

  @override
  String get subscribeAndSave => '登録して保存';

  @override
  String get premiumExportStripPaid => '有料エフェクトを外して保存';

  @override
  String get premiumExportFreeToday => '今日は無料で保存（1日1回）';

  @override
  String get premiumExportBodyFreeToday =>
      '1日1回はこの効果のまま無料で保存できます。サブスクならいつでも保存できます。';

  @override
  String get premiumExportFreeTodayUsed => '今日の無料保存は使用済みです。明日また1回無料で保存できます。';

  @override
  String premiumExportBody(int max) {
    return 'エフェクトごとに広告を見ると保存できます。広告は最大$max本までです。';
  }

  @override
  String get premiumExportWithPro => '登録して広告なしで保存';

  @override
  String get premiumExportWatchAd => '広告を見て使う';

  @override
  String premiumExportWatchAdsCount(int count, int credits) {
    return '広告を$count回見る（$creditsクレジット）';
  }

  @override
  String premiumExportSpendCredits(int credits, int balance) {
    return '$creditsクレジットを使う（残高 $balance）';
  }

  @override
  String premiumExportCreditCost(int credits, int balance) {
    return 'この書き出しには$creditsクレジットが必要です。残高: $balance。';
  }

  @override
  String get premiumExportStrip => '広告を見ていない有料エフェクトを外して保存';

  @override
  String get premiumExportEffectUnlocked => '利用可';

  @override
  String get premiumExportContinue => '続行して保存';

  @override
  String get premiumAdNotFinished => '広告を最後まで見ると、このエフェクトを使えます。';

  @override
  String get premiumAdUnavailable => '広告を読み込めませんでした。もう一度タップしてください。';

  @override
  String get premiumCreditsSpendFailed => 'クレジットが足りません。広告を見るか登録してください。';

  @override
  String get loginRequiredForSubscribe => '登録するにはログインしてください。';

  @override
  String get accountSection => 'アカウント';

  @override
  String get accountSignIn => 'ログイン';

  @override
  String get accountSignOut => 'ログアウト';

  @override
  String accountSignedInAs(String name) {
    return '$nameでログイン中';
  }

  @override
  String get accountDelete => 'アカウント削除';

  @override
  String get accountDeleteTitle => 'アカウントを削除しますか？';

  @override
  String get accountDeleteBody =>
      'サーバー上の EasyCut アカウントデータ（プロフィール、クレジット連携、プッシュ登録）が完全に削除されます。App Store / Google Play のサブスクリプションは自動解約されません。ストア側で管理してください。この操作は元に戻せません。';

  @override
  String get accountDeleteConfirm => 'アカウントを削除';

  @override
  String get accountDeleteFailed => 'アカウントを削除できませんでした。再ログインしてからお試しください。';

  @override
  String get accountDeleteNeedsRelogin => 'セキュリティのため、削除するには再ログインが必要です。';

  @override
  String proCreditsGranted(int count) {
    return 'クレジットが$count追加されました。AI字幕などのAI機能に使えます。';
  }

  @override
  String creditsBalanceLabel(int balance) {
    return 'クレジット $balance';
  }

  @override
  String get planPlusLabel => 'Plus';

  @override
  String get planProLabel => 'Pro';

  @override
  String get planStudioLabel => 'Studio';

  @override
  String get planBillingMonthly => '月額';

  @override
  String get planBillingAnnual => '年額';

  @override
  String get planAnnualSaveBadge => '年額なら2ヶ月分無料';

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
    return '毎月クレジット $credits でプレミアム効果を使えます。';
  }

  @override
  String planProSubtitle(int credits) {
    return 'Pro効果向け毎月クレジット $credits。';
  }

  @override
  String planStudioSubtitle(int credits) {
    return 'ヘビー向け毎月クレジット $credits。';
  }

  @override
  String planPlusBenefit1(int credits) {
    return '毎月クレジット $credits 付与';
  }

  @override
  String get planPlusBenefit2 => 'すべてのプレミアム遷移・テキスト効果';

  @override
  String get planPlusBenefit3 => '書き出しでクレジット消費 · 不足時は広告で補充';

  @override
  String planProBenefit1(int credits) {
    return '毎月クレジット $credits 付与';
  }

  @override
  String get planProBenefit2 => 'すべてのプレミアム遷移・テキスト効果';

  @override
  String get planProBenefit3 => 'Plusより多い毎月クレジット';

  @override
  String get planProBenefit4 => '書き出しでクレジット消費 · 不足時は広告で補充';

  @override
  String planStudioBenefit1(int credits) {
    return '毎月クレジット $credits 付与';
  }

  @override
  String get planStudioBenefit2 => 'すべてのプレミアム遷移・テキスト効果';

  @override
  String get planStudioBenefit3 => 'Plusより多い毎月クレジット';

  @override
  String get planStudioBenefit4 => 'Studio向けクリエイティブ機能と新機能の優先アクセス';

  @override
  String get planStudioBenefit5 => '書き出しでクレジット消費 · 不足時は広告で補充';

  @override
  String planSubscribeCta(String plan) {
    return '$planに登録';
  }

  @override
  String get planChooseTitle => 'プランを選ぶ';

  @override
  String get planCompareTitle => 'プラン比較';

  @override
  String get planComparePlusEffects => 'Plus効果';

  @override
  String get planCompareProEffects => 'Pro効果';

  @override
  String get planCompareAi => '上位クレジット枠';

  @override
  String get planCompareCredits => '月間クレジット';

  @override
  String get planCompareStudioExtras => 'Studio追加機能';

  @override
  String get proBenefitAi => 'Pro・Studioはより多い毎月クレジット';

  @override
  String get uploadAccountTitle => 'アップロード先のYouTubeアカウント';

  @override
  String get uploadAccountNone => 'まだアカウントが接続されていません';

  @override
  String get uploadAccountConnect => '接続';

  @override
  String get uploadAccountSwitch => '切り替え';

  @override
  String get uploadErrorTitle => 'アップロードできませんでした';

  @override
  String get connectErrorTitle => 'アカウントを連携できませんでした';

  @override
  String get uploadErrSuspended =>
      'このGoogleアカウントのYouTubeチャンネルは停止中のため、動画をアップロードできません。別のアカウントでログインしてください。';

  @override
  String get uploadErrNoChannel =>
      'このGoogleアカウントにはまだYouTubeチャンネルがありません。YouTubeアプリでチャンネルを作成してから再試行するか、別のアカウントでログインしてください。';

  @override
  String get uploadErrUploadLimit =>
      'このチャンネルは本日のアップロード上限に達しました。24時間後に再試行してください。';

  @override
  String get uploadErrQuota => '現在YouTubeへのリクエストが混み合っています。しばらくしてから再試行してください。';

  @override
  String get uploadErrAuth => 'ログインの有効期限が切れました。もう一度ログインしてください。';

  @override
  String get uploadErrPermission => '動画をアップロードするにはYouTubeのアップロード権限を許可してください。';

  @override
  String get uploadErrNetwork => '接続が不安定です。インターネット接続を確認して再試行してください。';

  @override
  String get uploadErrUnknown => 'しばらくしてから再試行してください。解決しない場合は下のコードをお知らせください。';

  @override
  String uploadErrCode(String code) {
    return 'エラーコード: $code';
  }

  @override
  String get uploadSwitchAccountAction => '別のアカウントでログイン';

  @override
  String uploadPartialDone(String steps) {
    return '動画はアップロードされましたが、次の設定を適用できませんでした: $steps。YouTube Studioで変更できます。';
  }

  @override
  String get uploadStepThumbnail => 'サムネイル';

  @override
  String get uploadStepPlaylist => '再生リスト';

  @override
  String get uploadStepAgeRestriction => '年齢制限';

  @override
  String get uploadStepLocation => '位置';

  @override
  String get uploadOk => 'OK';

  @override
  String get uploadDoneTitle => 'YouTubeにアップロードしました';

  @override
  String get uploadDoneProcessing => 'YouTubeでの処理に数分かかるため、すぐには再生できない場合があります。';

  @override
  String get uploadDoneShortsThumbnail =>
      'ショートのサムネイルは、YouTubeの処理が終わってから反映されます。それまでは別の場面が表示されることがあります。最大15分ほどかかります。アプリを離れても大丈夫です。';

  @override
  String uploadDoneVisibility(String visibility) {
    return '公開範囲: $visibility';
  }

  @override
  String get uploadDoneOpen => 'YouTubeで見る';

  @override
  String get uploadDoneCopy => 'リンクをコピー';

  @override
  String get uploadDoneCopied => 'リンクをコピーしました';

  @override
  String get uploadDoneShare => '共有';

  @override
  String get uploadDoneClose => '完了';

  @override
  String shareAppPosted(String app) {
    return '$appに共有しました';
  }

  @override
  String shareAppCancelled(String app) {
    return '$appへの投稿をキャンセルしました。';
  }

  @override
  String shareAppFailed(String app, String message) {
    return '$appに共有できませんでした。$message';
  }

  @override
  String get tiktokUploadTitle => 'TikTokに投稿';

  @override
  String get tiktokAccountTitle => '投稿するTikTokアカウント';

  @override
  String get tiktokCaptionHint => 'キャプション、#ハッシュタグ、@メンション';

  @override
  String get tiktokPrivacyChoose => '公開範囲を選択してください';

  @override
  String get tiktokPrivacyPublic => 'すべての人';

  @override
  String get tiktokPrivacyFriends => '友達（相互フォロー）';

  @override
  String get tiktokPrivacyFollowers => 'フォロワー';

  @override
  String get tiktokPrivacySelf => '自分のみ';

  @override
  String get tiktokInteractionTitle => '他の人に許可すること';

  @override
  String get tiktokAllowComment => 'コメント';

  @override
  String get tiktokAllowDuet => 'デュエット';

  @override
  String get tiktokAllowStitch => 'リミックス';

  @override
  String get tiktokInteractionOff => 'TikTokの設定でオフになっています';

  @override
  String get tiktokDisclose => '動画コンテンツの開示';

  @override
  String get tiktokDiscloseHelp => '商品、ブランド、サービスを宣伝する動画の場合はオンにしてください。';

  @override
  String get tiktokYourBrand => '自分のブランド';

  @override
  String get tiktokYourBrandHelp => '自分や自分のビジネスを宣伝します。「プロモーションコンテンツ」と表示されます。';

  @override
  String get tiktokBrandedContent => 'ブランドコンテンツ';

  @override
  String get tiktokBrandedContentHelp => '他のブランドや第三者を宣伝します。「タイアップ投稿」と表示されます。';

  @override
  String get tiktokDiscloseNeedOne => '投稿するには少なくとも1つ選択してください。';

  @override
  String get tiktokBrandedNotPrivate => 'ブランドコンテンツは「自分のみ」では投稿できません。';

  @override
  String tiktokConsent(String policies) {
    return '投稿すると、TikTokの$policiesに同意したことになります。';
  }

  @override
  String get tiktokMusicPolicy => '音楽の使用に関する確認';

  @override
  String get tiktokBrandPolicy => 'ブランドコンテンツポリシー';

  @override
  String get tiktokAnd => 'および';

  @override
  String get tiktokPost => '投稿';

  @override
  String get tiktokPostAndYouTube => 'TikTokとYouTubeに投稿';

  @override
  String tiktokUploading(int percent) {
    return 'アップロード中 $percent%';
  }

  @override
  String get tiktokProcessing => 'TikTokで処理中…';

  @override
  String youtubeExporting(int percent) {
    return '準備中 $percent%';
  }

  @override
  String youtubeUploading(int percent) {
    return 'アップロード中 $percent%';
  }

  @override
  String get youtubeFinishing => '仕上げ中…';

  @override
  String crossPostUploadingYouTube(int percent) {
    return 'YouTube $percent%';
  }

  @override
  String crossPostUploadingTikTok(int percent) {
    return 'TikTok $percent%';
  }

  @override
  String get crossPostProcessingTikTok => 'TikTokで処理中…';

  @override
  String get tiktokDoneTitle => 'TikTokに投稿しました';

  @override
  String get tiktokDoneProcessing => 'プロフィールに表示されるまで数分かかる場合があります。';

  @override
  String get tiktokOpen => 'TikTokで見る';

  @override
  String get tiktokFinishInApp => 'TikTokアプリで仕上げる';

  @override
  String tiktokTooLong(int max) {
    return 'このアカウントは$max秒までの動画を投稿できます。';
  }

  @override
  String get tiktokConnectHelp => 'TikTokアカウントを接続すると、ここから直接投稿できます。';

  @override
  String get tiktokErrServer => 'TikTok連携の設定がまだ完了していません。しばらくしてから再試行してください。';

  @override
  String get tiktokErrDenied => '続行するにはTikTokへの投稿を許可してください。';

  @override
  String get tiktokErrAuth => 'TikTokのログインの有効期限が切れました。もう一度接続してください。';

  @override
  String get tiktokErrPrivateOnly =>
      'EasyCutがTikTokの審査を通過するまでは、非公開アカウントからのみ投稿できます。TikTokアプリの「設定とプライバシー」→「プライバシー」で「非公開アカウント」をオンにしてから再試行してください。';

  @override
  String get tiktokErrSpam => 'TikTokにより現在投稿が制限されています。後でもう一度お試しください。';

  @override
  String get tiktokErrBanned => 'このTikTokアカウントは現在投稿できません。別のアカウントをお試しください。';

  @override
  String get tiktokErrPrivacyMismatch => 'このアカウントではその公開範囲は使えません。別の範囲を選んでください。';

  @override
  String get tiktokErrFailed => 'TikTokで動画を処理できませんでした。';

  @override
  String get tiktokSwitchAccount => '別のアカウントで接続';

  @override
  String get gallerySystemPickerHint => 'ギャラリーから写真と動画を選んでください。選んだ順に追加されます。';

  @override
  String get gallerySystemPickerOpen => 'ギャラリーを開く';

  @override
  String get editorExit => '終了';

  @override
  String get editorExitConfirm => '編集を終了しますか？';

  @override
  String get editorExitConfirmOk => '終了';

  @override
  String get addMediaSourceTitle => '追加';

  @override
  String get addMediaSourceGallery => 'ギャラリー';

  @override
  String get addMediaSourceGalleryHint => '端末の写真・動画';

  @override
  String get addMediaSourceBackgrounds => '背景';

  @override
  String get addMediaSourceBackgroundsHint => 'イントロ・アウトロ用の背景画像';

  @override
  String get shareCatalogOffline => 'ネットワークに接続されていないため、共有先を読み込めませんでした。';

  @override
  String get adNeedsNetwork => '広告を見るにはインターネット接続が必要です。接続を確認して再試行してください。';

  @override
  String get adNeedsNetworkTitle => 'ネットワーク未接続';

  @override
  String get backgroundsOffline => 'ネットワークに接続されていないため、背景を読み込めませんでした。';

  @override
  String get timelineAddEnding => 'エンディング';

  @override
  String get timelineAutoCaptions => 'AI字幕';

  @override
  String get autoCaptionsTitle => 'AI自動字幕';

  @override
  String get subscriptionManage => 'サブスクリプションの管理';

  @override
  String subscriptionManageHint(String store) {
    return '$storeで変更・解約できます';
  }

  @override
  String subscriptionOtherStore(String device, String store) {
    return '$device（$store）で購読しています。変更・解約はその端末で行ってください。';
  }

  @override
  String planManagedElsewhereCta(String device) {
    return '$deviceで変更';
  }

  @override
  String subscriptionOtherStoreTitle(String device) {
    return '$deviceで購読中';
  }

  @override
  String get autoCaptionsIntro =>
      '動画内の音声を認識して、字幕を追加します。音声のみをサーバーに送って認識し、保存はしません。';

  @override
  String get autoCaptionsStart => '字幕を作成';

  @override
  String autoCaptionsDone(int count) {
    return '字幕を$count件追加しました';
  }

  @override
  String get autoCaptionsNoSpeech => '動画から音声が見つかりませんでした。';

  @override
  String get autoCaptionsFailed => '字幕を作成できませんでした。接続を確認して、もう一度お試しください。';

  @override
  String get autoCaptionsKeepOpen => '完了するまでアプリを開いたままにしてください。';

  @override
  String get autoCaptionsLanguage => '話している言語';

  @override
  String get autoCaptionsLanguageAuto => '自動検出';

  @override
  String get captionSetupTitle => '範囲とスタイル';

  @override
  String get captionSetupHint => '字幕をドラッグして位置を決め、タップするとスタイルを変えられます。';

  @override
  String captionSetupStyle(String style) {
    return 'スタイル：$style';
  }

  @override
  String get captionRangeAll => '全体';

  @override
  String get captionRangeFromHere => '現在の位置から';

  @override
  String get captionRangeEarlier => '1秒前へ';

  @override
  String get captionRangeLater => '1秒後へ';

  @override
  String captionRangeMaxNote(int minutes) {
    return '一度に最大$minutes分まで作成できます。';
  }

  @override
  String get autoCaptionsStyleDefault => 'ベーシック';

  @override
  String get autoCaptionsLanguageHint => '言語を選ぶと字幕がより正確になります。';

  @override
  String get autoCaptionsFailedRecognize => '字幕を作成できませんでした。もう一度お試しください。';

  @override
  String get autoCaptionsWatchAd => '字幕作成中に広告を視聴';

  @override
  String autoCaptionsTooLong(int minutes) {
    return 'AI自動字幕は一度に$minutes分まで作成できます。範囲を短くしてもう一度お試しください。';
  }

  @override
  String get autoCaptionsAdNotFinished => '広告を最後まで見ると字幕を作成できます。';

  @override
  String get autoCaptionsOffline => 'ネットワークに接続されていないため、字幕を作成できません。';

  @override
  String get autoCaptionsPreparing => '音声を準備中…';

  @override
  String get autoCaptionsWorking => '字幕を作成中…';

  @override
  String get timelineEditAllTexts => 'テキスト編集';

  @override
  String get timelineVoice => '音声';

  @override
  String get textBatchEditTitle => 'テキスト編集';

  @override
  String get textBatchEditSave => '保存';

  @override
  String get textBatchHint =>
      '文字はタップしてすぐに直せます。右の「位置・スタイル」をタップすると、動画の上で位置、サイズ、スタイルを変えて、すべてのテキストに同じ設定を適用できます。';

  @override
  String get textBatchMoveAll => '字幕の位置をまとめて変更';

  @override
  String get textBatchStyleButton => '位置・スタイル';

  @override
  String get textBatchEditSticker => 'ステッカー';

  @override
  String get textBatchEditDiscardTitle => '変更を破棄しますか？';

  @override
  String get textBatchEditDiscard => '破棄';

  @override
  String get textBatchEditKeepEditing => '編集を続ける';

  @override
  String get textStyleApplyToAll => '他の字幕にも適用';

  @override
  String textBatchEditDone(int count) {
    return 'テキストを$count件修正しました';
  }

  @override
  String get autoCaptionsStylePreview => '字幕はこう表示されます';

  @override
  String autoCaptionsCreateWithCredits(int cost, String ending) {
    return 'クレジット$costで字幕を作成';
  }

  @override
  String get autoCaptionsCreateWithAd => '広告を見て字幕を作成';

  @override
  String autoCaptionsUseCredits(int cost, int balance) {
    return 'クレジット$cost個で作成（保有 $balance個）';
  }

  @override
  String get autoCaptionsSubscribeToUse => 'サブスクでAI字幕を使う';

  @override
  String get autoCaptionsSubscribersOnly =>
      'AI字幕はサブスク会員限定です。サブスクで毎月クレジットが付与されます。';

  @override
  String autoCaptionsCreditsShortSubscribed(int cost, int balance) {
    return '今月のクレジットが足りません（必要 $cost・残高 $balance）。翌月1日に補充されます。';
  }

  @override
  String autoCaptionsCreditsShortFree(int cost, int balance) {
    return 'クレジットが足りません（必要 $cost・残高 $balance）。購読すると毎月クレジットがもらえ、広告なしで作成できます。';
  }

  @override
  String autoCaptionsSubscribeForCredits(int credits) {
    return '購読して毎月$credits獲得';
  }

  @override
  String get autoCaptionsCreditsShort => 'クレジットが足りません。広告を見て作成できます。';

  @override
  String get autoCaptionsFreeUsed =>
      'この端末の無料字幕はすでに使用済みです。もう一度押して、ほかの方法で作成してください。';

  @override
  String get autoCaptionsRetryFree => '広告なしで字幕を作成';

  @override
  String get autoCaptionsRetryFreeNote =>
      '前回は広告を見ても字幕を受け取れなかったため、今回は広告なしで作成します。';

  @override
  String get autoCaptionsFirstFree => '広告なしで今すぐ作成';

  @override
  String get autoCaptionsFirstFreeNote => 'はじめてのAI字幕は広告なしで作成できます。';

  @override
  String get autoCaptionsNoSpeechSaved =>
      '音声が見つかりませんでした。広告視聴は保存されたので、次のAI自動字幕は広告なしで作成できます。';

  @override
  String get autoCaptionsNoSpeechRefunded => '音声が見つからなかったため、クレジットをお返ししました。';

  @override
  String get autoCaptionsNoSpeechFreeRun =>
      '音声が見つかりませんでした。次のAI自動字幕は1回無料で作成できます。';

  @override
  String get autoCaptionsFailedSaved =>
      '字幕を作成できませんでした。広告視聴は保存されたので、もう一度試すと広告なしで作成します。';

  @override
  String get autoCaptionsCreditsShortTitle => 'クレジットが足りません';

  @override
  String get captionKindTitle => 'どんな字幕を作りますか？';

  @override
  String get captionKindScene => 'AIが字幕を書く';

  @override
  String get captionKindSceneBody => '映像を見て書きます';

  @override
  String get captionKindSpeech => '声を字幕にする';

  @override
  String get captionKindSpeechBody => '話した言葉のまま';

  @override
  String get captionKindSpeechSample => '今日は旅の初日';

  @override
  String get captionReviewTitle => '字幕の確認';

  @override
  String get captionReviewFinish => 'ここで終わる';

  @override
  String get captionReviewDone => '完了';

  @override
  String get sceneCaptionsNoAudio => '音声のない動画のため、AIが映像を見て字幕を書きます。';

  @override
  String get sceneCaptionsPrivacy => '映像の画面と音声をGoogle AIに送信することがあります。保存はしません。';

  @override
  String get sceneCaptionsTone => '口調';

  @override
  String get sceneCaptionsToneInfo => '情報';

  @override
  String get sceneCaptionsToneMood => 'エモい';

  @override
  String get sceneCaptionsToneFun => 'おもしろ';

  @override
  String get sceneCaptionsFocus => 'AIに伝えたいこと（任意）';

  @override
  String get sceneCaptionsFocusHint => '例）人の動きを中心に';

  @override
  String get sceneCaptionsPreparing => '映像を準備中…';

  @override
  String sceneCaptionsDone(int count) {
    return '字幕を$count件追加しました。AIが書いた内容のため、事実をご確認ください。';
  }

  @override
  String get editorToolText => 'テキスト';

  @override
  String get editorToolSticker => 'ステッカー';

  @override
  String get editorToolMusic => '音楽';

  @override
  String get editorToolVoice => '録音';

  @override
  String get editorToolSplit => '分割';

  @override
  String get editorToolEdit => '編集';

  @override
  String get editorToolSpeed => '速度';

  @override
  String get editorToolDelete => '削除';

  @override
  String get editorToolDuplicate => '複製';

  @override
  String get editorToolDuck => '声の間は音を下げる';

  @override
  String get homeNewVideo => '動画を編集';

  @override
  String get homeEmptyCaptionsHint => '動画を選ぶだけで、AIが字幕を書きます';

  @override
  String get homeEmptyCaptions => '動画に字幕をつける';

  @override
  String get homeToolFiles => 'ファイル';

  @override
  String get homeToolRecord => '撮影';

  @override
  String get homeToolShare => '共有';

  @override
  String get homeToolCaptions => 'AI字幕';

  @override
  String get homeBannerAllInOne => '選ぶだけで動画が完成';

  @override
  String get homeBannerCaptions => '字幕はAIにおまかせ';

  @override
  String get homeBannerAutoCut => '音楽にぴったり合わせて編集';

  @override
  String get homeBannerVideoTitle => '初雪の日';

  @override
  String get homeBannerVideoCaption => 'マフラーぐるぐる';

  @override
  String get homeBannerTalk1 => 'こんにちは！';

  @override
  String get homeBannerTalk2 => '今日は最高の気分';

  @override
  String get cameraAccessDenied => 'カメラへのアクセスがオフです。設定でカメラを許可すると撮影できます。';

  @override
  String get videoPickFailed =>
      '動画を読み込めませんでした。もう一度お試しください。うまくいかない場合は別の動画を選んでください。';

  @override
  String get exportFailedRetry =>
      '書き出しに失敗しました。少し待ってからもう一度お試しください。続く場合はアプリを再起動してください。';

  @override
  String get icloudDownloadTitle => 'iCloudからダウンロード中';

  @override
  String get icloudDownloadBody =>
      'この動画はiCloudにあるため、端末にダウンロードしています。長い動画は少し時間がかかります。';

  @override
  String icloudDownloadProgress(int percent) {
    return '$percent%';
  }

  @override
  String icloudDownloadProgressMany(int current, int total, int percent) {
    return '$current/$total件 · $percent%';
  }

  @override
  String get icloudDownloadFailed =>
      'iCloudから動画をダウンロードできませんでした。インターネット接続を確認して、もう一度お試しください。';

  @override
  String get exportSourceMissingTitle => '元の動画が見つかりません';

  @override
  String exportSourceMissingBody(int count) {
    return '写真アプリから削除されたか、開けない動画が$count件あります。選択中のクリップを削除するか別の動画に替えてから、もう一度書き出してください。';
  }

  @override
  String get exportSourceMissingOk => 'OK';

  @override
  String get showcaseCaption1 => '古代ローマの神殿跡です';

  @override
  String get homeToolPhoto => '写真編集';

  @override
  String get photoEditTitle => '写真編集';

  @override
  String get photoToolCollage => 'コラージュ';

  @override
  String get photoToolCollageDesc => '複数の写真を1枚にまとめます';

  @override
  String get photoToolCanvas => 'キャンバス';

  @override
  String get photoToolCanvasDesc => '写真を好きな比率に合わせます';

  @override
  String get photoToolBatch => '一括編集';

  @override
  String get photoToolBatchDesc => '複数の写真に同じ補正をまとめて';

  @override
  String get photoOpenFiles => '開く';

  @override
  String get photoDropHint => '写真をここにドラッグしてもOK';

  @override
  String get photoDropOnlyImages => '写真ファイルのみ追加できます';

  @override
  String get photoLayout => 'レイアウト';

  @override
  String get photoRatio => '比率';

  @override
  String get photoRatioOriginal => 'オリジナル';

  @override
  String get photoSpacing => '間隔';

  @override
  String get photoSpacingNone => 'なし';

  @override
  String get photoSpacingThin => '狭く';

  @override
  String get photoSpacingWide => '広く';

  @override
  String get photoBackground => '背景';

  @override
  String get photoBgBlur => 'ぼかし';

  @override
  String get photoBgWhite => '白';

  @override
  String get photoBgBlack => '黒';

  @override
  String get photoCorners => '角';

  @override
  String get photoCornersSquare => '四角';

  @override
  String get photoCornersRound => '丸く';

  @override
  String get photoSize => 'サイズ';

  @override
  String get photoFilter => 'フィルター';

  @override
  String get photoBrightness => '明るさ';

  @override
  String get photoContrast => 'コントラスト';

  @override
  String get photoSwapHint => '写真をタップしてから別の枠をタップすると入れ替わります';

  @override
  String get photoSaving => '保存中…';

  @override
  String get photoSaveFailed => '保存できませんでした。もう一度お試しください。';

  @override
  String get photoLoadFailed => '写真を読み込めませんでした。';

  @override
  String get photoSavedTitle => 'アルバムに保存しました';

  @override
  String get photoSavedToFileTitle => 'ファイルに保存しました';

  @override
  String get photoDone => '完了';

  @override
  String get photoMakeAnother => 'もう1枚作る';

  @override
  String photoSavingProgress(int done, int total) {
    return '保存中 $done/$total';
  }

  @override
  String photoSavedCount(int count) {
    return '写真$count枚';
  }

  @override
  String photoCollageNeedMore(int count) {
    return 'コラージュには写真を$count枚以上選んでください';
  }

  @override
  String galleryMaxReached(int count) {
    return '最大$count枚まで選べます';
  }

  @override
  String get photoSaveGateTitle => '写真を保存';

  @override
  String get photoSaveGateBody => '広告を見ると無料で保存できます。Plus以上に登録すると広告なしですぐ保存できます。';

  @override
  String get photoSaveWithAd => '広告を見て保存';

  @override
  String get photoSaveSubscribe => '登録して広告なしで保存';

  @override
  String get photoSaveAdNotFinished => '広告を最後まで見ると保存できます。';

  @override
  String get photoShareTitle => '写真を共有';

  @override
  String get textBatchNarration => '音声にする';

  @override
  String get textBatchNarrationHint =>
      'テキストを直し終わったらタップしてください。音声が読み上げてオーディオに追加します。';

  @override
  String get narrationSheetTitle => '音声にする';

  @override
  String narrationSheetIntro(int count) {
    return '$count件のテキストを音声で読み上げてオーディオトラックに追加します。各テキストの表示に合わせます。';
  }

  @override
  String get narrationEngineDevice => '端末の音声';

  @override
  String get narrationEngineCloud => 'AI音声';

  @override
  String get narrationEngineDeviceNote =>
      'この端末にインストールされている音声で読み上げます。音声は端末によって異なります。';

  @override
  String get narrationEngineCloudNote => '人のように自然なAI音声で読み上げます。';

  @override
  String get narrationGender => '声';

  @override
  String get narrationGenderFemale => '女性';

  @override
  String get narrationGenderMale => '男性';

  @override
  String get narrationTone => 'トーン';

  @override
  String get narrationToneCalm => '落ち着いた';

  @override
  String get narrationToneBright => '明るい';

  @override
  String get narrationToneWarm => '温かい';

  @override
  String get narrationToneFirm => 'はっきり';

  @override
  String get narrationPreview => '試聴';

  @override
  String get narrationPreviewStop => '停止';

  @override
  String get narrationPreviewFailed => '試聴を再生できませんでした。';

  @override
  String get narrationMake => '音声を作成';

  @override
  String get narrationWatchAd => '広告を見て作成';

  @override
  String get narrationSubscribeToUse => 'サブスクでAI音声を使う';

  @override
  String get narrationSubscribersOnly =>
      'AI音声はサブスク会員専用です。サブスクに登録すると毎月クレジットが届きます。';

  @override
  String narrationCloudLimit(int maxTexts, int maxChars, int totalChars) {
    return 'AI音声は一度にテキスト$maxTexts件、1件$maxChars文字、合計$totalChars文字まで読み上げます。テキストを分けるか、端末の音声を使ってください。';
  }

  @override
  String get narrationNoTexts => '読み上げるテキストがありません';

  @override
  String get narrationProgressTitle => '音声を作成中';

  @override
  String narrationProgress(int done, int total) {
    return '$done / $total 件完了';
  }

  @override
  String get narrationWaiting => 'リクエストが混み合っています。少しお待ちください…';

  @override
  String narrationDone(int count) {
    return '音声$count件をオーディオトラックに追加しました';
  }

  @override
  String get narrationFailed => '音声を作成できませんでした。しばらくしてからもう一度お試しください。';

  @override
  String get narrationNetwork => '音声を作成できませんでした。ネットワークを確認してもう一度お試しください。';

  @override
  String get narrationNoVoice => 'この端末で使える音声がありません。設定でテキスト読み上げ（TTS）をオンにしてください。';

  @override
  String get narrationAdNotFinished => '広告を最後まで見ると音声を作成できます。';

  @override
  String get narrationOffline => 'ネットワークに接続されていないため、音声を作成できません。';

  @override
  String narrationLengthMinSec(int minutes, int seconds) {
    return '$minutes分$seconds秒';
  }

  @override
  String narrationLengthMin(int minutes) {
    return '$minutes分';
  }

  @override
  String narrationLengthSec(int seconds) {
    return '$seconds秒';
  }

  @override
  String narrationEstimate(String length) {
    return '読み上げ時間 約$length';
  }

  @override
  String captionsAdLimit(String length) {
    return '広告で作れるのは動画$lengthまでです。それより長い場合はクレジットで作成します。';
  }

  @override
  String narrationCreditsPerBlock(String length, int cost) {
    return 'AI音声は読み上げ$lengthごとに$costクレジットです。';
  }

  @override
  String narrationAdLimit(String length) {
    return '広告で作れるのは音声約$lengthまでです。それより長い場合はクレジットで作成します。';
  }

  @override
  String get exportShortsTooLongTitle => 'YouTubeでは通常の動画になります';

  @override
  String exportShortsTooLongBody(String length) {
    return 'この動画は$lengthあるため、ショート（3分以内）ではなく通常の動画として投稿されます。縦の動画は左右に余白が付き、ホーム画面のプレビューでは上下が切れて見えることがあります。ショートにするには2分59秒以内にしてください。';
  }

  @override
  String get exportShortsTrim => 'ショート用に短くする';

  @override
  String get exportShortsKeep => 'このまま書き出す';

  @override
  String get exportShortsTrimHint => '再生位置を2分59秒に合わせました。この後ろをカットしてください。';

  @override
  String get backgroundExportContinues =>
      '書き出しはバックグラウンドで続きます。画面の丸で進み具合を確認できます。';

  @override
  String get backgroundUploadContinues =>
      'アップロードはバックグラウンドで続きます。画面の丸で進み具合を確認できます。';

  @override
  String get backgroundTaskBusy => '進行中の書き出しやアップロードが終わってからもう一度お試しください。';

  @override
  String backgroundExportRunning(int percent) {
    return '書き出し中 $percent%';
  }

  @override
  String backgroundUploadRunning(int percent) {
    return 'アップロード中 $percent%';
  }

  @override
  String get backgroundExportDone => '書き出しが完了しました';

  @override
  String get backgroundYouTubeDone => 'YouTubeに投稿しました';

  @override
  String get backgroundTikTokDone => 'TikTokに投稿しました';

  @override
  String get backgroundExportFailed => '書き出しを完了できませんでした。もう一度お試しください。';

  @override
  String get backgroundUploadFailed => 'アップロードを完了できませんでした。もう一度お試しください。';

  @override
  String get backgroundTaskOpen => '開く';

  @override
  String get backgroundWorkExportTitle => '動画を書き出し中';

  @override
  String get backgroundWorkYouTubeTitle => 'YouTubeに投稿中';

  @override
  String get backgroundWorkTikTokTitle => 'TikTokに投稿中';

  @override
  String get backgroundWorkSubtitle => '他のアプリを使っていても続きます';

  @override
  String get backgroundWorkHintAlways => '他のアプリを使っていても続きます。';

  @override
  String get backgroundWorkHintUnlocked =>
      '他のアプリを使っていても続きます。\n画面をロックすると止まることがあります。';

  @override
  String get backgroundWorkHintInApp => '他のアプリを使ったり画面をロックしたりすると、止まることがあります。';

  @override
  String get backgroundWorkPausedTitle => '一時停止中です';

  @override
  String get backgroundWorkPausedSubtitle => 'アプリを開くと続きから進みます';

  @override
  String textBatchLayoutApplied(int count) {
    return 'テキスト$count個に同じ位置・サイズ・スタイルを適用しました';
  }

  @override
  String get autoCut => '自動カット';

  @override
  String get autoCutHint => '動画を選ぶだけで完成します';

  @override
  String get autoCutThemeTitle => 'テーマを選んでください';

  @override
  String get autoCutEdit => '編集する';

  @override
  String get autoCutMaking => '良い場面を選んで作成中';

  @override
  String get autoCutAgain => '作り直す';

  @override
  String get autoCutChangeVideo => '動画を変更';

  @override
  String get projectSave => 'プロジェクトを保存';

  @override
  String get projectSaved => '保存しました。ホームからいつでも開けます。';

  @override
  String get projectUnsavedTitle => 'プロジェクトを保存しますか？';

  @override
  String get projectSaveAndExit => '保存して終了';

  @override
  String get projectUnsavedExit => '保存せずに終了すると消えます。';

  @override
  String get autoCutPlay => '再生';

  @override
  String get autoCutPause => '一時停止';

  @override
  String get autoCutNoMusic => '音楽を取得できなかったため、音楽なしで作成しました。';

  @override
  String get autoCutNoFootage => '動画が短すぎます。1秒以上の動画を選んでください。';

  @override
  String get autoCutFailed => '作成できませんでした。もう一度お試しください。';

  @override
  String get autoCutAi => 'AIにおまかせ';

  @override
  String get autoCutAiFree => '無料';

  @override
  String get autoCutAiHint =>
      'AIが動画を見て、いいシーンと合うテーマを選び、タイトルと短い言葉も入れます。今の動画はそのまま残るので、いつでも戻れます。';

  @override
  String get autoCutAiMaking => 'AIが動画を見て作成中';

  @override
  String get autoCutAiWatchAd => '作成中に広告を見る';

  @override
  String get autoCutAiSubscribeToUse => '登録してAI自動カットを使う';

  @override
  String get autoCutAiSubscribersOnly => 'AI自動カットは登録者専用です。登録すると毎月クレジットが届きます。';

  @override
  String get autoCutAiFailed => 'AIが動画を作れませんでした。もう一度お試しください。';

  @override
  String get autoCutAiFailedSaved => 'AIが動画を作れませんでした。次は広告なしで作れます。';

  @override
  String get autoCutAiOffline => 'AIに接続できませんでした。通信状況を確認してもう一度お試しください。';

  @override
  String get autoCutAiAdNotFinished => '広告を最後まで見ると、AIが作った動画を見られます。';

  @override
  String get autoCutAiFreeUsed =>
      'このスマホでは無料のAI自動カットを使用済みです。もう一度タップして別の方法で作れます。';

  @override
  String get allInOne => 'AIおまかせ';

  @override
  String get allInOneHint => '動画と写真を選ぶだけで、AIが完成動画を作ります';

  @override
  String get allInOneIntro => '完成後は自由に直せます。';

  @override
  String get allInOneEditorIntro => '自分で入れたテキストと音楽はそのまま残り、元に戻すを1回押せば元どおりです。';

  @override
  String get allInOneHeadline => '場面・タイトル・字幕・音楽までAIが完成';

  @override
  String get allInOneRatioVerticalNote => 'ショート · 9:16';

  @override
  String get allInOneRatioOriginalNote => '撮ったまま';

  @override
  String get allInOneRatioProjectNote => '今の比率のまま';

  @override
  String get allInOneVoiceFemale => '女性の声';

  @override
  String get allInOneVoiceMale => '男性の声';

  @override
  String get allInOneOnCaptions => '字幕';

  @override
  String get allInOneOnMusic => '音楽';

  @override
  String get allInOneOnClosing => '締め';

  @override
  String allInOneUseCredits(int cost) {
    return 'クレジット$cost個で作成';
  }

  @override
  String allInOneCreditsLeft(int balance) {
    return '保有 $balance個';
  }

  @override
  String allInOneAdPerDay(int count) {
    return '1日$count回';
  }

  @override
  String get allInOneStepLooking => '動画を確認';

  @override
  String get allInOneStepListening => '話し声を聞き取り';

  @override
  String get allInOneStepPlanning => '場面と字幕を構成';

  @override
  String get allInOneStepSpeaking => 'ナレーションを作成';

  @override
  String get allInOneStepFinishing => '仕上げ';

  @override
  String get allInOneLengthNote => '長さを書かなければ3分以内で作ります。';

  @override
  String get allInOneRatioVertical => '縦';

  @override
  String get allInOneRatioOriginal => 'オリジナル';

  @override
  String get allInOneDetails => '詳細設定';

  @override
  String get allInOneWishHint => '例）30秒で楽しく、犬を中心に';

  @override
  String get allInOneTitleSection => 'タイトル';

  @override
  String get allInOneTitleStays => 'ずっと上に表示';

  @override
  String get allInOneTitleStart => '最初の5秒だけ';

  @override
  String get allInOneCaptionPlace => '字幕の位置';

  @override
  String get allInOnePlaceTop => '上';

  @override
  String get allInOnePlaceCenter => '中央';

  @override
  String get allInOnePlaceBottom => '下';

  @override
  String get allInOneAdd => '入れるもの';

  @override
  String get allInOneNarration => 'AIナレーション';

  @override
  String get allInOneNarrationBody => '人が話していない部分だけ読みます';

  @override
  String get allInOneSoundWords => '擬音語・擬態語';

  @override
  String get allInOneSoundWordsBody => '「ザブーン」「ドキドキ」などを画面の横に出します';

  @override
  String get allInOneSpeechBody => '人が話す言葉を字幕にします';

  @override
  String get allInOneMusic => '合う音楽';

  @override
  String get allInOneClosing => '締めの言葉';

  @override
  String get allInOneClosingBody => '最後に背景へ締めの一言を出し、音楽を小さくしていきます';

  @override
  String allInOneLongNote(String length) {
    return '$lengthを超える動画は、AIが全体を見てから良い部分を選んで作ります。';
  }

  @override
  String allInOneTooLong(String length) {
    return '動画の合計が$lengthを超えているため作れません。短くしてからもう一度お試しください。';
  }

  @override
  String get allInOneFirstFree => '無料で作る';

  @override
  String get allInOneFirstFreeNote => '最初のAIおまかせは無料です。';

  @override
  String get allInOneRetryFree => '無料でもう一度作る';

  @override
  String get allInOneRetryFreeNote => '前回は完成できなかったため、今回は無料です。';

  @override
  String get allInOneSubscribeToUse => '登録してAIおまかせを使う';

  @override
  String get allInOneSubscribersOnly => 'AIおまかせは登録者専用です。登録すると毎月クレジットが届きます。';

  @override
  String get allInOneLooking => '動画を確認しています';

  @override
  String get allInOneListening => '話し声を聞き取っています';

  @override
  String get allInOnePlanning => 'AIが動画を構成しています';

  @override
  String get allInOneSpeaking => 'ナレーションを作っています';

  @override
  String get allInOneFinishing => '仕上げています';

  @override
  String get allInOneDoneTitle => '動画が完成しました';

  @override
  String get allInOneDoneUnderstood => 'わかりました';

  @override
  String get allInOneDonePlay => '動画を見る';

  @override
  String get allInOneDone => 'AIは間違えることがあるので、字幕を確認してください。';

  @override
  String allInOneMoveCaptions(String page, String button) {
    return '字幕の位置をまとめて変えるには、タイムラインの字幕の行にある「$page」で「$button」をタップしてください。';
  }

  @override
  String get allInOneNoMusic => '音楽は取得できませんでした。';

  @override
  String get allInOneNoVoice => 'ナレーションは作れませんでした。';

  @override
  String get allInOneNoSpeech => '話し声を聞き取れなかったため、話し声の字幕とナレーションは入っていません。';

  @override
  String get allInOneFailed => 'AIが動画を完成できませんでした。もう一度お試しください。';

  @override
  String get allInOneFailedSaved => '動画を完成できませんでした。次の1回は無料で作れます。';

  @override
  String get allInOneOffline => 'AIに接続できませんでした。ネットワークを確認してもう一度お試しください。';

  @override
  String get allInOneWatchAd => '広告を見て作る';

  @override
  String get allInOneWithAd => '広告を見て作る';

  @override
  String allInOneAdNote(int count) {
    return '広告では1日$count回まで作れます。作成中に広告が流れます。';
  }

  @override
  String get allInOneAdUsed => '今日の広告での作成は使い切りました。明日また使えます。';

  @override
  String get allInOneAdNotFinished => '広告を最後まで見ると動画を作れます。';

  @override
  String get allInOneFreeUsed => 'このスマホでは無料のAIおまかせを使用済みです。';

  @override
  String get editorToolEffect => 'エフェクト';

  @override
  String get beatEffects => 'ビート効果';

  @override
  String get effectTabLooks => '色味';

  @override
  String get effectNone => 'なし';

  @override
  String autoCutSeconds(int seconds) {
    return '$seconds秒';
  }

  @override
  String autoCutAboutSeconds(int seconds) {
    return '約$seconds秒';
  }

  @override
  String get homeCutVideo => 'メディアをカット';

  @override
  String get homeCutVideoHint => 'カット・分割・音声抽出';

  @override
  String get videoCutAdd => '動画を追加';

  @override
  String get videoCutExample => '例';

  @override
  String get videoCutExampleResult => '保存される動画';

  @override
  String get videoCutSave => '動画を保存';

  @override
  String get videoCutSound => '音声を抽出';

  @override
  String get videoCutStart => '開始';

  @override
  String get videoCutEnd => '終了';

  @override
  String get videoCutEarlier => '0.1秒前へ';

  @override
  String get videoCutLater => '0.1秒後へ';

  @override
  String get videoCutVideoBusy => '動画を保存しています';

  @override
  String get videoCutSoundBusy => '音声を抽出しています';

  @override
  String get videoCutSaved => 'アルバムに保存しました。続けて別の部分もカットできます。';

  @override
  String get videoCutSoundSaved => 'ミュージックフォルダに保存しました。';

  @override
  String get videoCutNoSound => 'この動画には音声がありません。';

  @override
  String get videoCutFailed => '保存できませんでした。もう一度お試しください。';

  @override
  String get editorToolFrame => '切り抜き';

  @override
  String get clipFrameTurn => '90°回転';

  @override
  String get clipFrameFree => '自由';

  @override
  String get clipFrameReset => 'リセット';

  @override
  String get videoCutKeep => '残す';

  @override
  String get videoCutRemove => '除く';

  @override
  String get videoCutSplit => '分割';

  @override
  String get videoCutKeepHint => '選んだ部分だけを残します。';

  @override
  String get videoCutRemoveHint => '選んだ部分を除き、前後をつなげます。';

  @override
  String get videoCutSplitHint => '動画を複数に分けて別々に保存します。';

  @override
  String get videoCutSplitHere => 'ここで分割';

  @override
  String videoCutSplitEvery(int seconds) {
    return '$seconds秒ごとに分割';
  }

  @override
  String get videoCutSplitShorter => '間隔を短く';

  @override
  String get videoCutSplitLonger => '間隔を長く';

  @override
  String get videoCutSplitClear => 'すべて消去';

  @override
  String videoCutSaveParts(int count) {
    return '動画$count本を保存';
  }

  @override
  String videoCutPartBusy(int index, int count) {
    return '$count本中$index本目を保存しています';
  }

  @override
  String videoCutPartsSaved(int count) {
    return '動画$count本をアルバムに保存しました。';
  }

  @override
  String videoCutPartsSavedFiles(int count) {
    return '動画$count本をフォルダに保存しました。';
  }

  @override
  String videoCutPartsStopped(int count, int total) {
    return '$total本中$count本まで保存しました。';
  }

  @override
  String sceneDeleteTitle(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'captions': 'このシーンの字幕も削除しますか？',
      'captionsVoice': 'このシーンの字幕と音声も削除しますか？',
      'texts': 'このシーンのテキストも削除しますか？',
      'textsVoice': 'このシーンのテキストと音声も削除しますか？',
      'voice': 'このシーンの音声も削除しますか？',
      'other': 'このシーンのテキストと音声も削除しますか？',
    });
    return '$_temp0';
  }

  @override
  String sceneDeleteAll(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'captions': '字幕も削除',
      'captionsVoice': '字幕と音声も削除',
      'texts': 'テキストも削除',
      'textsVoice': 'テキストと音声も削除',
      'voice': '音声も削除',
      'other': 'テキストと音声も削除',
    });
    return '$_temp0';
  }

  @override
  String get sceneDeleteVideo => '動画だけ削除';
}
