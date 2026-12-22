import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/utils/gallery_albums.dart';
import 'package:aveditor/widgets/editor_dock_chrome.dart';
import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';

/// Albums side by side where the title would be; swipes when they do not fit.
class GalleryAlbumTabs extends StatelessWidget {
  const GalleryAlbumTabs({
    super.key,
    required this.albums,
    required this.selectedId,
    required this.onSelect,
  });

  final List<AssetPathEntity> albums;
  final String? selectedId;
  final ValueChanged<AssetPathEntity> onSelect;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      // Fades at the right edge: there is more to swipe to.
      shaderCallback: (bounds) => const LinearGradient(
        colors: [Colors.black, Colors.black, Colors.transparent],
        stops: [0, 0.92, 1],
      ).createShader(bounds),
      child: SingleChildScrollView(
        key: const Key('gallery-album-tabs'),
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.only(left: 6, right: 28),
        child: Row(
          children: [
            for (final album in albums)
              Builder(
                key: ValueKey('gallery-album-${album.id}'),
                builder: (tabContext) {
                  final selected = album.id == selectedId;
                  return Semantics(
                    button: true,
                    selected: selected,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(AppRadius.m),
                      onTap: () {
                        Scrollable.ensureVisible(
                          tabContext,
                          alignment: 0.4,
                          duration: const Duration(milliseconds: 200),
                        );
                        onSelect(album);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 12,
                        ),
                        child: Text(
                          album.label(l10n),
                          style: TextStyle(
                            fontSize: 17,
                            height: 1.2,
                            fontWeight: selected
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: selected ? AppTheme.ink : AppTheme.muted,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

/// Videos | Photos | Live Photos, evenly spread under the albums.
class GalleryKindTabs extends StatelessWidget implements PreferredSizeWidget {
  const GalleryKindTabs({
    super.key,
    required this.kinds,
    required this.selected,
    required this.onSelect,
  });

  final List<GalleryKind> kinds;
  final GalleryKind selected;
  final ValueChanged<GalleryKind> onSelect;

  @override
  Size get preferredSize => const Size.fromHeight(44);

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: preferredSize.height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final kind in kinds)
            Expanded(
              child: EditorDockTabLabel(
                key: ValueKey('gallery-kind-${kind.name}'),
                label: kind.label(context.l10n),
                selected: kind == selected,
                onTap: () => onSelect(kind),
              ),
            ),
        ],
      ),
    );
  }
}
