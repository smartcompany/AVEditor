import 'package:flutter/services.dart';

/// Analytics fields for a failure: the error kind, and the platform code plus
/// a short message so field failures can be told apart on the dashboard.
/// File paths are cut out of the message (they can carry user or file names).
Map<String, Object> errorProps(Object error) {
  final props = <String, Object>{'error': error.runtimeType.toString()};
  if (error is PlatformException) {
    props['code'] = error.code;
    final message = error.message;
    if (message != null && message.isNotEmpty) {
      props['msg'] = shortErrorText(message);
    }
    return props;
  }
  props['msg'] = shortErrorText(error.toString());
  return props;
}

const _maxErrorText = 160;
final _pathPattern = RegExp(r'(file://)?/[^\s,;:)"\]]+');

/// [text] without file paths, at most [_maxErrorText] characters.
String shortErrorText(String text) {
  final noPaths = text.replaceAll(_pathPattern, '<path>');
  if (noPaths.length <= _maxErrorText) return noPaths;
  return noPaths.substring(0, _maxErrorText);
}
