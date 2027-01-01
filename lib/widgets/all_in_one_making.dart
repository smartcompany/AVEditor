import 'dart:math' as math;

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/services/all_in_one/all_in_one_service.dart';
import 'package:aveditor/services/all_in_one/all_in_one_stills.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/widgets/all_in_one_pictures.dart';
import 'package:aveditor/widgets/photo_card.dart';
import 'package:flutter/material.dart';

/// The AI at work: light runs over the user's own pictures, and the steps are
/// ticked off one by one.
class AllInOneMaking extends StatelessWidget {
  const AllInOneMaking({
    super.key,
    required this.stills,
    required this.phase,
    required this.progress,
    required this.speaks,
  });

  final List<AllInOneStill> stills;
  final AllInOnePhase phase;

  /// Of [phase], 0 to 1; null while it can't be told.
  final double? progress;

  /// A narration is made.
  final bool speaks;

  /// Where each phase begins on the bar, and how long it usually goes on
  /// when it can't tell how far it is.
  static const _begins = {
    AllInOnePhase.looking: (at: 0.0, takes: Duration(seconds: 8)),
    AllInOnePhase.listening: (at: 0.35, takes: Duration(seconds: 6)),
    AllInOnePhase.planning: (at: 0.45, takes: Duration(seconds: 25)),
    AllInOnePhase.speaking: (at: 0.75, takes: Duration(seconds: 8)),
    AllInOnePhase.finishing: (at: 0.93, takes: Duration(seconds: 4)),
  };

  /// A phase that can't tell stops short of the next.
  static const _unsure = 0.9;

  static double _endOf(AllInOnePhase phase) =>
      phase == AllInOnePhase.values.last
      ? 1
      : _begins[AllInOnePhase.values[phase.index + 1]]!.at;

  String _now(AppLocalizations l10n) => switch (phase) {
    AllInOnePhase.looking => l10n.allInOneLooking,
    AllInOnePhase.listening => l10n.allInOneListening,
    AllInOnePhase.planning => l10n.allInOnePlanning,
    AllInOnePhase.speaking => l10n.allInOneSpeaking,
    AllInOnePhase.finishing => l10n.allInOneFinishing,
  };

  static String _step(AppLocalizations l10n, AllInOnePhase phase) =>
      switch (phase) {
        AllInOnePhase.looking => l10n.allInOneStepLooking,
        AllInOnePhase.listening => l10n.allInOneStepListening,
        AllInOnePhase.planning => l10n.allInOneStepPlanning,
        AllInOnePhase.speaking => l10n.allInOneStepSpeaking,
        AllInOnePhase.finishing => l10n.allInOneStepFinishing,
      };

  Widget _bar() {
    final (:at, :takes) = _begins[phase]!;
    final known = progress;
    return TweenAnimationBuilder<double>(
      tween: Tween(
        end: at + (_endOf(phase) - at) * (known ?? _unsure).clamp(0.0, 1.0),
      ),
      duration: known == null ? takes : const Duration(milliseconds: 320),
      curve: Curves.easeOut,
      builder: (_, value, _) => LinearProgressIndicator(
        key: const Key('all-in-one-bar'),
        value: value,
        minHeight: 6,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        backgroundColor: AppTheme.surfaceElevated,
      ),
    );
  }

  Widget _row(AppLocalizations l10n, AllInOnePhase step) {
    final done = step.index < phase.index;
    final now = step == phase;
    return Padding(
      key: Key('all-in-one-step-${step.name}'),
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          SizedBox.square(
            dimension: 24,
            child: now
                ? const Padding(
                    padding: EdgeInsets.all(3),
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  )
                : Icon(
                    done ? Icons.check_circle_rounded : Icons.circle_outlined,
                    size: 23,
                    color: done ? AppTheme.accent : AppTheme.surfaceElevated,
                  ),
          ),
          const SizedBox(width: AppSpace.m),
          Expanded(
            child: Text(
              _step(l10n, step),
              style: AppType.headline.copyWith(
                fontWeight: now ? FontWeight.w700 : FontWeight.w500,
                color: done || now ? AppTheme.ink : AppTheme.muted,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return LayoutBuilder(
      builder: (context, box) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.page),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AllInOneScan(
                stills: stills,
                // What the steps leave of the screen.
                height: (box.maxHeight - 320).clamp(120.0, 260.0),
              ),
              const SizedBox(height: AppSpace.xl),
              Text(
                _now(l10n),
                textAlign: TextAlign.center,
                style: AppType.title.copyWith(color: Colors.white),
              ),
              const SizedBox(height: AppSpace.l),
              SizedBox(
                width: 250,
                child: Column(
                  children: [
                    _bar(),
                    const SizedBox(height: AppSpace.m),
                    for (final step in AllInOnePhase.values)
                      if (speaks || step != AllInOnePhase.speaking)
                        _row(l10n, step),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A light runs down the picture in the middle; then the next one is there.
class AllInOneScan extends StatefulWidget {
  const AllInOneScan({super.key, required this.stills, required this.height});

  final List<AllInOneStill> stills;
  final double height;

  @override
  State<AllInOneScan> createState() => _AllInOneScanState();
}

class _AllInOneScanState extends State<AllInOneScan>
    with SingleTickerProviderStateMixin {
  late final _sweep = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..addStatusListener(_onStatus);
  int _middle = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _sweep.reset();
    } else if (!_sweep.isAnimating) {
      _sweep.forward();
    }
  }

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  void _onStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    setState(() => _middle++);
    _sweep.forward(from: 0);
  }

  AllInOneStill? _at(int index) => widget.stills.isEmpty
      ? null
      : widget.stills[index % widget.stills.length];

  Widget _fading(AllInOneStill? still) => AnimatedSwitcher(
    duration: const Duration(milliseconds: 350),
    layoutBuilder: (current, previous) =>
        Stack(fit: StackFit.expand, children: [...previous, ?current]),
    child: AllInOnePicture(still, key: ValueKey(still?.file.path)),
  );

  Widget _beside(int index, {required bool left}) {
    final height = widget.height / 2;
    return Positioned(
      left: left ? 0 : null,
      right: left ? null : 0,
      top: height / 2,
      child: Opacity(
        opacity: 0.5,
        child: PhotoCard(
          width: height * 0.74,
          height: height,
          turn: left ? -0.12 : 0.12,
          child: _fading(_at(index)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final height = widget.height;
    final width = height * 0.63;
    return SizedBox(
      width: width + height * 0.52,
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // One picture stands alone.
          if (widget.stills.length > 1) ...[
            _beside(_middle + 1, left: false),
            _beside(
              _middle + math.max(1, widget.stills.length - 1),
              left: true,
            ),
          ],
          Center(
            child: PhotoCard(
              width: width,
              height: height,
              radius: 20,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _fading(_at(_middle)),
                  AnimatedBuilder(
                    animation: _sweep,
                    builder: (_, light) => Opacity(
                      opacity: _sweep.isAnimating ? 1 : 0,
                      child: FractionalTranslation(
                        translation: Offset(
                          0,
                          Curves.easeInOut.transform(_sweep.value) * 1.4 - 1,
                        ),
                        child: light,
                      ),
                    ),
                    child: const DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: Colors.white, width: 2),
                        ),
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: [0.6, 1],
                          colors: [Color(0x00FF9CD0), Color(0x80FF9CD0)],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
