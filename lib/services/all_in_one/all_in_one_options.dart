import 'package:aveditor/services/auto_cut/ai_cut_service.dart'
    show AiTextPlace;
import 'package:aveditor/services/narration_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// About how long the finished video gets.
enum AllInOneLength {
  short(30),
  minute(60),
  long(180);

  const AllInOneLength(this.seconds);

  /// The server takes these and no others.
  final int seconds;
}

/// What the user wants in the finished video.
class AllInOneOptions {
  const AllInOneOptions({
    required this.length,
    required this.titleStays,
    required this.captionsAt,
    required this.captions,
    required this.narration,
    required this.voice,
    required this.soundWords,
    required this.speech,
    required this.music,
    required this.closing,
    this.wish = '',
  });

  final AllInOneLength length;

  /// The title stays from start to end; otherwise only at the start.
  final bool titleStays;
  final AiTextPlace captionsAt;

  /// Captions the AI writes about what is seen.
  final bool captions;

  /// [captions] are read aloud where nobody speaks.
  final bool narration;
  final NarrationVoice voice;

  /// Small words for sounds and movements, beside the captions.
  final bool soundWords;

  /// Captions of what is said.
  final bool speech;
  final bool music;

  /// Closing words on a background after the last shot.
  final bool closing;

  /// What the user asks of the AI, in their own words.
  final String wish;

  bool get speaks => captions && narration;

  AllInOneOptions copyWith({
    AllInOneLength? length,
    bool? titleStays,
    AiTextPlace? captionsAt,
    bool? captions,
    bool? narration,
    NarrationVoice? voice,
    bool? soundWords,
    bool? speech,
    bool? music,
    bool? closing,
    String? wish,
  }) => AllInOneOptions(
    length: length ?? this.length,
    titleStays: titleStays ?? this.titleStays,
    captionsAt: captionsAt ?? this.captionsAt,
    captions: captions ?? this.captions,
    narration: narration ?? this.narration,
    voice: voice ?? this.voice,
    soundWords: soundWords ?? this.soundWords,
    speech: speech ?? this.speech,
    music: music ?? this.music,
    closing: closing ?? this.closing,
    wish: wish ?? this.wish,
  );

  static const _length = 'all_in_one_length';
  static const _titleStays = 'all_in_one_title_stays';
  static const _captionsAt = 'all_in_one_captions_at';
  static const _captions = 'all_in_one_captions';
  static const _narration = 'all_in_one_narration';
  static const _soundWords = 'all_in_one_sound_words';
  static const _speech = 'all_in_one_speech';
  static const _music = 'all_in_one_music';
  static const _closing = 'all_in_one_closing';

  /// As chosen the last time. [wish] always starts empty: each video wants its
  /// own.
  static Future<AllInOneOptions> load() async {
    final prefs = await SharedPreferences.getInstance();
    return AllInOneOptions(
      length:
          AllInOneLength.values.asNameMap()[prefs.getString(_length)] ??
          AllInOneLength.minute,
      titleStays: prefs.getBool(_titleStays) ?? true,
      captionsAt:
          AiTextPlace.values.asNameMap()[prefs.getString(_captionsAt)] ??
          AiTextPlace.bottom,
      captions: prefs.getBool(_captions) ?? true,
      narration: prefs.getBool(_narration) ?? true,
      voice: await NarrationVoice.load(),
      soundWords: prefs.getBool(_soundWords) ?? true,
      speech: prefs.getBool(_speech) ?? true,
      music: prefs.getBool(_music) ?? true,
      closing: prefs.getBool(_closing) ?? true,
    );
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_length, length.name);
    await prefs.setBool(_titleStays, titleStays);
    await prefs.setString(_captionsAt, captionsAt.name);
    await prefs.setBool(_captions, captions);
    await prefs.setBool(_narration, narration);
    await prefs.setBool(_soundWords, soundWords);
    await prefs.setBool(_speech, speech);
    await prefs.setBool(_music, music);
    await prefs.setBool(_closing, closing);
    await voice.save();
  }
}
