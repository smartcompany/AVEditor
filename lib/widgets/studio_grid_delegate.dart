import 'dart:math' as math;

import 'package:flutter/rendering.dart';

/// Grid for editor studio panels (transitions, text looks, stickers).
///
/// Phones keep [minColumns] per row; when the panel is wide (Mac window,
/// iPad) more columns are added so a tile never grows past [maxTileExtent]
/// instead of each tile stretching to a quarter of the width.
class StudioGridDelegate extends SliverGridDelegate {
  const StudioGridDelegate({
    this.minColumns = 4,
    this.maxTileExtent = 100,
    this.mainAxisSpacing = 8,
    this.crossAxisSpacing = 8,
    this.childAspectRatio = 1,
  });

  final int minColumns;
  final double maxTileExtent;
  final double mainAxisSpacing;
  final double crossAxisSpacing;
  final double childAspectRatio;

  int columnsFor(double width) {
    final fit = ((width + crossAxisSpacing) / (maxTileExtent + crossAxisSpacing))
        .floor();
    return math.max(minColumns, fit);
  }

  @override
  SliverGridLayout getLayout(SliverConstraints constraints) {
    return SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: columnsFor(constraints.crossAxisExtent),
      mainAxisSpacing: mainAxisSpacing,
      crossAxisSpacing: crossAxisSpacing,
      childAspectRatio: childAspectRatio,
    ).getLayout(constraints);
  }

  @override
  bool shouldRelayout(StudioGridDelegate oldDelegate) {
    return oldDelegate.minColumns != minColumns ||
        oldDelegate.maxTileExtent != maxTileExtent ||
        oldDelegate.mainAxisSpacing != mainAxisSpacing ||
        oldDelegate.crossAxisSpacing != crossAxisSpacing ||
        oldDelegate.childAspectRatio != childAspectRatio;
  }
}
