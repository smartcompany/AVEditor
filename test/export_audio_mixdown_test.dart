import 'package:aveditor/models/audio_envelope.dart';
import 'package:aveditor/services/export_audio_mixdown.dart';
import 'package:flutter_test/flutter_test.dart';

/// Evaluates [ExportAudioMixdown.gainExpression] the way ffmpeg would, for
/// the small subset it emits (if / lt / gt / min / max / pow).
double _eval(AudioMixInput input, double t) {
  final level = input.volume.clamp(0.0, 1.0);
  final d = input.durationMs / 1000;
  var gain = 1.0;
  if (input.fadeInMs > 0) {
    final fi = input.fadeInMs / 1000;
    if (t < fi) gain = 1 - (1 - t / fi) * (1 - t / fi) * (1 - t / fi);
  }
  if (input.fadeOutMs > 0) {
    final fo = input.fadeOutMs / 1000;
    if (t > d - fo) {
      final x = (d - t).clamp(0, double.infinity) / fo;
      final out = 1 - (1 - x) * (1 - x) * (1 - x);
      if (out < gain) gain = out;
    }
  }
  return level * gain;
}

void main() {
  const input = AudioMixInput(
    path: '/m.m4a',
    sourceStartMs: 1500,
    durationMs: 8000,
    timelineStartMs: 2000,
    volume: 0.5,
    fadeInMs: 2000,
    fadeOutMs: 2000,
  );

  test('gain expression matches the preview envelope', () {
    const envelope = AudioEnvelope(
      volume: 0.5,
      fadeIn: Duration(seconds: 2),
      fadeOut: Duration(seconds: 2),
    );
    expect(
      ExportAudioMixdown.gainExpression(input),
      '0.5000*min(if(lt(t,2.000),1-pow(1-t/2.000,3),1),'
      'if(gt(t,8.000-2.000),1-pow(1-max(0,8.000-t)/2.000,3),1))',
    );
    for (final ms in [0, 500, 1000, 2000, 4000, 6500, 7900]) {
      expect(
        _eval(input, ms / 1000),
        closeTo(
          envelope.volumeAt(
            Duration(milliseconds: ms),
            const Duration(seconds: 8),
          ),
          1e-9,
        ),
        reason: 'at ${ms}ms',
      );
    }
  });

  test('no fades leaves a constant level', () {
    const flat = AudioMixInput(
      path: '/a.mp4',
      sourceStartMs: 0,
      durationMs: 3000,
      timelineStartMs: 0,
      volume: 1,
      fadeInMs: 0,
      fadeOutMs: 0,
    );
    expect(ExportAudioMixdown.gainExpression(flat), '1.0000');
  });

  test('arguments trim, place, mix and pad to the export length', () {
    final args = ExportAudioMixdown.buildArguments(
      videoPath: '/v.mp4',
      outputPath: '/o.mp4',
      inputs: const [
        AudioMixInput(
          path: '/clip.mp4',
          sourceStartMs: 0,
          durationMs: 3000,
          timelineStartMs: 0,
          volume: 1,
          fadeInMs: 0,
          fadeOutMs: 0,
        ),
        input,
      ],
      totalMs: 10000,
    );
    expect(args.sublist(0, 7), [
      '-y',
      '-i',
      '/v.mp4',
      '-i',
      '/clip.mp4',
      '-i',
      '/m.m4a',
    ]);
    final graph = args[args.indexOf('-filter_complex') + 1];
    expect(graph, contains('[2:a]atrim=start=1.500:duration=8.000'));
    expect(graph, contains('adelay=delays=2000:all=1[a1]'));
    expect(
      graph,
      contains('[a0][a1]amix=inputs=2:normalize=0:duration=longest,'),
    );
    expect(graph, endsWith('apad,atrim=end=10.000[aout]'));
    expect(
      args,
      containsAllInOrder(['-c:v', 'copy', '-t', '10.000', '/o.mp4']),
    );
  });

  test('one input skips amix', () {
    final args = ExportAudioMixdown.buildArguments(
      videoPath: '/v.mp4',
      outputPath: '/o.mp4',
      inputs: const [input],
      totalMs: 10000,
    );
    final graph = args[args.indexOf('-filter_complex') + 1];
    expect(graph, isNot(contains('amix')));
    expect(graph, endsWith('[a0]apad,atrim=end=10.000[aout]'));
  });
}
