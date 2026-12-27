import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:aveditor/firebase_options.dart';
import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/models/canvas_ratio.dart';
import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/main.dart';
import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/navigation/app_navigator.dart';
import 'package:aveditor/screens/editor_screen.dart';
import 'package:aveditor/services/app_settings_service.dart';
import 'package:aveditor/services/media_pick_batch.dart';
import 'package:aveditor/services/native_video_engine.dart';
import 'package:aveditor/services/project_storage_service.dart';
import 'package:aveditor/services/video_import_service.dart';
import 'package:aveditor/widgets/canvas_ratio_sheet.dart';
import 'package:aveditor/widgets/timeline_widget.dart';
import 'package:aveditor/widgets/video_preview.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'fake_ai.dart';

const storage = ProjectStorageService();

/// Aspect comparisons allow for even-pixel rounding in native render sizes.
const aspectTolerance = 0.01;

late IntegrationTestWidgetsFlutterBinding binding;

/// Also cuts the app off from the real AI: tests never pay for a run.
void initBinding() {
  binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  FakeAi.shared.install();
}

Future<void> ensureFirebase() async {
  if (Firebase.apps.isNotEmpty) return;
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (e) {
    debugPrint('[it] Firebase init failed: $e');
  }
}

/// Pumps until [condition] holds, failing with [reason] after [timeout].
Future<void> pumpUntil(
  WidgetTester tester,
  bool Function() condition, {
  required String reason,
  Duration timeout = const Duration(seconds: 20),
}) async {
  final end = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(end)) {
      fail('Timed out waiting for: $reason');
    }
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Lets real time pass while frames keep pumping (native callbacks, saves).
Future<void> settle(WidgetTester tester, Duration duration) async {
  final end = DateTime.now().add(duration);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// First-run tips overlay the timeline and swallow gestures.
Future<void> skipCoachMarks() async {
  const settings = AppSettingsService();
  await settings.setSeenEditorOnboarding();
  await settings.setSeenSplitTransitionTip();
  await settings.setSeenSplitReorderTip();
  await settings.setSeenTextChromeTip();
  await settings.setSeenNotificationPrefPrompt();
}

/// Creates a project from [paths] in order and opens it in the editor.
Future<String> openEditor(
  WidgetTester tester,
  List<String> paths, {
  VideoImportService? importService,
}) async {
  final id = await storage.createFromImports(MediaPickBatch.paths(paths));
  await pushEditor(tester, id, importService: importService);
  return id;
}

/// Shows the editor for saved project [id] on a fresh navigator stack.
Future<void> pushEditor(
  WidgetTester tester,
  String id, {
  VideoImportService? importService,
  bool waitForPreview = true,
}) async {
  await skipCoachMarks();
  // pumpWidget with the same app keeps the old route stack, so close the
  // previous test's editor first: it owns the single native engine.
  await tester.pumpWidget(const AveditorApp());
  AppNavigator.key.currentState!.popUntil((route) => route.isFirst);
  await settle(tester, const Duration(milliseconds: 800));
  final ready = Completer<void>();
  unawaited(
    AppNavigator.key.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => EditorScreen(
          projectId: id,
          importService: importService,
          onReady: () {
            if (!ready.isCompleted) ready.complete();
          },
        ),
      ),
    ),
  );
  await pumpUntil(tester, () => ready.isCompleted, reason: 'editor ready');
  // An empty timeline (every clip deleted) has no preview to wait for.
  if (waitForPreview) {
    await waitForNativePreview(tester);
  } else {
    await settle(tester, const Duration(seconds: 1));
  }
}

/// Waits until the native timeline compositor is live and has settled.
Future<void> waitForNativePreview(WidgetTester tester) async {
  await pumpUntil(
    tester,
    () => NativeVideoEngine.instance.isTimelineActive,
    reason: 'native timeline preview',
  );
  await settle(tester, const Duration(milliseconds: 800));
}

double nativePreviewAspect() {
  final engine = NativeVideoEngine.instance;
  return engine.previewWidth / engine.previewHeight;
}

