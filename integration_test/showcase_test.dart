import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/services/export_service.dart';
import 'package:aveditor/services/showcase_sample_service.dart';
import 'package:aveditor/services/video_probe_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/widgets/home_showcase.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';

/// First-run home showcase (S1) and the "try the sample" project (S2).
void main() {
  initBinding();

  setUpAll(ensureFirebase);

  testWidgets('S1 showcase card plays the clip with timed captions', (
    tester,
  ) async {
    var tapped = false;
    const texts = ['첫 자막', '둘째 자막', '셋째 자막'];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        locale: const Locale('ko'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(20),
            child: Center(
              child: HomeShowcase(
                title: 'AI가 자막까지 달아줘요',
                body: '여행 영상을 넣으면 AI가 장면을 보고 자막을 만들어요.',
                sampleLabel: '샘플로 체험하기',
                badge: 'AI 자막',
                cues: ShowcaseSample.cues(texts),
                onTrySample: () => tapped = true,
              ),
            ),
          ),
        ),
      ),
    );
    await pumpUntil(
      tester,
      () => find.text(texts.first).evaluate().isNotEmpty,
      reason: 'first caption while the clip plays',
    );
    await screenshot(tester, 'S1_showcase');
    await pumpUntil(
      tester,
      () => find.text(texts[1]).evaluate().isNotEmpty,
      reason: 'caption follows the clip',
      timeout: const Duration(seconds: 8),
    );
    await tester.tap(find.byKey(const Key('home-showcase-try')));
    expect(tapped, isTrue);
  });

  testWidgets('S2 sample project has the captions and exports', (
    tester,
  ) async {
    const texts = ['첫 자막', '둘째 자막', '셋째 자막'];
    final id = await const ShowcaseSampleService().createProject(
      cues: ShowcaseSample.cues(texts),
      name: '샘플',
    );
    final project = await loadSaved(id);
    expect(project.name, '샘플');
    expect(project.overlays.map((o) => o.text).toList(), texts);
    expect(project.overlays.first.start, Duration.zero);
    expect(project.overlays.last.end, const Duration(seconds: 12));

    await pushEditor(tester, id);
    await settle(tester, const Duration(seconds: 1));
    await screenshot(tester, 'S2_sample_editor');

    final out = await const ExportService().exportToFile(project);
    final duration = await const VideoProbeService().readDuration(out);
    expect(duration!.inMilliseconds, closeTo(12000, 100));
  });
}
