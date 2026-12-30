import 'dart:convert';
import 'dart:typed_data';

import 'package:aveditor/services/auto_caption_service.dart';
import 'package:aveditor/services/credit_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Stands in for the server's AI (`/api/captions/…`) in every integration
/// test, so no run costs money. [initBinding] installs it.
///
/// Answers have the server's shape; what the AI "heard" or "saw" is [cues].
class FakeAi {
  FakeAi._();

  static final FakeAi shared = FakeAi._();

  /// A 14 s Korean trip story.
  static const speechKo = [
    (start: 0.5, end: 3.0, text: '오늘은 제주 바다에 왔어요'),
    (start: 3.5, end: 6.5, text: '파도 소리가 정말 좋아요'),
    (start: 8.5, end: 11.0, text: '이제 시장으로 가 볼게요'),
    (start: 11.5, end: 13.5, text: '맛있는 것도 먹을 거예요'),
  ];

  List<({double start, double end, String text})> cues = speechKo;

  /// The dashboard's "send the sound" switch for scene captions.
  bool sceneSound = false;

  /// The server cannot make out the sound.
  bool speechFails = false;

  /// Every request the app made to the AI, oldest first.
  final List<http.Request> requests = [];

  void install() {
    cues = speechKo;
    sceneSound = false;
    speechFails = false;
    requests.clear();
    AutoCaptionService.debugClient = () => MockClient(_answer);
  }

  Future<http.Response> _answer(http.Request request) async {
    // Only asks for a setting; no AI in it.
    if (request.method == 'GET') {
      return http.Response(jsonEncode({'sound': sceneSound}), 200);
    }
    requests.add(request);
    // Long enough for the progress dialog to be seen.
    await Future<void>.delayed(const Duration(seconds: 1));
    final action = request.url.pathSegments.last;
    if (action == 'auto-cut') return _autoCut(request);
    if (action == 'transcribe' && speechFails) {
      return http.Response('{"error":"upstream_timeout"}', 504);
    }
    if (action == 'all-in-one-overview') return _overview(request);
    if (action == 'all-in-one') return _allInOne(request);
    if (action == 'narration') return _narration(request);
    if (action != 'transcribe' && action != 'scene') {
      return http.Response('{"error":"no fake for $action"}', 500);
    }
    final credits = CreditService.instance;
    final cost = credits.featureCost('auto_captions');
    return http.Response.bytes(
      utf8.encode(
        jsonEncode({
          'cues': [
            for (final c in cues)
              {'start': c.start, 'end': c.end, 'text': c.text},
          ],
          if (request.headers['x-pay'] == 'credits') ...{
            'balance': credits.balance - cost,
            'charged': cost,
          },
        }),
      ),
      200,
    );
  }

  /// Three moments of the sent clips, the last first, in the last theme.
  http.Response _autoCut(http.Request request) {
    final query = request.url.queryParameters;
    final lengths = [
      for (final clip in query['clips']!.split(','))
        double.parse(clip.substring(1)),
    ];
    final starts = <double>[];
    var at = 0.0;
    for (final length in lengths) {
      starts.add(at);
      at += length;
    }
    final last = lengths.length - 1;
    Map<String, Object> shot(int clip, double from, String t) => {
      'clip': clip,
      'start': starts[clip] + from,
      'end': starts[clip] + from + 3,
      'text': t,
      'textAt': 'top',
    };
    return http.Response.bytes(
      utf8.encode(
        jsonEncode({
          'theme': query['themes']!.split(',').last,
          'title': '비 오는 날엔 역시 라면',
          'titleAt': 'center',
          'titlePack': 'effect_soft_shadow',
          'font': 'jua',
          'shots': [
            shot(last, 1, ''),
            shot(0, 1, '국물이 끝내줘요'),
            shot(0, 6, '또 올게요'),
          ],
        }),
      ),
      200,
    );
  }

  static http.Response _json(Map<String, Object?> body) =>
      http.Response.bytes(utf8.encode(jsonEncode(body)), 200);

  static Map<String, dynamic> _bodyOf(http.Request request) =>
      jsonDecode(request.body) as Map<String, dynamic>;

  /// Moments from all over the footage.
  http.Response _overview(http.Request request) {
    final body = _bodyOf(request);
    final pictures = body['pictures'] as int;
    final wanted = body['wanted'] as int;
    return _json({
      'moments': [for (var i = 0; i < wanted; i++) i * pictures ~/ wanted],
    });
  }

  /// The first half of each of the first three clips, a caption on each but
  /// the first, and one sound word.
  http.Response _allInOne(http.Request request) {
    final body = _bodyOf(request);
    final lengths = [
      for (final clip in (body['clips'] as String).split(','))
        double.parse(clip.substring(1)),
    ];
    final shots = <Map<String, Object>>[];
    var at = 0.0;
    for (final (i, length) in lengths.take(3).indexed) {
      shots.add({
        'clip': i,
        'start': at,
        'end': at + length / 2,
        'newScene': i > 0,
      });
      at += length;
    }
    return _json({
      'theme': (body['themes'] as List).first,
      'title': '제주에서 보낸 하루',
      'titlePack': null,
      'soundPack': null,
      'font': 'jua',
      'shots': shots,
      'captions': [
        if (body['captions'] == true)
          for (final (i, shot) in shots.skip(1).indexed)
            {
              'start': (shot['start']! as double) + 0.2,
              'end': (shot['start']! as double) + 1.4,
              'text': i == 0 ? '바람이 시원하게 불어요' : '오늘도 잘 놀았어요',
            },
      ],
      'soundWords': [
        if (body['soundWords'] == true)
          {'at': 0.5, 'text': '철썩', 'side': 'left'},
      ],
      'effects': [
        {'effect': 'gold_glitter', 'start': 1.0, 'end': 4.0},
        {'effect': 'no_such_effect', 'start': 4.0, 'end': 5.0},
      ],
      'hits': [
        {'kind': 'zoom', 'at': 2.0, 'strength': 0.6},
      ],
      if (body['closing'] == true)
        'closing': {
          'text': '바람도 좋았던 제주의 하루',
          'background': 'bg_motion_gradient',
          'transition': 'dissolve',
        },
      'narrationToken': 'fake-token',
    });
  }

  /// A second of a tone for each line.
  http.Response _narration(http.Request request) {
    final body = _bodyOf(request);
    final clip = base64Encode(_tone());
    return _json({
      'clips': [
        for (var i = body['from'] as int; i < (body['to'] as int); i++) clip,
      ],
      'token': 'fake-token',
    });
  }

  static Uint8List _tone() {
    const rate = 24000;
    const bytes = rate * 2;
    final data = ByteData(44 + bytes);
    void tag(int at, String text) {
      for (final (i, c) in ascii.encode(text).indexed) {
        data.setUint8(at + i, c);
      }
    }

    tag(0, 'RIFF');
    data.setUint32(4, 36 + bytes, Endian.little);
    tag(8, 'WAVEfmt ');
    data.setUint32(16, 16, Endian.little);
    data.setUint16(20, 1, Endian.little);
    data.setUint16(22, 1, Endian.little);
    data.setUint32(24, rate, Endian.little);
    data.setUint32(28, rate * 2, Endian.little);
    data.setUint16(32, 2, Endian.little);
    data.setUint16(34, 16, Endian.little);
    tag(36, 'data');
    data.setUint32(40, bytes, Endian.little);
    for (var i = 0; i < rate; i++) {
      final high = (i * 440 ~/ rate).isEven;
      data.setInt16(44 + i * 2, high ? 6000 : -6000, Endian.little);
    }
    return data.buffer.asUint8List();
  }
}
