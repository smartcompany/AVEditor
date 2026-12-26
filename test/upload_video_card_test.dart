import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/widgets/upload_form_chrome.dart';
import 'package:aveditor/widgets/upload_video_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final picture = find.byKey(const Key('picture'));
  final field = find.byType(TextField);

  Future<void> show(
    WidgetTester tester,
    double aspect, {
    String duration = '0:15',
    VoidCallback? onEdit,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark(),
      locale: const Locale('ko'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            UploadSurfaceCard(
              child: UploadVideoCard(
                aspect: aspect,
                duration: duration,
                onEdit: onEdit,
                picture: const _Stripes(key: Key('picture')),
                description: const TextField(
                  decoration: InputDecoration(
                    hintText: '동영상 설명 추가',
                    border: InputBorder.none,
                    isCollapsed: true,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  setUp(() {
    final view = TestWidgetsFlutterBinding.instance.platformDispatcher.views;
    view.first.physicalSize = const Size(390, 420);
    view.first.devicePixelRatio = 1;
  });

  for (final (name, aspect) in [
    ('upright', 9 / 16),
    ('fourfive', 4 / 5),
    ('square', 1.0),
    ('wide', 16 / 9),
  ]) {
    testWidgets('$name thumbnail has the shape of the video', (tester) async {
      var edits = 0;
      await show(tester, aspect, onEdit: () => edits++);
      expect(tester.takeException(), isNull);
      final box = tester.getRect(picture);
      expect(box.width / box.height, closeTo(aspect, 0.01));
      if (aspect > 1.05) {
        expect(tester.getRect(field).top, greaterThan(box.bottom));
        expect(box.width, closeTo(390 - 2 * box.left, 0.5), reason: 'no gap');
        expect(find.text('썸네일 편집'), findsOneWidget);
      } else {
        expect(tester.getRect(field).left, greaterThan(box.right));
        expect(find.text('썸네일 편집'), findsNothing);
      }
      final edit = tester.getRect(find.byIcon(Icons.edit));
      expect(edit.top, greaterThan(box.center.dy), reason: 'clear of titles');
      await tester.tap(find.byIcon(Icons.edit));
      expect(edits, 1);
      await tester.tapAt(box.topLeft + const Offset(20, 20));
      expect(edits, 2, reason: 'the picture itself opens it too');
    });
  }

  testWidgets('a long duration fits an upright thumbnail', (tester) async {
    await show(tester, 9 / 16, duration: '1:02:45');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a wide thumbnail stays small in a large window', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    await show(tester, 16 / 9);
    final box = tester.getSize(picture);
    expect(box.height, lessThanOrEqualTo(280));
    expect(box.width / box.height, closeTo(16 / 9, 0.01));
  });

  testWidgets('typed text and focus survive the video becoming known', (
    tester,
  ) async {
    await show(tester, 9 / 16);
    await tester.enterText(field, 'hello');
    await show(tester, 16 / 9);
    expect(find.text('hello'), findsOneWidget);
    expect(tester.testTextInput.hasAnyClients, isTrue);
  });
}

/// Something in every corner, so a cut-off side would show.
class _Stripes extends StatelessWidget {
  const _Stripes({super.key});

  @override
  Widget build(BuildContext context) => const DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(colors: [Colors.yellow, Colors.blue]),
      border: Border.fromBorderSide(BorderSide(color: Colors.red, width: 4)),
    ),
  );
}
