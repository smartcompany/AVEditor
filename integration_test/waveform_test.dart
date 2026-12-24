import 'package:aveditor/services/audio_waveform_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fixtures.dart';
import 'support/harness.dart';

/// TEST_CASES.md — W1: the sound wave covers the whole file. Android used to
/// read only the first seconds and stretch them over all of it.
void main() {
  initBinding();

  testWidgets('W1 peaks sit where the sound is', (tester) async {
    final fixtures = await Fixtures.create();
    final path = await fixtures.lateTone(silentSeconds: 60, seconds: 90);
    final wave = await AudioWaveformService.instance.waveformForFile(
      path,
      peakCount: 90,
    );
    expect(wave, isNotNull);
    expect(wave!.duration.inMilliseconds, closeTo(90000, 200));
    debugPrint('[it] peaks ${wave.peaks.map((p) => p.toStringAsFixed(2))}');
    expect(wave.peaks, hasLength(90));
    // One second either side of the change is left out.
    expect(wave.peaks.take(59), everyElement(lessThan(0.05)));
    expect(wave.peaks.sublist(61, 89), everyElement(greaterThan(0.8)));
  });
}
