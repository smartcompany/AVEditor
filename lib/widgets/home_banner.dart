import 'dart:math' as math;

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/widgets/app_ui.dart';
import 'package:aveditor/widgets/glow_backdrop.dart';
import 'package:aveditor/widgets/photo_card.dart';
import 'package:flutter/material.dart';

/// One page of [HomeBanner], in the order shown. Each says what the app does
/// for the user in a small picture, and opens it.
enum HomeBannerPage {
  allInOne([Color(0xFFB0509A), Color(0xFF6C55C4)]),
  captions([Color(0xFF3F7FD0), Color(0xFF3A58B4)]),
  autoCut([Color(0xFFD0703F), Color(0xFFA8446A)]);

  const HomeBannerPage(this.colors);

  final List<Color> colors;

  String title(AppLocalizations l10n) => switch (this) {
    allInOne => l10n.allInOne,
    captions => l10n.autoCaptionsTitle,
    autoCut => l10n.autoCut,
  };

  String headline(AppLocalizations l10n) => switch (this) {
    allInOne => l10n.homeBannerAllInOne,
    captions => l10n.homeBannerCaptions,
    autoCut => l10n.homeBannerAutoCut,
  };
}

/// The top of Home, behind the title: pages that each play a short story of
/// what the feature does, then turn by themselves until the first touch.
class HomeBanner extends StatefulWidget {
  const HomeBanner({super.key, required this.onOpen});

  /// Height below the status bar, the title's row included.
  static const height = 284.0;

  static const pageTime = Duration(seconds: 5);

  final ValueChanged<HomeBannerPage> onOpen;

  @override
  State<HomeBanner> createState() => _HomeBannerState();
}

class _HomeBannerState extends State<HomeBanner> {
  static const _pages = HomeBannerPage.values;

  /// Far from the start, so the first page can be swiped both ways.
  static final _first = _pages.length * 1000;

  final _controller = PageController(initialPage: _first);
  int _page = _first;
  bool _touched = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Photos come in on a beat: none may still be loading then.
    for (final photo in _Shot.photos) {
      precacheImage(AssetImage(_Shot.assetOf(photo)), context);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _next() {
    if (_touched || !_controller.hasClients) return;
    // A sheet or dialog is open over Home.
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    _controller.nextPage(
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeInOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.15,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Listener(
            onPointerDown: (_) => _touched = true,
            child: PageView.builder(
              key: const Key('home-banner'),
              controller: _controller,
              onPageChanged: (page) => setState(() => _page = page),
              itemBuilder: (context, index) {
                final page = _pages[index % _pages.length];
                return _BannerPage(
                  page: page,
                  onTap: () => widget.onOpen(page),
                  art: _Story(
                    playing: index == _page,
                    onTold: _next,
                    builder: (context, at) => _BannerArt(page: page, at: at),
                  ),
                );
              },
            ),
          ),
          Positioned(
            right: AppSpace.page,
            bottom: 30,
            child: IgnorePointer(
              child: _Dots(
                count: _pages.length,
                current: _page % _pages.length,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Plays a page's picture from its start each time the page comes up, over
/// and over while it stays. Rests by itself under another screen.
class _Story extends StatefulWidget {
  const _Story({
    required this.playing,
    required this.onTold,
    required this.builder,
  });

  final bool playing;

  /// [HomeBanner.pageTime] has passed.
  final VoidCallback onTold;

  /// Gets the seconds since the start.
  final Widget Function(BuildContext context, double at) builder;

  @override
  State<_Story> createState() => _StoryState();
}

class _StoryState extends State<_Story> with SingleTickerProviderStateMixin {
  /// Longer than a page stays, so its end is only seen after a touch.
  static const _length = 7.0;
  static const _fade = 0.4;

  /// Everything is in place: shown to people who turned motion off.
  static const _still = 4.2;

  static final _toldAt =
      HomeBanner.pageTime.inMilliseconds / Duration.millisecondsPerSecond;

  late final _clock = AnimationController(
    vsync: this,
    upperBound: _length,
    duration: Duration(
      milliseconds: (_length * Duration.millisecondsPerSecond).round(),
    ),
  )..addListener(_onTick);
  bool _told = false;
  bool _motionOff = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final motionOff = MediaQuery.disableAnimationsOf(context);
    if (motionOff == _motionOff && _clock.isAnimating) return;
    _motionOff = motionOff;
    _play();
  }

  @override
  void didUpdateWidget(_Story old) {
    super.didUpdateWidget(old);
    if (old.playing != widget.playing) _play();
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  void _play() {
    if (_motionOff) {
      _clock.value = _still;
      return;
    }
    // Sliding away: stays as it was.
    if (!widget.playing) {
      _clock.stop();
      return;
    }
    _told = false;
    _clock.value = 0;
    _clock.repeat();
  }

  void _onTick() {
    final due = _clock.value >= _toldAt;
    if (due && !_told && !_motionOff) widget.onTold();
    _told = due;
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _clock,
        builder: (context, _) {
          final at = _clock.value;
          return Opacity(
            opacity: 1 - _part(at, _length - _fade, _fade),
            child: widget.builder(context, at),
          );
        },
      ),
    );
  }
}

/// How much of a step is done [at] a time, 0 to 1.
double _part(
  double at,
  double start,
  double seconds, [
  Curve curve = Curves.linear,
]) => curve.transform(((at - start) / seconds).clamp(0.0, 1.0));

class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.current});

  final int count;
  final int current;

  static const _size = 5.0;
  static const _currentWidth = 16.0;
  static const _gap = 4.0;

  static double widthOf(int count) =>
      (count - 1) * (_size + _gap) + _currentWidth;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: _gap,
      children: [
        for (var i = 0; i < count; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            width: i == current ? _currentWidth : _size,
            height: _size,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: i == current ? 1 : 0.4),
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
          ),
      ],
    );
  }
}

