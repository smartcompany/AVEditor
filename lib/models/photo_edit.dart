import 'dart:ui';

/// Output shape for the photo tools. [aspect] is width / height; null keeps
/// the photo's own shape.
enum PhotoRatio {
  original(null),
  square(1),
  portrait45(4 / 5),
  story916(9 / 16),
  classic34(3 / 4),
  landscape169(16 / 9);

  const PhotoRatio(this.aspect);

  final double? aspect;

  /// Short label shown on the chip ("1:1"); [original] has a localised one.
  String get ratioLabel => switch (this) {
    PhotoRatio.original => '',
    PhotoRatio.square => '1:1',
    PhotoRatio.portrait45 => '4:5',
    PhotoRatio.story916 => '9:16',
    PhotoRatio.classic34 => '3:4',
    PhotoRatio.landscape169 => '16:9',
  };
}

/// What fills the canvas around a fitted photo.
enum CanvasBackground { blur, white, black }

/// One collage arrangement: cells as fractions of the frame (0…1).
class CollageLayout {
  const CollageLayout(this.id, this.cells);

  final String id;
  final List<Rect> cells;

  int get count => cells.length;
}

Rect _r(double l, double t, double w, double h) =>
    Rect.fromLTWH(l, t, w, h);

List<Rect> _grid(int cols, int rows) => [
  for (var y = 0; y < rows; y++)
    for (var x = 0; x < cols; x++) _r(x / cols, y / rows, 1 / cols, 1 / rows),
];

const _third = 1 / 3;

/// Arrangements that hold exactly [count] photos (2…9), most common first.
List<CollageLayout> collageLayoutsFor(int count) {
  switch (count) {
    case 2:
      return [
        CollageLayout('2-cols', _grid(2, 1)),
        CollageLayout('2-rows', _grid(1, 2)),
      ];
    case 3:
      return [
        CollageLayout('3-left', [
          _r(0, 0, 0.5, 1),
          _r(0.5, 0, 0.5, 0.5),
          _r(0.5, 0.5, 0.5, 0.5),
        ]),
        CollageLayout('3-top', [
          _r(0, 0, 1, 0.5),
          _r(0, 0.5, 0.5, 0.5),
          _r(0.5, 0.5, 0.5, 0.5),
        ]),
        CollageLayout('3-cols', _grid(3, 1)),
        CollageLayout('3-rows', _grid(1, 3)),
      ];
    case 4:
      return [
        CollageLayout('4-grid', _grid(2, 2)),
        CollageLayout('4-top', [
          _r(0, 0, 1, 0.6),
          _r(0, 0.6, _third, 0.4),
          _r(_third, 0.6, _third, 0.4),
          _r(2 * _third, 0.6, _third, 0.4),
        ]),
        CollageLayout('4-rows', _grid(1, 4)),
      ];
    case 5:
      return [
        CollageLayout('5-top', [
          _r(0, 0, 0.5, 0.5),
          _r(0.5, 0, 0.5, 0.5),
          _r(0, 0.5, _third, 0.5),
          _r(_third, 0.5, _third, 0.5),
          _r(2 * _third, 0.5, _third, 0.5),
        ]),
        CollageLayout('5-left', [
          _r(0, 0, 0.5, 1),
          _r(0.5, 0, 0.25, 0.5),
          _r(0.75, 0, 0.25, 0.5),
          _r(0.5, 0.5, 0.25, 0.5),
          _r(0.75, 0.5, 0.25, 0.5),
        ]),
      ];
    case 6:
      return [
        CollageLayout('6-2x3', _grid(2, 3)),
        CollageLayout('6-3x2', _grid(3, 2)),
      ];
    case 7:
      return [
        CollageLayout('7-top', [
          _r(0, 0, 1, 0.4),
          ...[
            for (final c in _grid(3, 2))
              _r(c.left, 0.4 + c.top * 0.6, c.width, c.height * 0.6),
          ],
        ]),
      ];
    case 8:
      return [
        CollageLayout('8-2x4', _grid(2, 4)),
        CollageLayout('8-4x2', _grid(4, 2)),
      ];
    case 9:
      return [CollageLayout('9-grid', _grid(3, 3))];
  }
  return const [];
}

/// Fewest / most photos a collage takes.
const kCollageMinPhotos = 2;
const kCollageMaxPhotos = 9;

/// Most photos batch edit takes at once (memory and save time).
const kBatchMaxPhotos = 30;
