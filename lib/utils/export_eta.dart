import 'package:aveditor/l10n/app_localizations.dart';

/// "About 4 min left" for [ExportEta.minutesLeft].
String exportTimeLeft(AppLocalizations l10n, int minutes) => minutes <= 1
    ? l10n.exportUnderMinuteLeft
    : l10n.exportMinutesLeft(minutes);

/// Works out how long an export still takes from how fast it has moved lately.
class ExportEta {
  /// Speed is measured over this much of the recent past: long enough to be
  /// steady, short enough to follow a phone that slows down.
  static const _window = Duration(seconds: 60);

  /// Less than this says too little about the speed.
  static const _minSpan = Duration(seconds: 8);

  final _samples = <({Duration at, double progress})>[];

  /// Minutes shown last. It only goes up when it was clearly too low, so the
  /// text does not flip between two numbers.
  int? _shownMinutes;

  /// Progress the encoding starts from.
  double? _start;

  /// Adds that [progress] (0–1) was reached [at] after the start. Only feed it
  /// the encoding itself: the preparation runs at another speed. Back at the
  /// first progress, the encoding has started over and so does the estimate.
  void add(Duration at, double progress) {
    if (progress <= (_start ??= progress)) {
      _samples.clear();
      _shownMinutes = null;
    }
    final last = _samples.lastOrNull;
    if (last != null && progress <= last.progress) return;
    _samples.add((at: at, progress: progress));
    while (_samples.length > 2 && at - _samples[1].at >= _window) {
      _samples.removeAt(0);
    }
  }

  /// Whole minutes left at [now], rounded up (1 = a minute or less). Null
  /// while it can't be told yet.
  int? minutesLeft(Duration now) {
    if (_samples.length < 2) return null;
    final first = _samples.first;
    final last = _samples.last;
    final span = last.at - first.at;
    if (span < _minSpan) return null;
    final perSecond =
        (last.progress - first.progress) / (span.inMilliseconds / 1000);
    final secondsLeft =
        (1 - last.progress) / perSecond - (now - last.at).inMilliseconds / 1000;
    final minutes = secondsLeft <= 60 ? 1 : (secondsLeft / 60).ceil();
    final shown = _shownMinutes;
    if (shown != null &&
        minutes > shown &&
        secondsLeft < shown * 60 * 1.25 + 30) {
      return shown;
    }
    return _shownMinutes = minutes;
  }
}