double editorCanvasAspect(WidgetTester tester) {
  final preview = tester.widget<VideoPreviewWithOverlays>(
    find.byType(VideoPreviewWithOverlays),
  );
  return preview.canvasAspectRatio;
}

List<String> timelineMediaIds(WidgetTester tester) {
  final timeline = tester.widget<TimelineWidget>(find.byType(TimelineWidget));
  return [for (final s in timeline.segments) s.mediaId ?? ''];
}

Future<VideoProject> loadSaved(String id) async {
  final project = await storage.load(id);
  if (project == null) fail('project $id not saved');
  return project;
}

/// Long-presses clip [from] and drops it into slot [to], the same gesture a
/// user makes. Mirrors TimelineWidget's equal-width reorder strip: 55px cells,
/// the pressed clip's cell centered on its packed clip.
Future<void> dragClip(
  WidgetTester tester, {
  required int from,
  required int to,
}) async {
  const cell = 55.0;
  final segments = timelineSegments(tester);
  var startMs = 0;
  for (var i = 0; i < from; i++) {
    startMs += segments[i].duration.inMilliseconds;
  }
  final midMs = startMs + segments[from].duration.inMilliseconds ~/ 2;
  // Park the dragged clip under the centre so it is on screen.
  await panPlayheadTo(tester, midMs);
  final playhead = timelinePlayhead(tester).inMilliseconds;
  final clipCenterX = timelineX(tester, midMs, playheadMs: playhead);
  final stripLeft = clipCenterX - cell / 2 - from * cell;
  // Just past the target slot's center so the last neighbor swap happens,
  // but short of the next center.
  final direction = to > from ? 1 : -1;
  final targetX = stripLeft + to * cell + cell / 2 + direction * 12;

  final press = Offset(clipCenterX, filmstripY(tester));
  final gesture = await tester.startGesture(press);
  await settle(tester, const Duration(milliseconds: 650));
  const steps = 12;
  final dx = targetX - press.dx;
  for (var i = 0; i < steps; i++) {
    await gesture.moveBy(Offset(dx / steps, 0));
    await tester.pump(const Duration(milliseconds: 30));
  }
  await gesture.up();
  await settle(tester, const Duration(milliseconds: 300));
}

var _surfaceConverted = false;

Future<void> screenshot(WidgetTester tester, String name) async {
  // Android captures a converted Flutter surface. The binding reverts it at
  // the end of each test, so convert once per test.
  if (Platform.isAndroid && !_surfaceConverted) {
    await binding.convertFlutterSurfaceToImage();
    _surfaceConverted = true;
    addTearDown(() => _surfaceConverted = false);
  }
  await tester.pump();
  try {
    await binding.takeScreenshot(name);
  } catch (e) {
    debugPrint('[it] screenshot $name failed: $e');
  }
}

/// Screenshot as PNG bytes (also recorded under [name] in the run report).
Future<Uint8List?> screenshotBytes(WidgetTester tester, String name) async {
  if (Platform.isAndroid && !_surfaceConverted) {
    await binding.convertFlutterSurfaceToImage();
    _surfaceConverted = true;
    addTearDown(() => _surfaceConverted = false);
  }
  await tester.pump();
  try {
    return Uint8List.fromList(await binding.takeScreenshot(name));
  } catch (e) {
    debugPrint('[it] screenshot $name failed: $e');
    return null;
  }
}

/// Timeline + button picks these files instead of opening the photo library.
class FakeImportService extends VideoImportService {
  FakeImportService();

  List<String> next = const [];

  @override
  Future<MediaPickBatch> pickFromGallery(
    BuildContext context, {
    bool askSource = false,
    double? frameAspect,
    VoidCallback? onPicked,
    VoidCallback? onSystemPicker,
  }) async {
    return MediaPickBatch.paths(next);
  }
}

AppLocalizations l10n(WidgetTester tester) =>
    AppLocalizations.of(tester.element(find.byType(EditorScreen)));

List<ClipSegment> timelineSegments(WidgetTester tester) =>
    tester.widget<TimelineWidget>(find.byType(TimelineWidget)).segments;

