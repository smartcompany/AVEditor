import 'dart:convert';

import 'package:aveditor/models/applied_transition.dart';
import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/models/effect_access_tier.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/models/video_effect.dart';
import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/services/auto_cut/auto_cut_theme_service.dart';
import 'package:aveditor/services/premium_usage.dart';
import 'package:aveditor/services/pro_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const catalog = PremiumCatalog(
    transitionAccess: _transitionAccess,
    textAccess: _textAccess,
    effectAccess: _effectAccess,
    lookAccess: _lookAccess,
  );

  VideoProject buildProject() => VideoProject(
    id: 'p',
    sourcePath: '/tmp/s.mp4',
    duration: const Duration(seconds: 9),
    segments: [
      ClipSegment(
        id: 'a',
        start: Duration.zero,
        end: const Duration(seconds: 3),
        transition: const AppliedTransition(
          id: 'cube',
          version: 1,
          duration: Duration(milliseconds: 500),
        ),
      ),
      ClipSegment(
        id: 'b',
        start: const Duration(seconds: 3),
        end: const Duration(seconds: 6),
        transition: const AppliedTransition(
          id: 'dissolve',
          version: 1,
          duration: Duration(milliseconds: 500),
        ),
      ),
      ClipSegment(
        id: 'c',
        start: const Duration(seconds: 6),
        end: const Duration(seconds: 9),
        transition: const AppliedTransition(
          id: 'swap',
          version: 1,
          duration: Duration(milliseconds: 500),
        ),
      ),
    ],
    overlays: [
      TextOverlay(
        id: 't1',
        text: 'neon',
        start: Duration.zero,
        end: const Duration(seconds: 2),
        packItemId: 'pack_neon_pink',
        animationId: 'fade',
      ),
      TextOverlay(
        id: 't2',
        text: 'plain',
        start: Duration.zero,
        end: const Duration(seconds: 2),
        packItemId: 'effect_outline',
      ),
    ],
  );

  test('lists each paid item once with access tier', () {
    final uses = premiumUsesIn(buildProject(), catalog);
    expect(
      uses.map((u) => u.itemId),
      unorderedEquals(['cube', 'swap', 'pack_neon_pink']),
    );
    expect(
      uses.firstWhere((u) => u.itemId == 'cube').accessTier,
      EffectAccessTier.pro,
    );
    expect(
      uses.firstWhere((u) => u.itemId == 'swap').accessTier,
      EffectAccessTier.plus,
    );
  });

  test('Plus unlocks Plus effects but not Pro', () {
    final locked = lockedUsesIn(buildProject(), catalog, PlanTier.plus);
    expect(
      locked.map((u) => u.itemId),
      unorderedEquals(['cube', 'pack_neon_pink']),
    );
  });

  test('Pro unlocks Plus and Pro effects', () {
    expect(lockedUsesIn(buildProject(), catalog, PlanTier.pro), isEmpty);
    expect(lockedUsesIn(buildProject(), catalog, PlanTier.studio), isEmpty);
  });

  test('stripping for free removes all paid items', () {
    final project = buildProject();
    final stripped = withoutLocked(project, catalog, PlanTier.free);

    expect(stripped.segments[0].transition, isNull);
    expect(stripped.segments[1].transition?.id, 'dissolve');
    expect(stripped.segments[2].transition, isNull);

    final neon = stripped.overlays.firstWhere((o) => o.id == 't1');
    expect(neon.packItemId, isNull);
    expect(neon.animationId, isNull);
    expect(neon.text, 'neon');
    expect(
      stripped.overlays.firstWhere((o) => o.id == 't2').packItemId,
      'effect_outline',
    );

    expect(project.segments[0].transition?.id, 'cube');
    expect(project.overlays.first.packItemId, 'pack_neon_pink');
  });

  test('stripping for Plus keeps Plus effects', () {
    final stripped = withoutLocked(buildProject(), catalog, PlanTier.plus);
    expect(stripped.segments[0].transition, isNull); // cube = Pro
    expect(stripped.segments[2].transition?.id, 'swap'); // Plus
    expect(
      stripped.overlays.firstWhere((o) => o.id == 't1').packItemId,
      isNull,
    );
  });

  group('video effects and colour looks', () {
    VideoProject withPicture(String? tier) {
      final project = buildProject()
        ..look = VideoLook.tryParse(_lookJson(tier))
        ..overlays.add(
          TextOverlay(
            id: 'fx',
            text: '',
            kind: OverlayKind.effect,
            effect: VideoEffect.tryParse(_effectJson(tier)),
            start: Duration.zero,
            end: const Duration(seconds: 9),
          ),
        );
      // As after closing and opening the project again.
      return VideoProject.fromJson(
        jsonDecode(jsonEncode(project.toJson())) as Map<String, dynamic>,
        sourcePath: project.sourcePath,
      );
    }

    Iterable<PremiumUseKind> lockedKinds(VideoProject p, PlanTier plan) =>
        lockedUsesIn(p, catalog, plan)
            .map((use) => use.kind)
            .where(
              (k) => k == PremiumUseKind.effect || k == PremiumUseKind.look,
            );

    test('without a tier they are free', () {
      final project = withPicture(null);
      expect(lockedKinds(project, PlanTier.free), isEmpty);
      final kept = withoutLocked(project, catalog, PlanTier.free);
      expect(kept.look?.id, 'mono');
      expect(kept.overlays.any((o) => o.isEffect), isTrue);
    });

    test('Plus ones lock for free users only', () {
      final project = withPicture('plus');
      expect(lockedKinds(project, PlanTier.free), [
        PremiumUseKind.effect,
        PremiumUseKind.look,
      ]);
      expect(lockedKinds(project, PlanTier.plus), isEmpty);
    });

    test('stripping takes them off and leaves the project alone', () {
      final project = withPicture('plus');
      final stripped = withoutLocked(project, catalog, PlanTier.free);
      expect(stripped.look, isNull);
      expect(stripped.overlays.any((o) => o.isEffect), isFalse);
      expect(stripped.overlays, hasLength(2));
      expect(project.look, isNotNull);
      expect(project.overlays, hasLength(3));
    });

    test('an ad for each keeps them', () {
      final stripped = withoutLocked(
        withPicture('plus'),
        catalog,
        PlanTier.free,
        isAdUnlocked: (use) => use.kind == PremiumUseKind.look,
      );
      expect(stripped.look, isNotNull);
      expect(stripped.overlays.any((o) => o.isEffect), isFalse);
    });

    test('a later price change never locks what was free', () {
      void serve(int version, String? tier) =>
          AutoCutThemeService.shared.useForTest(
            jsonEncode({
              'version': version,
              'items': [
                {
                  'id': 't',
                  'titles': {'en': 'T'},
                  'emoji': 'x',
                  'colors': ['#000000', '#FFFFFF'],
                  'musicGenre': 'happy',
                  'clipMs': 2000,
                  'transitionIds': <String>[],
                  'transitionMs': 300,
                  'transitionEvery': 1,
                  'lookId': 'mono',
                  'effectId': 'gold',
                },
              ],
              'looks': [_lookJson(tier)],
              'effects': [_effectJson(tier)],
            }),
          );
      Iterable<PremiumUse> live(VideoProject p) =>
          premiumUsesIn(p, PremiumCatalog.live()).where(
            (u) =>
                u.kind == PremiumUseKind.effect ||
                u.kind == PremiumUseKind.look,
          );
      final service = AutoCutThemeService.shared;

      serve(1, 'plus');
      expect(live(withPicture(null)), isEmpty);
      expect(live(withPicture('plus')).map((u) => u.title), ['Gold', 'Mono']);
      // An auto cut shows it all the same, and saving that asks for the plan.
      final cut = buildProject()
        ..overlays.clear()
        ..look = service.lookOf(service.themes.single)
        ..overlays.add(
          TextOverlay(
            text: '',
            kind: OverlayKind.effect,
            effect: service.effectOf(service.themes.single),
            start: Duration.zero,
            end: const Duration(seconds: 9),
          ),
        );
      final asked = lockedUsesIn(cut, PremiumCatalog.live(), PlanTier.free);
      expect(asked.map((u) => u.title), containsAll(['Gold', 'Mono']));
      expect(lockedKinds(cut, PlanTier.plus), isEmpty);

      serve(2, null);
      expect(live(withPicture('plus')), isEmpty);
      expect(service.lookOf(service.themes.single)?.id, 'mono');
      expect(service.effectOf(service.themes.single)?.id, 'gold');
    });
  });
}

