import 'package:aveditor/models/text_overlay.dart';

/// What was done during one visit of the editor, logged whenever the user goes
/// away from it (`editor_left`: the app was left, `editor_exit`: the editor
/// closed). Shows what people who never export were doing last. Holds names of
/// tools and counts only, never what the user wrote.
class EditorVisit {
  EditorVisit({DateTime Function() now = DateTime.now})
    : _now = now,
      _startedAt = now(),
      _activeAt = now();

  final DateTime Function() _now;
  final DateTime _startedAt;

  /// When the user last did something.
  DateTime _activeAt;

  int _actions = 0;
  String? _lastAction;
  int _plays = 0;
  int exports = 0;

  final _tools = <String>{};
  final _usedTools = <String>{};
  String? _panel;
  String? _page;

  /// The panel that was open under [_page].
  String? _panelUnderPage;

  /// What the user is in now: a panel opened from a page is over that page.
  String? get _tool =>
      _page == null || (_panel != null && _panel != _panelUnderPage)
      ? _panel
      : _page;

  /// AI captions made in this visit: id and the words the AI wrote.
  final _captions = <String, String>{};
  DateTime? _captionsAt;
  int _playsBeforeCaptions = 0;

  void action(String event) {
    _actions++;
    _lastAction = event;
    _activeAt = _now();
  }

  void played() {
    _plays++;
    _activeAt = _now();
  }

  /// The tool panel on screen; null when none is.
  void showsPanel(String? tool) {
    if (tool == _panel) return;
    _panel = tool;
    _activeAt = _now();
    if (tool != null) _tools.add(tool);
  }

  /// A tool with a page of its own, until [use] is through.
  Future<void> onPage(String tool, Future<void> Function() use) async {
    final (page, panel) = (_page, _panelUnderPage);
    _page = tool;
    _panelUnderPage = _panel;
    _tools.add(tool);
    _activeAt = _now();
    try {
      await use();
    } finally {
      _page = page;
      _panelUnderPage = panel;
      _activeAt = _now();
    }
  }

  /// The project changed: the tool that is open was of use.
  void changed() {
    _activeAt = _now();
    if (_tool case final tool?) _usedTools.add(tool);
  }

  void captionsMade(Iterable<TextOverlay> captions) {
    if (captions.isEmpty) return;
    for (final caption in captions) {
      _captions[caption.id] = caption.text;
    }
    _captionsAt = _now();
    _playsBeforeCaptions = _plays;
  }

  /// [overlays]: what the project holds now.
  Map<String, Object?> props(Iterable<TextOverlay> overlays) {
    final now = _now();
    final kept = overlays.where((o) => _captions.containsKey(o.id));
    return {
      'dur_s': now.difference(_startedAt).inSeconds,
      'idle_s': now.difference(_activeAt).inSeconds,
      'actions': _actions,
      'last': ?_lastAction,
      'exports': exports,
      'plays': _plays,
      'tool': ?_tool,
      if (_tools.isNotEmpty) 'tools': [..._tools],
      if (_tools.length > _usedTools.length)
        'unused_tools': [..._tools.difference(_usedTools)],
      if (_captionsAt case final at?) ...{
        'captions': _captions.length,
        'captions_left': kept.length,
        'captions_edited': kept.where((o) => o.text != _captions[o.id]).length,
        'captions_s': now.difference(at).inSeconds,
        'captions_plays': _plays - _playsBeforeCaptions,
      },
    };
  }
}