Duration timelinePlayhead(WidgetTester tester) =>
    tester.widget<TimelineWidget>(find.byType(TimelineWidget)).playhead;

Rect trackSurface(WidgetTester tester) {
  final surface = find.descendant(
    of: find.byType(TimelineWidget),
    matching: find.byWidgetPredicate(
      (w) => w is Listener && w.key is GlobalKey && w.onPointerDown != null,
    ),
  );
  return tester.getRect(surface);
}

double pxPerMs(WidgetTester tester) =>
    tester.state<TimelineWidgetState>(find.byType(TimelineWidget)).debugPxPerMs;

/// Screen x of sequence time [ms] while the playhead is at [playheadMs].
double timelineX(WidgetTester tester, int ms, {int playheadMs = 0}) {
  return trackSurface(tester).center.dx + (ms - playheadMs) * pxPerMs(tester);
}

/// Middle of the filmstrip row (video track top area).
double filmstripY(WidgetTester tester) => trackSurface(tester).top + 18;

Future<void> tapAt(WidgetTester tester, Offset at) async {
  await tester.tapAt(at);
  await settle(tester, const Duration(milliseconds: 400));
}

/// Brings sequence time [ms] under the centre playhead, then taps the clip
/// there. Works wherever the playhead was left by earlier edits.
Future<void> selectClipAt(WidgetTester tester, int ms) async {
  await panPlayheadTo(tester, ms);
  await tapAt(
    tester,
    Offset(trackSurface(tester).center.dx, filmstripY(tester)),
  );
}

Future<void> tapIcon(WidgetTester tester, IconData icon) async {
  await tester.tap(find.byIcon(icon).last);
  await settle(tester, const Duration(milliseconds: 500));
}

Future<void> undo(WidgetTester tester) => tapIcon(tester, Icons.undo);
Future<void> redo(WidgetTester tester) => tapIcon(tester, Icons.redo);

Future<void> deleteSelected(WidgetTester tester) =>
    tapIcon(tester, Icons.delete_outline_rounded);

Future<void> splitAtPlayhead(WidgetTester tester) =>
    tapIcon(tester, Icons.content_cut_rounded);

/// Pans the strip slowly (no fling) so the playhead lands on [ms].
Future<void> panPlayheadTo(WidgetTester tester, int ms) async {
  final surface = trackSurface(tester);
  // Empty lane area below the clip track pans time without grabbing a clip.
  final start = Offset(surface.center.dx, surface.top + 110);
  final dx = -(ms - timelinePlayhead(tester).inMilliseconds) * pxPerMs(tester);
  final gesture = await tester.startGesture(start);
  const steps = 20;
  for (var i = 0; i < steps; i++) {
    await gesture.moveBy(Offset(dx / steps, 0));
    await tester.pump(const Duration(milliseconds: 40));
  }
  // Hold still so release velocity is ~0 and the strip does not fling.
  await settle(tester, const Duration(milliseconds: 300));
  await gesture.up();
  await settle(tester, const Duration(milliseconds: 600));
}

/// Opens the canvas ratio bar and picks [ratio].
Future<void> chooseCanvasRatio(WidgetTester tester, CanvasRatio ratio) async {
  final text = l10n(tester);
  if (find.byType(CanvasRatioBar).evaluate().isEmpty) {
    final current = find.text(text.canvasRatioOriginal).evaluate().isNotEmpty
        ? text.canvasRatioOriginal
        : CanvasRatio.values
              .map((r) => r.ratioLabel)
              .firstWhere(
                (l) => l.isNotEmpty && find.text(l).evaluate().isNotEmpty,
              );
    await tester.tap(find.text(current).first);
    await settle(tester, const Duration(milliseconds: 500));
  }
  final label = ratio == CanvasRatio.original
      ? text.canvasRatioOriginal
      : ratio.ratioLabel;
  await tester.tap(
    find.descendant(
      of: find.byType(CanvasRatioBar),
      matching: find.text(label),
    ),
  );
  await settle(tester, const Duration(milliseconds: 800));
}

