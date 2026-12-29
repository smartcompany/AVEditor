import 'dart:async';
import 'dart:io';

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/screens/export_share_screen.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'support/editor_channels.dart';

class _FakePlayer extends VideoPlayerPlatform {
  @override
  Future<void> init() async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async => 1;

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => Stream.value(
    VideoEvent(
      eventType: VideoEventType.initialized,
      duration: const Duration(seconds: 10),
      size: const Size(90, 160),
    ),
  );

  @override
  Widget buildViewWithOptions(VideoViewOptions options) => const SizedBox();

  @override
  Future<Duration> getPosition(int playerId) async => Duration.zero;

  @override
  Future<void> setLooping(int playerId, bool looping) async {}

  @override
  Future<void> setVolume(int playerId, double volume) async {}

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}

  @override
  Future<void> play(int playerId) async {}

  @override
  Future<void> pause(int playerId) async {}

  @override
  Future<void> dispose(int playerId) async {}
}

void main() {
  testWidgets('first export: asks once the share page closes, then not again', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final dir = Directory.systemTemp.createTempSync('review_prompt');
    addTearDown(() => dir.deleteSync(recursive: true));
    mockEditorChannels(dir);
    VideoPlayerPlatform.instance = _FakePlayer();
    // The cover strip asks ffmpeg for stills; it finds none here.
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('flutter.arthenica.com/ffmpeg_kit_event'),
      (_) async => null,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('flutter.arthenica.com/ffmpeg_kit'),
      (call) async => switch (call.method) {
        'ffmpegSession' || 'ffprobeSession' || 'mediaInformationSession' => {
          'sessionId': 1,
          'createTime': 0,
          'startTime': 0,
          'command': '',
        },
        'abstractSessionGetReturnCode' => 1,
        'getLogLevel' => 0,
        _ => null,
      },
    );
    var asked = 0;
    messenger.setMockMethodCallHandler(
      const MethodChannel('dev.britannio.in_app_review'),
      (call) async {
        if (call.method == 'requestReview') asked++;
        return call.method == 'isAvailable' ? true : null;
      },
    );
    final video = File('${dir.path}/out.mp4')..writeAsBytesSync([0]);

    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        theme: AppTheme.dark(),
        locale: const Locale('ko'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(body: Text('editor')),
      ),
    );

    Future<void> openAndClose() async {
      final askedBefore = asked;
      unawaited(
        navigator.currentState!.push(
          MaterialPageRoute<void>(
            fullscreenDialog: true,
            builder: (_) => ExportShareScreen(
              project: VideoProject(
                id: 'p',
                sourcePath: video.path,
                duration: const Duration(seconds: 10),
              ),
              preparedExportPath: video.path,
            ),
          ),
        ),
      );
      await settleWithFiles(tester, until: find.byIcon(Icons.ios_share));
      await settleWithFiles(tester);
      expect(find.byType(ExportShareScreen), findsOneWidget);
      expect(asked, askedBefore);
      navigator.currentState!.pop();
      await settleWithFiles(tester, gone: find.byType(ExportShareScreen));
      await settleWithFiles(tester);
    }

    await openAndClose();
    expect(asked, 1);
    expect(find.byType(AlertDialog), findsNothing);

    await openAndClose();
    expect(asked, 1);
  });
}
