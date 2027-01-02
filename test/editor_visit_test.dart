import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/utils/editor_visit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  var now = DateTime(2027);
  void pass(int seconds) => now = now.add(Duration(seconds: seconds));
  TextOverlay caption(String id, String text) => TextOverlay(
    id: id,
    text: text,
    start: Duration.zero,
    end: const Duration(seconds: 1),
  );

  test('nothing done: only time and zeros', () {
    final visit = EditorVisit(now: () => now);
    pass(9);
    expect(visit.props(const []), {
      'dur_s': 9,
      'idle_s': 9,
      'actions': 0,
      'exports': 0,
      'plays': 0,
    });
  });

  test('tools opened, left unused, and the one still open', () async {
    final visit = EditorVisit(now: () => now);
    visit
      ..showsPanel('ratio')
      ..showsPanel('text')
      ..changed()
      ..showsPanel(null)
      ..changed();
    await visit.onPage('music', () async {});
    visit.showsPanel('sticker');
    pass(4);
    final props = visit.props(const []);
    expect(props['tools'], ['ratio', 'text', 'music', 'sticker']);
    expect(props['unused_tools'], ['ratio', 'music', 'sticker']);
    expect(props['tool'], 'sticker');
    expect(props['idle_s'], 4);
  });

  test('a panel opened from a page counts as itself', () async {
    final visit = EditorVisit(now: () => now);
    await visit.onPage('captions', () async {
      expect(visit.props(const [])['tool'], 'captions');
      await visit.onPage('text_list', () async {});
      expect(visit.props(const [])['tool'], 'captions');
      visit
        ..showsPanel('text')
        ..changed()
        ..showsPanel(null);
    });
    final props = visit.props(const []);
    expect(props['unused_tools'], ['captions', 'text_list']);
    expect(props, isNot(contains('tool')));
  });

  test('what became of the AI captions, without their words', () {
    final visit = EditorVisit(now: () => now)..played();
    visit.captionsMade([
      caption('a', 'one'),
      caption('b', 'two'),
      caption('c', 'three'),
    ]);
    visit.played();
    pass(30);
    final props = visit.props([
      caption('a', 'one'),
      caption('b', 'mine'),
      caption('own', 'hello'),
    ]);
    expect(props['captions'], 3);
    expect(props['captions_left'], 2);
    expect(props['captions_edited'], 1);
    expect(props['captions_s'], 30);
    expect(props['captions_plays'], 1);
    expect('$props', isNot(contains('mine')));
  });
}
