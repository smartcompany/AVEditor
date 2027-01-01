import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/utils/gallery_albums.dart';
import 'package:aveditor/widgets/gallery_filter_tabs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photo_manager/photo_manager.dart';

AssetPathEntity _album(
  String name, {
  PMDarwinAssetCollectionSubtype? subtype,
  bool isAll = false,
}) => AssetPathEntity(
  id: name,
  name: name,
  isAll: isAll,
  albumTypeEx: AlbumType(darwin: DarwinAlbumType(subtype: subtype)),
);

void main() {
  test('system albums are localized, own albums keep their name', () async {
    final ko = await AppLocalizations.delegate.load(const Locale('ko'));
    expect(_album('Recents', isAll: true).label(ko), '최근 항목');
    expect(
      _album(
        'Selfies',
        subtype: PMDarwinAssetCollectionSubtype.smartAlbumSelfPortraits,
      ).label(ko),
      '셀피',
    );
    expect(
      _album(
        'My trip',
        subtype: PMDarwinAssetCollectionSubtype.albumRegular,
      ).label(ko),
      'My trip',
    );
  });

  test('ofKind narrows an album to one media kind', () {
    final all = _album('Recents', isAll: true);
    expect(all.ofKind(GalleryKind.video).type, RequestType.video);
    expect(all.ofKind(GalleryKind.photo).type, RequestType.image);
    expect(all.ofKind(GalleryKind.photo).filterOption, isNull);
    final live = all.ofKind(GalleryKind.live);
    expect(live.type, RequestType.image);
    expect((live.filterOption! as FilterOptionGroup).onlyLivePhotos, isTrue);
  });

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets(
      'the album menu scrolls and picks, kinds fit on one line ($locale)',
      (tester) async {
        tester.view.physicalSize = const Size(320, 600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        AssetPathEntity? picked;
        final albums = [
          _album('Recents', isAll: true),
          for (var i = 0; i < 15; i++) _album('Album number $i'),
        ];
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark(),
            locale: locale,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              appBar: AppBar(
                title: GalleryAlbumMenu(
                  albums: albums,
                  selectedId: 'Recents',
                  onSelect: (a) => picked = a,
                ),
                bottom: GalleryKindTabs(
                  kinds: GalleryKind.values,
                  selected: GalleryKind.video,
                  onSelect: (_) {},
                ),
              ),
            ),
          ),
        );
        final last = find.byKey(
          const ValueKey('gallery-album-Album number 14'),
        );
        expect(last, findsNothing);
        await tester.tap(find.byKey(const Key('gallery-album-menu')));
        await tester.pumpAndSettle();
        await tester.ensureVisible(last);
        await tester.pumpAndSettle();
        await tester.tap(last);
        await tester.pumpAndSettle();
        expect(picked?.id, 'Album number 14');
        expect(last, findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
