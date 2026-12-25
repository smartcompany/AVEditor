import 'dart:io';
import 'dart:typed_data';

import 'package:aveditor/services/native_video_engine.dart';
import 'package:aveditor/services/video_probe_service.dart';
import 'package:ffmpeg_kit_flutter_new_min_gpl/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_min_gpl/ffprobe_kit.dart';
import 'package:ffmpeg_kit_flutter_new_min_gpl/return_code.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Test media generated on the device with ffmpeg_kit, so no binary fixtures
/// live in the repo or the app bundle. Files are cached per test run.
class Fixtures {
  Fixtures._(this._dir);

  final Directory _dir;

  static Future<Fixtures> create() async {
    final tmp = await getTemporaryDirectory();
    final dir = Directory(p.join(tmp.path, 'it_fixtures'));
    await dir.create(recursive: true);
    return Fixtures._(dir);
  }

  /// Landscape 4:3 photo.
  Future<String> landscapePhoto() =>
      _image('landscape_photo.jpg', width: 1200, height: 900, color: 'teal');

  /// Portrait 3:4 photo.
  Future<String> portraitPhoto() =>
      _image('portrait_photo.jpg', width: 900, height: 1200, color: 'purple');

  /// Landscape 16:9 video.
  Future<String> landscapeVideo() =>
      _video('landscape.mp4', width: 1280, height: 720);

  /// Portrait 9:16 Shorts-style video.
  Future<String> shortsVideo() =>
      _video('shorts.mp4', width: 720, height: 1280);

  /// Solid-colour video, so a frame shows which clip it came from.
  Future<String> solidVideo(
    String name, {
    required String color,
    required int width,
    required int height,
    int seconds = 3,
  }) async {
    final out = p.join(_dir.path, name);
    if (File(out).existsSync()) return out;
    await _run([
      '-y',
      '-f',
      'lavfi',
      '-i',
      'color=c=$color:s=${width}x$height:r=30:d=$seconds',
      '-f',
      'lavfi',
      '-i',
      'sine=f=440:d=$seconds',
      '-c:v',
      'libx264',
      '-pix_fmt',
      'yuv420p',
      '-c:a',
      'aac',
      '-shortest',
      out,
    ]);
    return out;
  }

  /// 4 s video: [first] colour for 2 s, then [second] for 2 s. A frame's
  /// colour then tells which half of which clip it came from.
  Future<String> twoToneVideo(
    String name, {
    required String first,
    required String second,
    required int width,
    required int height,
  }) async {
    final out = p.join(_dir.path, name);
    if (File(out).existsSync()) return out;
    await _run([
      '-y',
      '-f',
      'lavfi',
      '-i',
      'color=c=$first:s=${width}x$height:r=30:d=2',
      '-f',
      'lavfi',
      '-i',
      'color=c=$second:s=${width}x$height:r=30:d=2',
      '-f',
      'lavfi',
      '-i',
      'sine=f=440:d=4',
      '-filter_complex',
      '[0:v][1:v]concat=n=2:v=1:a=0[v]',
      '-map',
      '[v]',
      '-map',
      '2:a',
      '-c:v',
      'libx264',
      '-pix_fmt',
      'yuv420p',
      '-c:a',
      'aac',
      '-shortest',
      out,
    ]);
    return out;
  }

  /// 3 s video, top half red and bottom half blue: shows a flipped picture.
  Future<String> topRedBottomBlueVideo(
    String name, {
    required int width,
    required int height,
  }) async {
    final out = p.join(_dir.path, name);
    if (File(out).existsSync()) return out;
    final half = height ~/ 2;
    await _run([
      '-y',
      '-f',
      'lavfi',
      '-i',
      'color=c=red:s=${width}x$half:r=30:d=3',
      '-f',
      'lavfi',
      '-i',
      'color=c=blue:s=${width}x$half:r=30:d=3',
      '-f',
      'lavfi',
      '-i',
      'sine=f=440:d=3',
      '-filter_complex',
      '[0:v][1:v]vstack=inputs=2[v]',
      '-map',
      '[v]',
      '-map',
      '2:a',
      '-c:v',
      'libx264',
      '-pix_fmt',
      'yuv420p',
      '-c:a',
      'aac',
      '-shortest',
      out,
    ]);
    return out;
  }

  /// Solid-colour photo (no grid), for frame colour checks.
  Future<String> solidPhoto(
    String name, {
    required String color,
    required int width,
    required int height,
  }) async {
    final out = p.join(_dir.path, name);
    if (File(out).existsSync()) return out;
    await _run([
      '-y',
      '-f',
      'lavfi',
      '-i',
      'color=c=$color:s=${width}x$height',
      '-frames:v',
      '1',
      out,
    ]);
    return out;
  }

