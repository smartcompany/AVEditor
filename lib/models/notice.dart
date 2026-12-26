/// A message from the team, written on the dashboard: improvements, problems
/// that were fixed or are about to be.
class Notice {
  const Notice({
    required this.id,
    required this.publishedAt,
    required this.titles,
    required this.bodies,
  });

  final String id;
  final DateTime publishedAt;

  /// By language code.
  final Map<String, String> titles;
  final Map<String, String> bodies;

  String title(String language) => _in(language, titles);
  String body(String language) => _in(language, bodies);

  static String _in(String language, Map<String, String> texts) =>
      texts[language] ?? texts['en'] ?? '';

  /// Null when it is not a notice this version understands.
  static Notice? tryParse(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final publishedAt = DateTime.tryParse('${json['publishedAt']}');
    final titles = _texts(json['titles']);
    if (id is! String || publishedAt == null || titles.isEmpty) return null;
    return Notice(
      id: id,
      publishedAt: publishedAt.toLocal(),
      titles: titles,
      bodies: _texts(json['bodies']),
    );
  }

  static Map<String, String> _texts(Object? json) => {
    if (json is Map)
      for (final MapEntry(:key, :value) in json.entries)
        if (key is String && value is String && value.trim().isNotEmpty)
          key: value,
  };
}