/// Taps the + at the end of the clip track (uses [FakeImportService.next]).
Future<void> tapAddMedia(WidgetTester tester) async {
  await tester.tap(find.byTooltip(l10n(tester).addTimelineMedia).first);
  await settle(tester, const Duration(milliseconds: 500));
}

/// Taps the cut after clip [index] and applies the first real transition.
Future<String> applyFirstTransitionAtCut(WidgetTester tester, int index) async {
  final segments = timelineSegments(tester);
  var cutMs = 0;
  for (var i = 0; i <= index; i++) {
    cutMs += segments[i].duration.inMilliseconds;
  }
  await panPlayheadTo(tester, cutMs);
  // Cut chips sit at the vertical middle of the 55px clip track.
  final surface = trackSurface(tester);
  await tapAt(tester, Offset(surface.center.dx, surface.top + 27));
  final tiles = find.byWidgetPredicate(
    (w) => w.runtimeType.toString() == '_TransitionTile',
  );
  // First open may wait on the transition catalog.
  await pumpUntil(
    tester,
    () => tiles.evaluate().length > 1,
    reason: 'transition picker tiles',
    timeout: const Duration(seconds: 60),
  );
  // Tile 0 is "None"; tile 1 is the first real effect.
  await tester.tap(tiles.at(1));
  await settle(tester, const Duration(milliseconds: 800));
  // The picker replaces the timeline dock while open.
  await tester.tap(find.byIcon(Icons.close).last);
  await pumpUntil(
    tester,
    () => find.byType(TimelineWidget).evaluate().isNotEmpty,
    reason: 'timeline back after closing the picker',
  );
  await settle(tester, const Duration(milliseconds: 500));
  return timelineSegments(tester)[index].transition?.id ?? '';
}

/// Frames handed to the host (build/integration_response_data.json) so
/// preview vs export can be compared by eye.
final reportedFrames = <String, String>{};

void reportFrame(String name, List<int> png) {
  reportedFrames[name] = base64Encode(png);
  // Merge: takeScreenshot keeps its list in the same reportData map.
  final data = binding.reportData ?? <String, dynamic>{};
  data['frames'] = Map<String, String>.of(reportedFrames);
  binding.reportData = data;
}

/// Records a measured number in the run report (and the log) for calibration.
void reportValue(String name, num value) {
  debugPrint('report $name=$value');
  final data = binding.reportData ?? <String, dynamic>{};
  final values = Map<String, num>.of(
    (data['values'] as Map?)?.cast<String, num>() ?? const {},
  );
  values[name] = value;
  data['values'] = values;
  binding.reportData = data;
}

/// Creates a project from [paths], lets [edit] change it, and saves it.
Future<String> createProject(
  List<String> paths, {
  void Function(VideoProject project)? edit,
}) async {
  final id = await storage.createFromImports(MediaPickBatch.paths(paths));
  if (edit == null) return id;
  final project = await loadSaved(id);
  edit(project);
  await storage.save(project);
  return id;
}

/// Opens an already saved project in the editor.
Future<void> openSavedProject(
  WidgetTester tester,
  String id, {
  bool waitForPreview = true,
}) => pushEditor(tester, id, waitForPreview: waitForPreview);

/// Closes the "captions are ready, save now?" prompt without saving or playing.
Future<void> closeCaptionsSavePrompt(WidgetTester tester) async {
  final prompt = find.byKey(const Key('captions-save-prompt'));
  await pumpUntil(
    tester,
    () => prompt.evaluate().isNotEmpty,
    reason: 'save prompt after captions',
  );
  Navigator.of(tester.element(prompt)).pop();
  await settle(tester, const Duration(milliseconds: 500));
}

/// Switches the open captions sheet from scene captions to speech.
Future<void> pickSpeechCaptions(WidgetTester tester) async {
  await tester.tap(
    find.descendant(
      of: find.byKey(const Key('caption-mode')),
      matching: find.byIcon(Icons.mic_none),
    ),
  );
  await settle(tester, const Duration(milliseconds: 400));
}