  /// Mean luma difference (0–255) between two pictures after scaling both
  /// to a small grid: near 0 for the same picture, large for another frame,
  /// a flipped or rotated one, or a colour cast.
  static double pictureDiff(img.Image a, img.Image b) {
    const w = 36;
    const h = 64;
    final x = img.copyResize(a, width: w, height: h);
    final y = img.copyResize(b, width: w, height: h);
    var sum = 0.0;
    for (var j = 0; j < h; j++) {
      for (var i = 0; i < w; i++) {
        final p = x.getPixel(i, j);
        final q = y.getPixel(i, j);
        double luma(img.Pixel v) =>
            (0.299 * v.r + 0.587 * v.g + 0.114 * v.b) / v.maxChannelValue * 255;
        sum += (luma(p) - luma(q)).abs();
      }
    }
    return sum / (w * h);
  }

  /// Region of [png] given in fractions of its size.
  static img.Image crop(Uint8List png, double l, double t, double w, double h) {
    final image = img.decodePng(png)!;
    return img.copyCrop(
      image,
      x: (image.width * l).round(),
      y: (image.height * t).round(),
      width: (image.width * w).round(),
      height: (image.height * h).round(),
    );
  }

  /// Pixel size of [png] as `WxH`.
  static String sizeOf(Uint8List png) {
    final image = img.decodePng(png)!;
    return '${image.width}x${image.height}';
  }

  /// RGB of [png] at fractional position ([fx], [fy]) from the top left.
  static (int, int, int) colorAt(Uint8List png, double fx, double fy) {
    final image = img.decodePng(png)!;
    final x = (image.width * fx).clamp(0, image.width - 1).toInt();
    final y = (image.height * fy).clamp(0, image.height - 1).toInt();
    final px = image.getPixel(x, y);
    // iOS screenshots are 16-bit PNGs: scale every channel to 0–255.
    int c(num v) => (v / px.maxChannelValue * 255).round();
    return (c(px.r), c(px.g), c(px.b));
  }

  /// Square 1:1 video.
  Future<String> squareVideo() => _video('square.mp4', width: 960, height: 960);

  /// Stored landscape 1280x720 with a 90° display rotation, like an iPhone
  /// portrait recording: it must show as 720x1280.
  Future<String> rotatedPortraitVideo() async {
    final out = p.join(_dir.path, 'rotated_portrait.mp4');
    if (File(out).existsSync()) return out;
    final bytes = await File(await landscapeVideo()).readAsBytes();
    _setVideoTrackRotation90(bytes);
    await File(out).writeAsBytes(bytes);
    final info = await NativeVideoEngine.instance.probe(out);
    if (info.height <= info.width) {
      await File(out).delete();
      throw StateError(
        'rotated fixture is not portrait: ${info.width}x${info.height}',
      );
    }
    return out;
  }

  /// Writes the iPhone portrait matrix into the video track's `tkhd` box.
  /// The bundled ffmpeg_kit drops rotation tags, so patch the MP4 directly.
  static void _setVideoTrackRotation90(Uint8List bytes) {
    final data = ByteData.sublistView(bytes);
    const tag = [0x74, 0x6b, 0x68, 0x64]; // 'tkhd'
    for (var i = 4; i + 4 < bytes.length; i++) {
      if (bytes[i] != tag[0] ||
          bytes[i + 1] != tag[1] ||
          bytes[i + 2] != tag[2] ||
          bytes[i + 3] != tag[3]) {
        continue;
      }
      final body = i + 4;
      final version = bytes[body];
      // version/flags, times, track id, reserved, duration, reserved(8),
      // layer, alt group, volume, reserved — then the 3x3 matrix.
      final matrix = body + (version == 1 ? 52 : 40);
      final width = data.getUint32(matrix + 36) >> 16;
      final height = data.getUint32(matrix + 40) >> 16;
      if (width == 0 || height == 0) continue; // audio track
      const one = 0x00010000;
      final values = [0, one, 0, -one, 0, 0, height << 16, 0, 0x40000000];
      for (var k = 0; k < values.length; k++) {
        data.setInt32(matrix + k * 4, values[k]);
      }
      return;
    }
    throw StateError('no video tkhd box in fixture');
  }

