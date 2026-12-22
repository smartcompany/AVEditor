import 'package:aveditor/l10n/app_localizations.dart';
import 'package:photo_manager/photo_manager.dart';

/// Media kind tab in the library picker.
enum GalleryKind {
  video,
  photo,
  live;

  RequestType get requestType =>
      this == GalleryKind.video ? RequestType.video : RequestType.image;

  String label(AppLocalizations l10n) => switch (this) {
    GalleryKind.video => l10n.galleryKindVideos,
    GalleryKind.photo => l10n.galleryKindPhotos,
    GalleryKind.live => l10n.galleryKindLivePhotos,
  };

  String emptyText(AppLocalizations l10n) => switch (this) {
    GalleryKind.video => l10n.galleryEmptyVideos,
    GalleryKind.photo => l10n.galleryEmptyPhotos,
    GalleryKind.live => l10n.galleryEmptyLivePhotos,
  };
}

extension GalleryAlbumX on AssetPathEntity {
  PMDarwinAssetCollectionSubtype? get _subtype => albumTypeEx?.darwin?.subtype;

  /// The same album holding only [kind] (live photos are photos too, so
  /// [GalleryKind.photo] keeps them).
  AssetPathEntity ofKind(GalleryKind kind) => copyWith(
    type: kind.requestType,
    filterOption: kind == GalleryKind.live
        ? FilterOptionGroup(onlyLivePhotos: true)
        : null,
  );

  /// iOS's "Videos" and "Live Photos" albums: the kind tabs already do that.
  bool get repeatsKindTab =>
      _subtype == PMDarwinAssetCollectionSubtype.smartAlbumVideos ||
      _subtype == PMDarwinAssetCollectionSubtype.smartAlbumLivePhotos;

  /// For the logs: the system album type, never a name the user typed.
  String get logName => isAll ? 'recents' : _subtype?.name ?? 'other';

  /// System albums in the app's language (iOS can hand them over in English);
  /// the user's own albums keep their name.
  String label(AppLocalizations l10n) {
    if (isAll) return l10n.galleryAlbumRecents;
    return switch (_subtype) {
      PMDarwinAssetCollectionSubtype.smartAlbumRecentlyAdded =>
        l10n.galleryAlbumRecentlySaved,
      PMDarwinAssetCollectionSubtype.smartAlbumFavorites =>
        l10n.galleryAlbumFavorites,
      PMDarwinAssetCollectionSubtype.smartAlbumSelfPortraits =>
        l10n.galleryAlbumSelfies,
      PMDarwinAssetCollectionSubtype.smartAlbumDepthEffect =>
        l10n.galleryAlbumPortrait,
      PMDarwinAssetCollectionSubtype.smartAlbumScreenshots =>
        l10n.galleryAlbumScreenshots,
      PMDarwinAssetCollectionSubtype.smartAlbumScreenRecordings =>
        l10n.galleryAlbumScreenRecordings,
      PMDarwinAssetCollectionSubtype.smartAlbumPanoramas =>
        l10n.galleryAlbumPanoramas,
      PMDarwinAssetCollectionSubtype.smartAlbumTimelapses =>
        l10n.galleryAlbumTimelapse,
      PMDarwinAssetCollectionSubtype.smartAlbumSlomoVideos =>
        l10n.galleryAlbumSlomo,
      PMDarwinAssetCollectionSubtype.smartAlbumCinematic =>
        l10n.galleryAlbumCinematic,
      PMDarwinAssetCollectionSubtype.smartAlbumBursts =>
        l10n.galleryAlbumBursts,
      PMDarwinAssetCollectionSubtype.smartAlbumLongExposures =>
        l10n.galleryAlbumLongExposure,
      PMDarwinAssetCollectionSubtype.smartAlbumAnimated =>
        l10n.galleryAlbumAnimated,
      PMDarwinAssetCollectionSubtype.smartAlbumSpatial =>
        l10n.galleryAlbumSpatial,
      _ => name,
    };
  }
}
