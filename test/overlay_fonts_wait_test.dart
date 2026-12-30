import 'dart:async';

import 'package:aveditor/widgets/overlay_fonts.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('waiting for faces ends, also when they never come', (
    tester,
  ) async {
    // Several at once, as an export waits for them.
    await OverlayFonts.waitFor(Future.wait([Future<void>.value()]));

    var done = false;
    final stalled = Completer<void>().future;
    unawaited(
      OverlayFonts.waitFor(Future.wait([stalled])).then((_) => done = true),
    );
    await tester.pump(const Duration(seconds: 14));
    expect(done, isFalse);
    await tester.pump(const Duration(seconds: 2));
    expect(done, isTrue);
  });
}
