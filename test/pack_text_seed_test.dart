import 'package:aveditor/models/text_composition.dart';
import 'package:aveditor/models/text_style_template.dart';
import 'package:aveditor/models/text_template_pack.dart';
import 'package:aveditor/utils/pack_text_seed.dart';
import 'package:flutter_test/flutter_test.dart';

const _style = TextStyleTemplate(id: 's', label: 's');

TextTemplatePackItem _tpl(
  String id, {
  String? sample,
  List<String>? slots,
  bool repeat = false,
  String kind = 'template',
}) => TextTemplatePackItem(
  id: id,
  title: id,
  style: _style,
  kind: kind,
  sampleText: sample,
  composition: slots == null
      ? null
      : TextComposition(
          repeatSlots: repeat,
          slots: [
            for (var i = 0; i < slots.length; i++)
              TextCompSlot(id: 'slot$i', defaultText: slots[i]),
          ],
        ),
);

String? _seed(
  TextTemplatePackItem item,
  String current, {
  TextTemplatePackItem? previous,
}) => seededPackText(
  item: item,
  current: current,
  previous: previous,
  placeholders: const ['탭 해서 텍스트 입력'],
);

void main() {
  final single = _tpl('single', sample: '오늘의 코디');
  final single2 = _tpl('single2', sample: '봄날');
  final twoLine = _tpl('two', slots: ['제목', '부제']);
  final chat = _tpl('chat', slots: ['A', 'B'], repeat: true);
  final effect = _tpl('fx', kind: 'effect');

  test('nothing written: the sample', () {
    expect(_seed(single, ''), '오늘의 코디');
    expect(_seed(twoLine, '탭 해서 텍스트 입력'), '제목\n부제');
  });

  test('untouched sample of the previous template: the new sample', () {
    expect(_seed(single2, '오늘의 코디', previous: single), '봄날');
    expect(_seed(single, '제목\n부제', previous: twoLine), '오늘의 코디');
  });

  test('user text is kept on a one-field template', () {
    expect(_seed(single2, '내 글자', previous: single), isNull);
  });

  test('user line into a template with several fields: line kept first', () {
    expect(_seed(twoLine, '내 글자', previous: single), '내 글자\n부제');
  });

  test('user lines on a several-field template are kept', () {
    expect(_seed(twoLine, '내 제목\n내 부제', previous: single), isNull);
  });

  test('chat bubbles keep the one line', () {
    expect(_seed(chat, '내 글자', previous: single), isNull);
  });

  test('effects never seed words', () {
    expect(_seed(effect, ''), isNull);
    expect(_seed(effect, '내 글자', previous: twoLine), isNull);
  });

  test('sample fields left alone do not follow into a one-field look', () {
    expect(_seed(single, '내 글자\n부제', previous: twoLine), '내 글자');
  });

  test('sample fields refill on another several-field template', () {
    final other = _tpl('other', slots: ['큰 제목', '작은 글', '날짜']);
    expect(_seed(other, '내 글자\n부제', previous: twoLine), '내 글자\n작은 글\n날짜');
  });

  test('a field the user edited stays', () {
    expect(_seed(single, '내 글자\n내 부제', previous: twoLine), isNull);
  });
}
