import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Lets the editor open in a widget test: files go to [docs], and the video
/// and sound plugins, which have no native side here, only say they are ready.
void mockEditorChannels(Directory docs) {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(
    const MethodChannel('plugins.flutter.io/path_provider'),
    (_) async => docs.path,
  );
  void answerNothing(String name, [void Function(Object? args)? onCall]) {
    messenger.setMockMethodCallHandler(MethodChannel(name), (call) async {
      onCall?.call(call.arguments);
      return null;
    });
  }

  const engine = 'com.smartcompany.aveditor/native_video_engine';
  messenger.setMockMethodCallHandler(
    const MethodChannel(engine),
    (call) async => call.method == 'prepareTimeline' ? {'textureId': 1} : null,
  );
  answerNothing('$engine/events');
  answerNothing('com.llfbandit.record/messages');
  answerNothing('xyz.luan/audioplayers.global');
  answerNothing('xyz.luan/audioplayers.global/events');
  // Each player sends its events over a channel of its own.
  answerNothing('xyz.luan/audioplayers', (args) {
    if (args case {'playerId': final String id}) {
      answerNothing('xyz.luan/audioplayers/events/$id');
    }
  });
}

/// Files are read and written in real time, step by step. Goes on until
/// [until] is on screen, or [gone] no longer is, when given: how long that
/// takes depends on what else the machine is doing.
Future<void> settleWithFiles(
  WidgetTester tester, {
  Finder? until,
  Finder? gone,
}) async {
  for (var i = 0; i < (until == null && gone == null ? 40 : 1000); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 8)),
    );
    await tester.pump(const Duration(milliseconds: 40));
    if (until != null && until.evaluate().isNotEmpty) return;
    if (gone != null && gone.evaluate().isEmpty) return;
  }
}
