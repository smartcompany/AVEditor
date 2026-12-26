import 'package:aveditor/widgets/selection_action_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final width in [320.0, 430.0]) {
    testWidgets('all actions fit and answer at $width px', (tester) async {
      tester.view
        ..physicalSize = Size(width, 700)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final tapped = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Align(
            alignment: Alignment.bottomCenter,
            child: SelectionActionBar(
              actions: [
                for (final label in ['Edit', 'Duplicate', 'Speed', 'Delete'])
                  SelectionAction(
                    icon: Icons.circle,
                    label: label,
                    onPressed: () => tapped.add(label),
                  ),
              ],
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      for (final label in ['Edit', 'Duplicate', 'Speed', 'Delete']) {
        final box = tester.getRect(find.text(label));
        expect(box.left, greaterThanOrEqualTo(0));
        expect(box.right, lessThanOrEqualTo(width));
        await tester.tap(find.text(label));
      }
      expect(tapped, ['Edit', 'Duplicate', 'Speed', 'Delete']);
    });
  }
}