PaidAccess? _effectAccess(VideoEffect effect) => effect.accessTier.isPaid
    ? (title: effect.id, tier: effect.accessTier)
    : null;

PaidAccess? _lookAccess(VideoLook look) =>
    look.accessTier.isPaid ? (title: look.id, tier: look.accessTier) : null;

Map<String, Object?> _effectJson(String? tier) => {
  'id': 'gold',
  'titles': {'en': 'Gold'},
  'colors': ['#5A3E12', '#1C1206'],
  'loopMs': 3000,
  'layers': [
    {
      'shape': 'dot',
      'colors': ['#FFC94D'],
      'count': 1,
      'size': [0.02, 0.1],
      'opacity': 1,
      'cycles': 1,
      'drift': [0, 0],
      'sway': 0,
      'spin': 0,
    },
  ],
  'accessTier': ?tier,
};

Map<String, Object?> _lookJson(String? tier) => {
  'id': 'mono',
  'titles': {'en': 'Mono'},
  'matrix': List.filled(20, 0),
  'accessTier': ?tier,
};

({String title, EffectAccessTier tier})? _transitionAccess(String id) {
  return switch (id) {
    'cube' => (title: 'Cube', tier: EffectAccessTier.pro),
    'swap' => (title: 'Swap', tier: EffectAccessTier.plus),
    _ => null,
  };
}

({String title, EffectAccessTier tier})? _textAccess(String id) {
  return switch (id) {
    'pack_neon_pink' => (title: 'Neon Pink', tier: EffectAccessTier.pro),
    _ => null,
  };
}