  /// Long video that gets steadily brighter, so a frame's brightness tells
  /// its time.
  Future<String> brighteningVideo(String name, {required int seconds}) async {
    final out = p.join(_dir.path, name);
    if (File(out).existsSync()) return out;
    await _run([
      '-y',
      '-f',
      'lavfi',
      '-i',
      'color=c=gray:s=720x1280:r=30:d=$seconds',
      '-vf',
      "eq=brightness='t/$seconds*0.8-0.4':eval=frame",
      '-c:v',
      'libx264',
      '-preset',
      'veryfast',
      '-pix_fmt',
      'yuv420p',
      '-an',
      out,
    ]);
    return out;
  }

  /// 1080p video full of moving grain, hard to compress, at about 6 Mbit/s.
  Future<String> grainyVideo({int seconds = 6}) async {
    final out = p.join(_dir.path, 'grainy_$seconds.mp4');
    if (File(out).existsSync()) return out;
    await _run([
      '-y',
      '-f',
      'lavfi',
      '-i',
      'testsrc2=s=1080x1920:r=30:d=$seconds,noise=alls=25:allf=t',
      '-f',
      'lavfi',
      '-i',
      'sine=f=440:d=$seconds',
      '-c:v',
      'libx264',
      '-preset',
      'ultrafast',
      '-b:v',
      '6M',
      '-maxrate',
      '6M',
      '-bufsize',
      '6M',
      '-pix_fmt',
      'yuv420p',
      '-c:a',
      'aac',
      out,
    ]);
    return out;
  }

  /// Video with no audio track at all (screen recording style).
  Future<String> silentVideo() async {
    final out = p.join(_dir.path, 'silent_green.mp4');
    if (File(out).existsSync()) return out;
    await _run([
      '-y',
      '-f',
      'lavfi',
      '-i',
      'color=c=green:s=720x1280:r=30:d=3',
      '-c:v',
      'libx264',
      '-pix_fmt',
      'yuv420p',
      '-an',
      out,
    ]);
    return out;
  }

  /// Video whose sound is real but very quiet (peaks ~0.04, about -28 dBFS).
  Future<String> quietVideo() async {
    final out = p.join(_dir.path, 'quiet_gray.mp4');
    if (File(out).existsSync()) return out;
    await _run([
      '-y',
      '-f',
      'lavfi',
      '-i',
      'color=c=gray:s=720x1280:r=30:d=3',
      '-f',
      'lavfi',
      '-i',
      'aevalsrc=0.04*sin(2*PI*300*t)*abs(sin(PI*t)):s=44100:d=3',
      '-c:v',
      'libx264',
      '-pix_fmt',
      'yuv420p',
      '-c:a',
      'aac',
      '-b:a',
      '96k',
      '-shortest',
      out,
    ]);
    return out;
  }

  /// Sound only: silent until [silentSeconds], then a loud tone to [seconds].
  Future<String> lateTone({
    required int silentSeconds,
    required int seconds,
  }) async {
    final out = p.join(_dir.path, 'late_tone_${silentSeconds}_$seconds.m4a');
    if (File(out).existsSync()) return out;
    await _run([
      '-y',
      '-f',
      'lavfi',
      '-i',
      'sine=frequency=440:sample_rate=48000:duration=$seconds',
      '-af',
      "volume=6:enable='gte(t,$silentSeconds)',"
          "volume=0:enable='lt(t,$silentSeconds)'",
      '-ac',
      '2',
      '-c:a',
      'aac',
      out,
    ]);
    return out;
  }

  /// Sine tone, for music track cases.
  Future<String> tone({int seconds = 8}) async {
    final out = p.join(_dir.path, 'tone_$seconds.m4a');
    if (File(out).existsSync()) return out;
    await _run([
      '-y',
      '-f',
      'lavfi',
      '-i',
      'sine=f=660:d=$seconds',
      '-c:a',
      'aac',
      out,
    ]);
    return out;
  }

  /// Video frame count and first frame time (s) of [video].
  Future<(int, double)> videoFrameStats(String video) async {
    final session = await FFprobeKit.executeWithArguments([
      '-v',
      'error',
      '-select_streams',
      'v',
      '-show_entries',
      'frame=pts_time',
      '-of',
      'csv=p=0',
      video,
    ]);
    final lines = ((await session.getOutput()) ?? '')
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    final first = lines.isEmpty ? -1.0 : double.tryParse(lines.first) ?? -1.0;
    return (lines.length, first);
  }

