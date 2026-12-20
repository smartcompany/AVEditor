import 'dart:ui';

/// Colour looks shared by the thumbnail editor and the photo tools.
/// [matrix] is a 4×5 colour matrix (null: unchanged); [swatch] is the dot
/// shown in the picker.
class PhotoFilter {
  const PhotoFilter(this.id, this.swatch, this.matrix);

  final String id;
  final Color swatch;
  final List<double>? matrix;
}

const kPhotoFilters = <PhotoFilter>[
  PhotoFilter('none', Color(0xFFFFFFFF), null),
  PhotoFilter('warm', Color(0xFFE7B089), <double>[
    1.2, 0, 0, 0, 12, //
    0, 1.05, 0, 0, 0, //
    0, 0, 0.85, 0, 0, //
    0, 0, 0, 1, 0, //
  ]),
  PhotoFilter('cool', Color(0xFF8FB4E8), <double>[
    0.85, 0, 0, 0, 0, //
    0, 1, 0, 0, 0, //
    0, 0, 1.2, 0, 12, //
    0, 0, 0, 1, 0, //
  ]),
  PhotoFilter('vivid', Color(0xFFE25B5B), <double>[
    1.35, -0.15, -0.15, 0, 0, //
    -0.15, 1.35, -0.15, 0, 0, //
    -0.15, -0.15, 1.35, 0, 0, //
    0, 0, 0, 1, 0, //
  ]),
  PhotoFilter('mono', Color(0xFFBDBDBD), <double>[
    0.33, 0.33, 0.33, 0, 0, //
    0.33, 0.33, 0.33, 0, 0, //
    0.33, 0.33, 0.33, 0, 0, //
    0, 0, 0, 1, 0, //
  ]),
];

/// Brightness (-1…1, adds up to ±80 per channel) and contrast (-1…1,
/// scales around mid-grey) as one colour matrix; null when both are 0.
List<double>? adjustMatrix({double brightness = 0, double contrast = 0}) {
  if (brightness == 0 && contrast == 0) return null;
  final c = 1 + contrast * 0.6;
  final offset = 128 * (1 - c) + brightness * 80;
  return <double>[
    c, 0, 0, 0, offset, //
    0, c, 0, 0, offset, //
    0, 0, c, 0, offset, //
    0, 0, 0, 1, 0, //
  ];
}

/// [second] applied after [first]; null when both are null.
List<double>? combineMatrices(List<double>? first, List<double>? second) {
  if (first == null) return second;
  if (second == null) return first;
  final out = List<double>.filled(20, 0);
  for (var row = 0; row < 4; row++) {
    for (var col = 0; col < 5; col++) {
      var sum = col == 4 ? second[row * 5 + 4] : 0.0;
      for (var k = 0; k < 4; k++) {
        sum += second[row * 5 + k] * first[k * 5 + col];
      }
      out[row * 5 + col] = sum;
    }
  }
  return out;
}
