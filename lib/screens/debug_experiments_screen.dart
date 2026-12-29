import 'dart:async';

import 'package:aveditor/services/experiment_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/widgets/app_ui.dart';
import 'package:flutter/material.dart';

/// Debug builds only (opened from Settings): picks the A or B screen of each
/// test on this phone, whatever the dashboard says. Not translated: users
/// never see it.
class DebugExperimentsScreen extends StatefulWidget {
  const DebugExperimentsScreen({super.key});

  @override
  State<DebugExperimentsScreen> createState() => _DebugExperimentsScreenState();
}

class _DebugExperimentsScreenState extends State<DebugExperimentsScreen> {
  static const _titles = {
    ExperimentService.autoCutIntro: '자동 컷',
    ExperimentService.videoCutIntro: '영상 자르기',
    ExperimentService.newVideoIntro: '새 영상',
  };
  static const _labels = {
    ExperimentService.album: '앨범 바로 열기',
    'menu': '기능 화면 먼저 보기',
    ExperimentService.empty: '빈 프로젝트 먼저 열기',
  };

  void _force(String test, String? variant) {
    // The choice counts at once; only keeping it takes a moment.
    unawaited(ExperimentService.shared.force(test, variant));
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('A/B 화면 확인')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpace.page),
        children: [
          Text(
            '고른 화면은 이 폰의 디버그 앱에만 바로 적용되고, 대시보드 결과에는 세지 않아요.',
            style: AppType.caption.copyWith(color: AppTheme.muted),
          ),
          for (final MapEntry(key: test, value: (a, b))
              in ExperimentService.variants.entries) ...[
            const SizedBox(height: AppSpace.xl),
            AppSectionLabel(_titles[test] ?? test),
            const SizedBox(height: AppSpace.s),
            AppGroup(
              children: [
                for (final (variant, title) in [
                  (null, '대시보드 설정대로'),
                  (a, 'A · ${_labels[a] ?? a}'),
                  (b, 'B · ${_labels[b] ?? b}'),
                ])
                  AppRow(
                    key: Key('ab-$test-${variant ?? 'server'}'),
                    title: title,
                    trailing: ExperimentService.shared.forcedOf(test) == variant
                        ? const Icon(
                            Icons.check_rounded,
                            color: AppTheme.accent,
                          )
                        : null,
                    onTap: () => _force(test, variant),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
