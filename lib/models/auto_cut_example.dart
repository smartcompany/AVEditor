/// A finished auto cut from the server, shown while the user has added no
/// video: [video] without a look or effect, and moments of it for the tiles.
class AutoCutExample {
  const AutoCutExample({required this.video, required this.pictures});

  final Uri video;
  final List<Uri> pictures;

  /// Paths in [json] are on [server]. Null when there is no video.
  static AutoCutExample? tryParse(Object? json, {required Uri server}) {
    if (json is! Map) return null;
    final video = json['video'];
    final pictures = json['pictures'];
    if (video is! String) return null;
    return AutoCutExample(
      video: server.resolve(video),
      pictures: [
        if (pictures is List)
          for (final picture in pictures.whereType<String>())
            server.resolve(picture),
      ],
    );
  }
}
