import 'dart:ui' as ui;

import 'package:aveditor/widgets/outlined_caret.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

const _pink = Color(0xFFE6308A);

void main() {
  testWidgets(
    'the caret is white with a black edge',
    (tester) async {
      final controller = TextEditingController(text: 'ab');
      addTearDown(controller.dispose);
      final shot = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RepaintBoundary(
              key: shot,
              child: ColoredBox(
                color: _pink,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: OutlinedCaret(
                    width: 6,
                    child: TextField(
                      controller: controller,
                      autofocus: true,
                      // As on the video: the text itself is painted elsewhere.
                      style: const TextStyle(
                        fontSize: 40,
                        color: Colors.transparent,
                      ),
                      cursorColor: OutlinedCaret.color,
                      cursorWidth: 6,
                      cursorOpacityAnimates: false,
                      decoration: null,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      /// Colours over the caret: left of it, its edge, itself, its other edge.
      Future<List<Color>> colours() async {
        final boundary =
            shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final editable = tester
            .state<EditableTextState>(find.byType(EditableText))
            .renderEditable;
        final caret = editable.getLocalRectForCaret(
          controller.selection.extent,
        );
        final at = editable.localToGlobal(caret.center, ancestor: boundary);
        final image = (await tester.runAsync(boundary.toImage))!;
        final bytes = (await tester.runAsync(
          () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
        ))!;
        return [
          for (final dx in [-8, -4, 0, 4])
            () {
              final offset =
                  ((at.dy.floor() * image.width) + (at.dx + dx).floor()) * 4;
              return Color.fromARGB(
                255,
                bytes.getUint8(offset),
                bytes.getUint8(offset + 1),
                bytes.getUint8(offset + 2),
              );
            }(),
        ];
      }

      const shown = [_pink, Colors.black, Colors.white, Colors.black];
      controller.selection = const TextSelection.collapsed(offset: 1);
      await tester.pump();
      expect(await colours(), shown);

      // Both parts blink together.
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      expect(await colours(), everyElement(_pink));

      // Dragged: shown at once in the new place.
      final field = tester
          .state<EditableTextState>(find.byType(EditableText))
          .renderEditable;
      field.selectPositionAt(
        from: field.localToGlobal(const Offset(1, 20)),
        cause: SelectionChangedCause.drag,
      );
      expect(controller.selection.extentOffset, 0);
      await tester.pump();
      expect(await colours(), shown);

      // Selected text has no caret.
      controller.selection = const TextSelection(
        baseOffset: 0,
        extentOffset: 2,
      );
      await tester.pump();
      expect(await colours(), isNot(contains(Colors.black)));
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.android,
    }),
  );
}
