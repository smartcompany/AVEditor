import 'package:aveditor/services/all_in_one/all_in_one_stills.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/widgets/app_ui.dart';
import 'package:aveditor/widgets/photo_card.dart';
import 'package:flutter/material.dart';

/// One of the user's pictures, filling its place. Plain while there is none.
class AllInOnePicture extends StatelessWidget {
  const AllInOnePicture(this.still, {super.key});

  final AllInOneStill? still;

  /// Enough for the largest place it is shown in.
  static const _pixels = 512;

  @override
  Widget build(BuildContext context) {
    final still = this.still;
    return ColoredBox(
      color: const Color(0xFF4A3A63),
      child: still == null
          ? const SizedBox.expand()
          : SizedBox.expand(
              child: RotatedBox(
                quarterTurns: still.quarterTurns,
                child: Image(
                  image: ResizeImage(
                    FileImage(still.file),
                    width: _pixels,
                    height: _pixels,
                    policy: ResizeImagePolicy.fit,
                  ),
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => const SizedBox.expand(),
                ),
              ),
            ),
    );
  }
}

/// The user's clips, an arrow, and the frame of the video to come.
class AllInOneHero extends StatelessWidget {
  const AllInOneHero({
    super.key,
    required this.stills,
    required this.clips,
    required this.aspect,
    required this.ratioLabel,
  });

  final List<AllInOneStill> stills;

  /// How many clips and photos there are: one photo makes one card.
  final int clips;

  /// Width / height of the finished video.
  final double aspect;

  /// Empty: none is shown.
  final String ratioLabel;

  static const _width = 350.0;
  static const _height = 132.0;
  static const _cards = [
    (left: 14.0, top: 16.0, turn: -0.10),
    (left: 60.0, top: 40.0, turn: 0.03),
    (left: 106.0, top: 14.0, turn: 0.12),
  ];

  @override
  Widget build(BuildContext context) {
    // Spread over what there is.
    final shown = [
      for (var i = 0; i < _cards.length && i < stills.length; i++)
        stills[i *
            stills.length ~/
            (stills.length < _cards.length ? stills.length : _cards.length)],
    ];
    final cards = shown.length == 1 && clips == 1 ? [_cards[1]] : _cards;
    final box = aspect >= 1
        ? Size(_height * 0.9, _height * 0.9 / aspect)
        : Size(_height * aspect, _height);
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: SizedBox(
        width: _width,
        height: _height,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            for (final (i, card) in cards.indexed)
              Positioned(
                left: card.left,
                top: card.top,
                child: _Arriving(
                  key: ValueKey(i < shown.length),
                  child: PhotoCard(
                    width: 64,
                    height: 84,
                    turn: card.turn,
                    child: AllInOnePicture(i < shown.length ? shown[i] : null),
                  ),
                ),
              ),
            const Positioned(
              left: 192,
              top: 50,
              child: Icon(
                Icons.arrow_forward_rounded,
                color: Colors.white,
                size: 30,
              ),
            ),
            Positioned(
              left: 232,
              width: 118,
              top: 0,
              bottom: 0,
              child: Center(
                child: AnimatedContainer(
                  key: const Key('all-in-one-result-frame'),
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                  width: box.width,
                  height: box.height,
                  decoration: BoxDecoration(
                    color: const Color(0x38000000),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.white70, width: 1.5),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.auto_awesome_rounded,
                          size: 26,
                          color: Colors.white,
                        ),
                        if (ratioLabel.isNotEmpty) ...[
                          const SizedBox(height: 5),
                          Text(
                            ratioLabel,
                            style: const TextStyle(
                              fontSize: 12,
                              height: 1.2,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ],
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
}

/// Jumps into place once.
class _Arriving extends StatelessWidget {
  const _Arriving({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(
      begin: MediaQuery.disableAnimationsOf(context) ? 1 : 0.8,
      end: 1,
    ),
    duration: const Duration(milliseconds: 320),
    curve: Curves.easeOutBack,
    builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
    child: child,
  );
}

/// One of two or more frames to choose from: its shape, name and use.
class FrameChoice extends StatelessWidget {
  const FrameChoice({
    super.key,
    required this.aspect,
    required this.title,
    required this.note,
    required this.selected,
    required this.onTap,
  });

  /// Width / height.
  final double aspect;
  final String title;
  final String note;
  final bool selected;
  final VoidCallback onTap;

  static const _side = 33.0;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppTheme.ink : AppTheme.muted;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? AppTheme.surfaceElevated : AppTheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.l),
          side: BorderSide(
            color: selected ? AppTheme.ink : Colors.transparent,
            width: 1.5,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.m,
              vertical: 14,
            ),
            child: Row(
              children: [
                SizedBox.square(
                  dimension: _side + 3,
                  child: Center(
                    child: Container(
                      width: aspect >= 1 ? _side : _side * aspect,
                      height: aspect >= 1 ? _side / aspect : _side,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(color: color, width: 2),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      OneLineText(
                        title,
                        alignment: Alignment.centerLeft,
                        style: AppType.body.copyWith(
                          fontWeight: FontWeight.w600,
                          color: color,
                        ),
                      ),
                      OneLineText(
                        note,
                        alignment: Alignment.centerLeft,
                        style: AppType.caption.copyWith(fontSize: 12),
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