class _BannerPage extends StatelessWidget {
  const _BannerPage({
    required this.page,
    required this.art,
    required this.onTap,
  });

  final HomeBannerPage page;
  final Widget art;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final headline = page.headline(l10n);
    return Semantics(
      button: true,
      label: '${page.title(l10n)}, $headline',
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        key: ValueKey('home-banner-${page.name}'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: GlowBackdrop(
          colors: page.colors,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.page,
              0,
              AppSpace.page,
              AppSpace.l,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Align(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SizedBox(
                      width: _BannerArt.width,
                      height: _BannerArt.height,
                      child: art,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  page.title(l10n),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.caption.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Colors.white.withValues(alpha: 0.8),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.only(
                    right:
                        _Dots.widthOf(HomeBannerPage.values.length) +
                        AppSpace.m,
                  ),
                  child: Row(
                    children: [
                      Flexible(
                        child: OneLineText(
                          headline,
                          alignment: Alignment.centerLeft,
                          style: AppType.title.copyWith(
                            fontSize: 23,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: Colors.white,
                        size: 26,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The picture of a page, [at] seconds into its story. Photos: CC0 (Unsplash,
/// via Wikimedia Commons), the ones of the store screenshots.
class _BannerArt extends StatelessWidget {
  const _BannerArt({required this.page, required this.at});

  static const width = 350.0;
  static const height = 146.0;

  final HomeBannerPage page;
  final double at;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Stack(
      clipBehavior: Clip.none,
      children: switch (page) {
        HomeBannerPage.allInOne => _clipsToVideo(l10n),
        HomeBannerPage.captions => _talkWithCaptions(l10n),
        HomeBannerPage.autoCut => _shotsOnMusic(),
      },
    );
  }

  /// A slow camera move while the rest plays.
  double get _closer => 1 + 0.025 * at;

  /// Photos are picked one by one, an arrow, then the finished video with its
  /// title and caption.
  List<Widget> _clipsToVideo(AppLocalizations l10n) => [
    _picked('snow_1', left: 8, top: 20, turn: -0.10, from: 0.2),
    _picked('snow_2', left: 54, top: 46, turn: 0.03, from: 0.65),
    _picked('snow_3', left: 100, top: 18, turn: 0.12, from: 1.1),
    Positioned(
      left: 186,
      top: 56,
      child: Opacity(
        opacity: _part(at, 1.75, 0.25),
        child: Transform.translate(
          offset: Offset(-22 * (1 - _part(at, 1.75, 0.4, Curves.easeOut)), 0),
          child: const Icon(
            Icons.arrow_forward_rounded,
            color: Colors.white,
            size: 30,
          ),
        ),
      ),
    ),
    Positioned(
      left: 234,
      top: 0,
      child: _PopIn(
        at: at,
        from: 2.15,
        child: _Shot(
          'snow_3',
          width: 108,
          height: height,
          zoom: _closer,
          children: [
            Positioned(
              left: 6,
              right: 6,
              top: 12,
              child: _PopIn(
                at: at,
                from: 2.75,
                child: OneLineText(
                  l10n.homeBannerVideoTitle,
                  style: const TextStyle(
                    color: Color(0xFF9CFF7A),
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                    shadows: [
                      Shadow(blurRadius: 1, color: Colors.black),
                      Shadow(blurRadius: 5, color: Colors.black),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              left: 8,
              right: 8,
              bottom: 12,
              child: Center(
                child: _PopIn(
                  at: at,
                  from: 3.25,
                  child: _Caption(
                    l10n.homeBannerVideoCaption,
                    fontSize: 10.5,
                    color: Colors.white,
                    background: Colors.black54,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  ];

  Widget _picked(
    String photo, {
    required double left,
    required double top,
    required double turn,
    required double from,
  }) {
    return Positioned(
      left: left,
      top: top,
      child: _PopIn(
        at: at,
        from: from,
        child: _Shot(
          photo,
          width: 66,
          height: 87,
          turn: turn,
          children: [
            Positioned(
              left: 5,
              top: 5,
              child: _PopIn(
                at: at,
                from: from + 0.25,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppTheme.accent,
                    shape: BoxShape.circle,
                  ),
                  child: Padding(
                    padding: EdgeInsets.all(2),
                    child: Icon(
                      Icons.check_rounded,
                      color: Colors.white,
                      size: 13,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Someone talks, and the captions write themselves line by line.
  List<Widget> _talkWithCaptions(AppLocalizations l10n) => [
    Positioned(
      left: 117,
      top: 0,
      child: _Shot('talk', width: 116, height: height, zoom: _closer),
    ),
    Positioned(
      right: 218,
      top: 30,
      child: _PopIn(
        at: at,
        from: 0.6,
        child: _Caption(
          l10n.homeBannerTalk1,
          written: _part(at, 0.8, 0.8),
          fontSize: 14,
          color: const Color(0xFF17171A),
          background: Colors.white,
        ),
      ),
    ),
    Positioned(
      left: 168,
      top: 96,
      child: _PopIn(
        at: at,
        from: 2,
        child: _Caption(
          l10n.homeBannerTalk2,
          written: _part(at, 2.2, 1.2),
          fontSize: 15,
          color: const Color(0xFF17171A),
          background: const Color(0xFFFFE94D),
        ),
      ),
    ),
  ];

  static const _cuts = ['cut_1', 'cut_2', 'cut_3', 'cut_4'];

  /// The photos jump in on the beat, then change places on every second one.
  List<Widget> _shotsOnMusic() {
    final beat = _Beat(at);
    final moves = math.max(0, (beat.count - _cuts.length) ~/ 2);
    return [
      Positioned(
        left: 0,
        right: 0,
        top: 6,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (var i = 0; i < _cuts.length; i++)
              _PopIn(
                at: at,
                from: _Beat.timeOf(i),
                child: Transform.scale(
                  // Every second photo jumps on this beat, the others next.
                  scale:
                      1 + (beat.count.isEven == i.isEven ? 0.1 : 0) * beat.hit,
                  child: _Shot(
                    _cuts[(i + moves) % _cuts.length],
                    width: 82,
                    height: 94,
                    turn: (i.isEven ? 0.05 : -0.05) * beat.hit,
                    zoom: 1 + 0.15 * beat.hit,
                  ),
                ),
              ),
          ],
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        height: 30,
        child: CustomPaint(painter: _MusicBars(at)),
      ),
    ];
  }
}

/// The beat of the auto cut page's music.
class _Beat {
  _Beat(double at) : _beats = (at - _first) / _every;

  static const _first = 0.3;
  static const _every = 0.5;

  static double timeOf(int beat) => _first + beat * _every;

  final double _beats;

  /// Which beat it is, -1 before the first.
  int get count => math.max(-1, _beats.floor());

  /// 1 right on the beat, gone before the next.
  double get hit =>
      _beats < 0 ? 0 : math.pow(1 - (_beats - _beats.floor()), 3).toDouble();
}

/// Not there before [from], then jumps into place.
class _PopIn extends StatelessWidget {
  const _PopIn({required this.at, required this.from, required this.child});

  final double at;
  final double from;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: _part(at, from, 0.15),
      child: Transform.scale(
        scale: 0.6 + 0.4 * _part(at, from, 0.35, Curves.easeOutBack),
        child: child,
      ),
    );
  }
}

/// The soundtrack: jumps on the beat, brighter up to where it has played.
class _MusicBars extends CustomPainter {
  const _MusicBars(this.at);

  final double at;

  static const _count = 44;
  static const _width = 4.0;

  @override
  void paint(Canvas canvas, Size size) {
    final hit = _Beat(at).hit;
    final played = _part(at, 0, _StoryState._toldAt) * _count;
    final step = (size.width - _width) / (_count - 1);
    for (var i = 0; i < _count; i++) {
      final full = 10 + (i * 7 % 11) * 2.0;
      final sway = 0.5 + 0.15 * math.sin(at * 9 + i * 0.9);
      final height = full * (sway + 0.35 * hit);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(i * step, (size.height - height) / 2, _width, height),
          const Radius.circular(2),
        ),
        Paint()..color = Colors.white.withValues(alpha: i < played ? 1 : 0.4),
      );
    }
  }

  @override
  bool shouldRepaint(_MusicBars old) => old.at != at;
}

class _Shot extends StatelessWidget {
  const _Shot(
    this.name, {
    required this.width,
    required this.height,
    this.turn = 0,
    this.zoom = 1,
    this.children = const [],
  });

  static const photos = [
    'snow_1',
    'snow_2',
    'snow_3',
    'talk',
    ..._BannerArt._cuts,
  ];

  static String assetOf(String name) => 'assets/home_banner/$name.jpg';

  /// One of [photos].
  final String name;
  final double width;
  final double height;

  /// Radians.
  final double turn;

  /// The photo inside its frame, from 1.
  final double zoom;

  /// Over the photo.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return PhotoCard(
      width: width,
      height: height,
      turn: turn,
      child: Stack(
        children: [
          Positioned.fill(
            child: Transform.scale(
              scale: zoom,
              alignment: const Alignment(0, -0.4),
              child: Image.asset(
                assetOf(name),
                fit: BoxFit.cover,
                gaplessPlayback: true,
              ),
            ),
          ),
          ...children,
        ],
      ),
    );
  }
}

class _Caption extends StatelessWidget {
  const _Caption(
    this.text, {
    required this.fontSize,
    required this.color,
    required this.background,
    this.written = 1,
  });

  final String text;
  final double fontSize;
  final Color color;
  final Color background;

  /// How much of the text is there, 0 to 1. The box has its full size.
  final double written;

  @override
  Widget build(BuildContext context) {
    final letters = text.characters;
    final shown = (letters.length * written).round();
    final style = TextStyle(
      color: color,
      fontSize: fontSize,
      height: 1.25,
      fontWeight: FontWeight.w800,
    );
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: fontSize * 0.75,
        vertical: fontSize * 0.4,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(fontSize * 0.6),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text.rich(
          TextSpan(
            text: letters.take(shown).string,
            children: [
              TextSpan(
                text: letters.skip(shown).string,
                style: const TextStyle(color: Colors.transparent),
              ),
            ],
          ),
          maxLines: 1,
          style: style,
        ),
      ),
    );
  }
}
