import 'dart:convert';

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

  /// Every request the app made to the AI, oldest first.
  final List<http.Request> requests = [];

  void install() {
    cues = speechKo;
    sceneSound = false;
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
    if (action != 'transcribe' && action != 'scene') {
      // No test uses AI narration; one that does adds its answer here.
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
}
