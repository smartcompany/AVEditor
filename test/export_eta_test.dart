import 'package:aveditor/utils/export_eta.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Duration s(num seconds) => Duration(milliseconds: (seconds * 1000).round());

  test('says nothing before the speed is known', () {
    final eta = ExportEta();
    expect(eta.minutesLeft(s(0)), isNull);
    eta.add(s(0), 0.05);
    eta.add(s(1), 0.06);
    expect(eta.minutesLeft(s(1)), isNull);
  });

  test('a steady 10 minute export counts down', () {
    final eta = ExportEta();
    final shown = <int>[];
    for (var t = 0; t < 600; t++) {
      eta.add(s(t), t / 600);
      final minutes = eta.minutesLeft(s(t));
      if (minutes != null && shown.lastOrNull != minutes) shown.add(minutes);
    }
    expect(shown, [10, 9, 8, 7, 6, 5, 4, 3, 2, 1]);
  });

  test('follows an export that slows down', () {
    final eta = ExportEta();
    for (var t = 0; t <= 100; t++) {
      eta.add(s(t), t / 200);
    }
    expect(eta.minutesLeft(s(100)), 2);
    // Four times slower from half way on: 400 s for the rest.
    for (var t = 1; t <= 120; t++) {
      eta.add(s(100 + t), 0.5 + t / 800);
    }
    expect(eta.minutesLeft(s(220)), 5);
  });

  test('uneven speed does not flip the number back and forth', () {
    final eta = ExportEta();
    final shown = <int>[];
    for (var t = 0; t < 480; t++) {
      eta.add(s(t), (t + (t % 7) * 0.4) / 490);
      final minutes = eta.minutesLeft(s(t));
      if (minutes != null && shown.lastOrNull != minutes) shown.add(minutes);
    }
    for (var i = 2; i < shown.length; i++) {
      expect(shown[i], lessThan(shown[i - 1]), reason: '$shown');
    }
  });
}
