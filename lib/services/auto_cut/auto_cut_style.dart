/// Look of an auto cut: how long clips stay, which transitions join them and
/// which catalog music goes with it.
///
/// [transitionIds] are free catalog effects. The service also drops any that
/// the live catalog has since made paid, so an auto cut never asks for an ad.
enum AutoCutStyle {
  travel(
    musicGenre: 'travel',
    clipLength: Duration(milliseconds: 2400),
    transitionIds: ['slowpush', 'crosszoom', 'slidefadeleft', 'softzoom'],
    transitionLength: Duration(milliseconds: 450),
    transitionEvery: 1,
  ),
  daily(
    musicGenre: 'chillout',
    clipLength: Duration(milliseconds: 3200),
    transitionIds: ['dissolve', 'crossblur', 'filmfade'],
    transitionLength: Duration(milliseconds: 600),
    transitionEvery: 1,
  ),
  upbeat(
    musicGenre: 'energetic',
    clipLength: Duration(milliseconds: 1400),
    transitionIds: ['whipleft', 'punch', 'zoomin', 'whipup'],
    transitionLength: Duration(milliseconds: 300),
    transitionEvery: 2,
  );

  const AutoCutStyle({
    required this.musicGenre,
    required this.clipLength,
    required this.transitionIds,
    required this.transitionLength,
    required this.transitionEvery,
  });

  /// Genre query of the music catalog (see [CatalogGenre.query]).
  final String musicGenre;

  /// Wanted time on screen per clip; snapped to whole beats of the music.
  final Duration clipLength;

  final List<String> transitionIds;
  final Duration transitionLength;

  /// Every Nth cut gets a transition, the others are hard cuts.
  final int transitionEvery;
}
