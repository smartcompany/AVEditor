import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/utils/gallery_albums.dart';
import 'package:aveditor/widgets/editor_dock_chrome.dart';
import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';

/// The open album where the title would be; a tap lists the others below it.
class GalleryAlbumMenu extends StatelessWidget {
  const GalleryAlbumMenu({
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
    final current = albums.where((a) => a.id == selectedId).firstOrNull;
    if (current == null) return const SizedBox.shrink();
    final screen = MediaQuery.sizeOf(context);
    return MenuAnchor(
      style: MenuStyle(
        backgroundColor: const WidgetStatePropertyAll(AppTheme.surfaceElevated),
        // Long album lists scroll inside the menu.
        maximumSize: WidgetStatePropertyAll(
          Size(screen.width * 0.8, screen.height * 0.6),
        ),
      ),
      menuChildren: [
        for (final album in albums)
          MenuItemButton(
            key: ValueKey('gallery-album-${album.id}'),
            onPressed: () => onSelect(album),
            trailingIcon: album.id == selectedId
                ? const Icon(Icons.check_rounded, color: AppTheme.accent)
                : null,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: screen.width * 0.55),
              child: Text(
                album.label(l10n),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16,
                  color: AppTheme.ink,
                  fontWeight: album.id == selectedId
                      ? FontWeight.w700
                      : FontWeight.w500,
                ),
              ),
            ),
          ),
      ],
      builder: (context, menu, _) => Semantics(
        button: true,
        child: InkWell(
          key: const Key('gallery-album-menu'),
          borderRadius: BorderRadius.circular(AppRadius.m),
          onTap: () => menu.isOpen ? menu.close() : menu.open(),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    current.label(l10n),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 17,
                      height: 1.2,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.ink,
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 22,
                  color: AppTheme.ink,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Videos | Photos | Live Photos, evenly spread under the album name.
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
