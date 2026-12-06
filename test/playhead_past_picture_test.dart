import 'package:aveditor/screens/editor_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const end = Duration(milliseconds: 29207);

  test('last frame stays visible when playback stops on the video end', () {
    expect(playheadPastPicture(end, end), isFalse);
    expect(
      playheadPastPicture(end + const Duration(milliseconds: 1), end),
      isFalse,
    );
  });

  test('time well past the picture (music/text tail) is black', () {
    expect(
      playheadPastPicture(end + const Duration(milliseconds: 500), end),
      isTrue,
    );
  });
}