  /// One frame of [video] at [at], scaled to 360px wide, as PNG bytes.
  Future<Uint8List> frameAt(String video, Duration at) async {
    final out = p.join(
      _dir.path,
      'frame_${DateTime.now().microsecondsSinceEpoch}.png',
    );
    await _run([
      '-y',
      '-ss',
      (at.inMilliseconds / 1000).toStringAsFixed(3),
      '-i',
      video,
      '-frames:v',
      '1',
      '-vf',
      'scale=360:-2',
      out,
    ]);
    final bytes = await File(out).readAsBytes();
    await File(out).delete();
    return bytes;
  }

  /// Share of pixels whose luma differs by more than [threshold] between two
  /// same-size frames: burned-in text shows up, encoder noise does not.
  static double changedShare(Uint8List a, Uint8List b, {int threshold = 80}) {
    final left = img.decodePng(a)!;
    final right = img.decodePng(b)!;
    if (left.width != right.width || left.height != right.height) {
      throw ArgumentError('frame sizes differ');
    }
    var changed = 0;
    for (var y = 0; y < left.height; y++) {
      for (var x = 0; x < left.width; x++) {
        final diff =
            (left.getPixel(x, y).luminance - right.getPixel(x, y).luminance)
                .abs();
        if (diff > threshold) changed++;
      }
    }
    return changed / (left.width * left.height);
  }

  /// Share of pixels brighter than [threshold] (text over a black tail).
  static double brightShare(Uint8List png, {int threshold = 128}) {
    final frame = img.decodePng(png)!;
    var bright = 0;
    for (final pixel in frame) {
      if (pixel.luminance > threshold) bright++;
    }
    return bright / (frame.width * frame.height);
  }

  /// Mean audio level (dB) of [video] over [start]..[start]+[length].
  /// Digital silence reports about -91 dB. [aroundHz] listens only near that
  /// pitch.
  Future<double> meanVolume(
    String video, {
    required Duration start,
    required Duration length,
    int? aroundHz,
  }) async {
    final session = await FFmpegKit.executeWithArguments([
      '-ss',
      (start.inMilliseconds / 1000).toStringAsFixed(3),
      '-t',
      (length.inMilliseconds / 1000).toStringAsFixed(3),
      '-i',
      video,
      '-af',
      aroundHz == null
          ? 'volumedetect'
          : 'bandpass=f=$aroundHz:width_type=h:w=60,'
                'bandpass=f=$aroundHz:width_type=h:w=60,volumedetect',
      '-f',
      'null',
      '-',
    ]);
    final logs = await session.getAllLogsAsString() ?? '';
    final match = RegExp(r'mean_volume:\s*(-?[\d.]+|-inf) dB').firstMatch(logs);
    if (match == null) throw StateError('no volumedetect output:\n$logs');
    final value = match.group(1)!;
    return value == '-inf' ? -91 : double.parse(value);
  }

  /// Copy of [video]'s sound with silence up to the end of its picture.
  Future<String> padSound(String video) async {
    final out = p.join(_dir.path, '${p.basenameWithoutExtension(video)}.wav');
    final length = await const VideoProbeService().readDuration(video);
    await _run([
      '-y',
      '-i',
      video,
      '-vn',
      '-af',
      'apad',
      '-t',
      (length!.inMilliseconds / 1000).toStringAsFixed(3),
      out,
    ]);
    return out;
  }

  Future<String> _image(
    String name, {
    required int width,
    required int height,
    required String color,
  }) async {
    final out = p.join(_dir.path, name);
    if (File(out).existsSync()) return out;
    // Solid fill with a grid so letterbox edges are visible in screenshots.
    await _run([
      '-y',
      '-f',
      'lavfi',
      '-i',
      'color=c=$color:s=${width}x$height',
      '-vf',
      'drawgrid=w=100:h=100:t=4:c=white',
      '-frames:v',
      '1',
      out,
    ]);
    return out;
  }

  Future<String> _video(
    String name, {
    required int width,
    required int height,
  }) async {
    final out = p.join(_dir.path, name);
    if (File(out).existsSync()) return out;
    await _run([
      '-y',
      '-f',
      'lavfi',
      '-i',
      'testsrc2=s=${width}x$height:r=30:d=3',
      '-f',
      'lavfi',
      '-i',
      'sine=f=440:d=3',
      '-c:v',
      'libx264',
      '-pix_fmt',
      'yuv420p',
      '-c:a',
      'aac',
      '-shortest',
      out,
    ]);
    return out;
  }

  Future<void> _run(List<String> args) async {
    final session = await FFmpegKit.executeWithArguments(args);
    final code = await session.getReturnCode();
    if (ReturnCode.isSuccess(code)) return;
    final logs = await session.getAllLogsAsString();
    throw StateError('ffmpeg failed (${args.join(' ')}):\n$logs');
  }
}
