#include "aveditor_engine.h"

#include "json_mini.h"

#include <android/log.h>
#include <android/native_window.h>
#include <android/native_window_jni.h>
#include <media/NdkMediaCodec.h>
#include <media/NdkMediaExtractor.h>
#include <media/NdkMediaFormat.h>
#include <media/NdkMediaMuxer.h>

#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

#include <algorithm>
#include <atomic>
#include <chrono>
#include <cmath>
#include <cstring>
#include <errno.h>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

#define LOG_TAG "AVEditorEngine"
#define LOGI(...) __android_log_print(ANDROID_LOG_INFO, LOG_TAG, __VA_ARGS__)
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, LOG_TAG, __VA_ARGS__)

namespace {

struct Piece {
  int track = 0;
  int64_t comp_start_ms = 0;
  int64_t comp_dur_ms = 0;
  int64_t src_start_ms = 0;
  int64_t src_dur_ms = 0;
  bool hidden = false;
  // File this piece decodes from (multi-clip projects mix several files).
  std::string path;
  // Photo clip: drawn by the compositor from a bitmap, never decoded here.
  bool image = false;
};

struct Blend {
  int64_t start_ms = 0;
  int64_t duration_ms = 0;
  int outgoing = 0;
  int incoming = 1;
  bool to_black = false;
  std::string effect = "fade";
};

struct Plan {
  std::string source_path;
  int64_t total_ms = 0;
  int width = 720;
  int height = 1280;
  std::vector<Piece> pieces;
  std::vector<Blend> blends;
};

struct DecoderSlot {
  AMediaExtractor *extractor = nullptr;
  AMediaCodec *codec = nullptr;
  ANativeWindow *window = nullptr;
  // File the codec is open on, and a file that failed to open (not retried).
  std::string open_path;
  std::string failed_path;
  // Photo piece last composed on this slot (paused: compose once per change).
  std::string shown_image;
  int video_track = -1;
  bool configured = false;
  bool input_eos = false;
  bool output_eos = false;
  int64_t pending_src_ms = -1;
  int64_t last_pts_us = -1;
  // Decoded frame whose pts is still ahead of the clock (playback only).
  ssize_t held_index = -1;
  int64_t held_pts_us = -1;
  // Pts of the newest frame taken out of the codec, rendered or dropped.
  int64_t decoded_pts_us = -1;
  // Set by an explicit seek so the next pump re-positions the decoder.
  bool force_seek = true;
};

// Playback starts decoding the incoming track this far before its piece so
// the codec is open and the first frame is on its texture when the blend begins.
constexpr int64_t kPrewarmMs = 1500;
// A frame may be shown this much before its pts (≈ half a 30 fps frame).
constexpr int64_t kEarlyToleranceUs = 15000;

int64_t now_us() {
  using clock = std::chrono::steady_clock;
  return std::chrono::duration_cast<std::chrono::microseconds>(clock::now().time_since_epoch())
      .count();
}

Plan parse_plan(const char *json) {
  Plan plan;
  plan.source_path = jsonmini::read_string(json, "sourcePath");
  plan.total_ms = jsonmini::read_i64(json, "totalMs");
  plan.width = jsonmini::read_int(json, "width", 720);
  plan.height = jsonmini::read_int(json, "height", 1280);
  for (const auto &obj : jsonmini::read_object_array(json, "pieces")) {
    Piece p;
    p.track = jsonmini::read_int(obj.c_str(), "track");
    p.comp_start_ms = jsonmini::read_i64(obj.c_str(), "compStartMs");
    p.comp_dur_ms = jsonmini::read_i64(obj.c_str(), "compDurMs");
    p.src_start_ms = jsonmini::read_i64(obj.c_str(), "srcStartMs");
    p.src_dur_ms = jsonmini::read_i64(obj.c_str(), "srcDurMs");
    p.hidden = jsonmini::read_int(obj.c_str(), "hidden", 0) != 0;
    p.path = jsonmini::read_string(obj.c_str(), "sourcePath");
    if (p.path.empty()) p.path = plan.source_path;
    p.image = jsonmini::read_string(obj.c_str(), "kind") == "image";
    if (p.comp_dur_ms > 0 && p.src_dur_ms > 0) plan.pieces.push_back(p);
  }
  for (const auto &obj : jsonmini::read_object_array(json, "blends")) {
    Blend b;
    b.start_ms = jsonmini::read_i64(obj.c_str(), "startMs");
    b.duration_ms = jsonmini::read_i64(obj.c_str(), "durationMs");
    b.outgoing = jsonmini::read_int(obj.c_str(), "outgoingTrack");
    b.incoming = jsonmini::read_int(obj.c_str(), "incomingTrack", 1);
    b.to_black = b.incoming < 0 || jsonmini::read_int(obj.c_str(), "toBlack", 0) != 0;
    b.effect = jsonmini::read_string(obj.c_str(), "effect");
    if (b.effect.empty()) b.effect = "fade";
    if (b.duration_ms > 0) plan.blends.push_back(b);
  }
  return plan;
}

const Piece *piece_covering(const Plan &plan, int track, int64_t comp_ms) {
  for (const auto &p : plan.pieces) {
    if (p.track != track || p.hidden) continue;
    if (comp_ms >= p.comp_start_ms && comp_ms < p.comp_start_ms + p.comp_dur_ms) return &p;
  }
  return nullptr;
}

int64_t picture_end_ms(const Plan &plan) {
  int64_t end = 0;
  for (const auto &p : plan.pieces) {
    if (p.hidden) continue;
    end = std::max(end, p.comp_start_ms + p.comp_dur_ms);
  }
  return end;
}

int64_t source_ms_at(const Piece &p, int64_t comp_ms) {
  if (p.comp_dur_ms <= 0) return p.src_start_ms;
  double t = static_cast<double>(comp_ms - p.comp_start_ms) / static_cast<double>(p.comp_dur_ms);
  t = std::clamp(t, 0.0, 1.0);
  return p.src_start_ms +
         static_cast<int64_t>(t * static_cast<double>(p.src_dur_ms));
}

void release_slot(DecoderSlot &slot) {
  if (slot.codec) {
    AMediaCodec_stop(slot.codec);
    AMediaCodec_delete(slot.codec);
    slot.codec = nullptr;
  }
  if (slot.extractor) {
    AMediaExtractor_delete(slot.extractor);
    slot.extractor = nullptr;
  }
  slot.configured = false;
  slot.open_path.clear();
  slot.input_eos = false;
  slot.output_eos = false;
  slot.video_track = -1;
  slot.pending_src_ms = -1;
  slot.last_pts_us = -1;
  slot.held_index = -1;
  slot.held_pts_us = -1;
  slot.decoded_pts_us = -1;
  slot.force_seek = true;
}

/** Platform software decoders for [mime], Codec2 names first then OMX. */
static std::vector<std::string> software_decoders_for(const char *mime) {
  const std::string m(mime ? mime : "");
  if (m == "video/avc") return {"c2.android.avc.decoder", "OMX.google.h264.decoder"};
  if (m == "video/hevc") return {"c2.android.hevc.decoder", "OMX.google.hevc.decoder"};
  if (m == "video/x-vnd.on2.vp9") return {"c2.android.vp9.decoder", "OMX.google.vp9.decoder"};
  if (m == "video/x-vnd.on2.vp8") return {"c2.android.vp8.decoder", "OMX.google.vp8.decoder"};
  if (m == "video/av01") return {"c2.android.av1.decoder"};
  if (m == "video/mp4v-es") return {"c2.android.mpeg4.decoder", "OMX.google.mpeg4.decoder"};
  if (m == "video/3gpp") return {"c2.android.h263.decoder", "OMX.google.h263.decoder"};
  return {};
}

bool open_slot(DecoderSlot &slot, const std::string &path, ANativeWindow *window) {
  release_slot(slot);
  if (!window || path.empty()) return false;
  slot.window = window;
  slot.extractor = AMediaExtractor_new();
  // Path-based setDataSource is often AMEDIA_ERROR_UNSUPPORTED on emulators.
  // Prefer a file descriptor (MediaExtractor dups it).
  media_status_t st = AMEDIA_ERROR_UNKNOWN;
  const int fd = open(path.c_str(), O_RDONLY);
  if (fd >= 0) {
    struct stat info {};
    if (fstat(fd, &info) == 0 && info.st_size > 0) {
      st = AMediaExtractor_setDataSourceFd(slot.extractor, fd, 0, info.st_size);
    } else {
      LOGE("fstat failed path=%s errno=%d", path.c_str(), errno);
    }
    close(fd);
  } else {
    LOGE("open failed path=%s errno=%d", path.c_str(), errno);
  }
  if (st != AMEDIA_OK) {
    st = AMediaExtractor_setDataSource(slot.extractor, path.c_str());
  }
  if (st != AMEDIA_OK) {
    LOGE("setDataSource failed %d path=%s", st, path.c_str());
    release_slot(slot);
    slot.failed_path = path;
    return false;
  }
  slot.failed_path.clear();
  const size_t tracks = AMediaExtractor_getTrackCount(slot.extractor);
  for (size_t i = 0; i < tracks; ++i) {
    AMediaFormat *fmt = AMediaExtractor_getTrackFormat(slot.extractor, i);
    const char *mime = nullptr;
    AMediaFormat_getString(fmt, AMEDIAFORMAT_KEY_MIME, &mime);
    if (mime && strncmp(mime, "video/", 6) == 0) {
      slot.video_track = static_cast<int>(i);
      AMediaExtractor_selectTrack(slot.extractor, i);
      // Hardware first. Phones cap concurrent hardware decoders (the editor
      // preview, ExoPlayer and an export can exhaust them: configure -5001),
      // so fall back to the platform software decoder instead of failing —
      // a failed slot used to export overlays on a black picture.
      slot.codec = nullptr;
      std::vector<std::string> names = software_decoders_for(mime);
      for (int attempt = -1; attempt < static_cast<int>(names.size()); ++attempt) {
        AMediaCodec *codec = attempt < 0
            ? AMediaCodec_createDecoderByType(mime)
            : AMediaCodec_createCodecByName(names[attempt].c_str());
        if (!codec) continue;
        st = AMediaCodec_configure(codec, fmt, window, nullptr, 0);
        if (st == AMEDIA_OK) st = AMediaCodec_start(codec);
        if (st == AMEDIA_OK) {
          if (attempt >= 0) LOGI("decoder fallback %s", names[attempt].c_str());
          slot.codec = codec;
          break;
        }
        LOGE("decoder %s failed %d", attempt < 0 ? "hw" : names[attempt].c_str(), st);
        AMediaCodec_delete(codec);
      }
      AMediaFormat_delete(fmt);
      if (!slot.codec) {
        release_slot(slot);
        return false;
      }
      slot.configured = true;
      slot.open_path = path;
      return true;
    }
    AMediaFormat_delete(fmt);
  }
  release_slot(slot);
  return false;
}

/** Opens [path] on [slot] unless it is already open there. False if unusable. */
bool slot_on_path(DecoderSlot &slot, const std::string &path) {
  if (slot.configured && slot.open_path == path) return true;
  if (!slot.window || path.empty() || slot.failed_path == path) return false;
  if (!open_slot(slot, path, slot.window)) {
    LOGE("open_slot failed path=%s", path.c_str());
    return false;
  }
  return true;
}

void seek_slot(DecoderSlot &slot, int64_t src_ms) {
  if (!slot.configured || !slot.extractor) return;
  const int64_t us = src_ms * 1000;
  AMediaExtractor_seekTo(slot.extractor, us, AMEDIAEXTRACTOR_SEEK_PREVIOUS_SYNC);
  // flush returns every output buffer, including a held one.
  AMediaCodec_flush(slot.codec);
  slot.input_eos = false;
  slot.output_eos = false;
  slot.pending_src_ms = src_ms;
  slot.last_pts_us = -1;
  slot.held_index = -1;
  slot.held_pts_us = -1;
  slot.decoded_pts_us = -1;
  slot.force_seek = false;
}

/** True when decoding forward from where the slot is cannot reach [src_ms] quickly. */
bool slot_needs_seek(const DecoderSlot &slot, int64_t src_ms) {
  if (slot.force_seek) return true;
  int64_t at = slot.pending_src_ms;
  if (slot.last_pts_us >= 0) at = slot.last_pts_us / 1000;
  if (slot.held_pts_us >= 0) at = std::min(at, slot.held_pts_us / 1000);
  if (at < 0) return true;
  return src_ms + 100 < at || src_ms > at + 1000;
}

/**
 * Paused scrub: re-seek (flush) only when decoding forward cannot reach
 * [src_ms]. A drag that keeps moving forward keeps the decoder running toward
 * the newest target instead of restarting from the keyframe on every tick.
 */
bool slot_needs_scrub_seek(const DecoderSlot &slot, int64_t src_ms) {
  if (slot.force_seek) return true;
  const int64_t src_us = src_ms * 1000;
  // Already on screen.
  if (slot.last_pts_us >= 0 && std::llabs(src_us - slot.last_pts_us) <= kEarlyToleranceUs) {
    return false;
  }
  // Earliest pts the codec can still hand out.
  int64_t floor_us = -1;
  if (slot.held_pts_us >= 0) {
    floor_us = slot.held_pts_us;
  } else if (slot.decoded_pts_us >= 0) {
    floor_us = slot.decoded_pts_us + 1;
  } else if (slot.pending_src_ms >= 0) {
    // Just seeked: the codec restarts at the keyframe before pending_src_ms.
    return src_ms < slot.pending_src_ms || src_ms > slot.pending_src_ms + 1000;
  } else {
    return true;
  }
  if (src_us + kEarlyToleranceUs < floor_us) return true;  // target frame already passed
  const int64_t ahead_us = std::max(floor_us, slot.pending_src_ms * 1000);
  return src_us > ahead_us + 1000 * 1000;  // a fresh keyframe is closer
}

void feed_slot(DecoderSlot &slot) {
  if (slot.input_eos) return;
  for (int i = 0; i < 4; ++i) {
    ssize_t ix = AMediaCodec_dequeueInputBuffer(slot.codec, 0);
    if (ix < 0) break;
    size_t size = 0;
    uint8_t *buf = AMediaCodec_getInputBuffer(slot.codec, ix, &size);
    if (!buf) break;
    ssize_t sample = AMediaExtractor_readSampleData(slot.extractor, buf, size);
    if (sample < 0) {
      AMediaCodec_queueInputBuffer(
          slot.codec, ix, 0, 0, 0, AMEDIACODEC_BUFFER_FLAG_END_OF_STREAM);
      slot.input_eos = true;
      break;
    }
    const int64_t pts = AMediaExtractor_getSampleTime(slot.extractor);
    AMediaCodec_queueInputBuffer(slot.codec, ix, 0, sample, pts, 0);
    AMediaExtractor_advance(slot.extractor);
  }
}

/** Next decoded frame index, or -1. Format/buffer change notices are skipped. */
ssize_t dequeue_frame(DecoderSlot &slot, int64_t *pts_us) {
  for (int i = 0; i < 4; ++i) {
    AMediaCodecBufferInfo info;
    ssize_t ox = AMediaCodec_dequeueOutputBuffer(slot.codec, &info, 0);
    if (ox == AMEDIACODEC_INFO_OUTPUT_FORMAT_CHANGED ||
        ox == AMEDIACODEC_INFO_OUTPUT_BUFFERS_CHANGED) {
      continue;
    }
    if (ox < 0) return -1;
    if (info.flags & AMEDIACODEC_BUFFER_FLAG_END_OF_STREAM) slot.output_eos = true;
    if (info.size <= 0 && (info.flags & AMEDIACODEC_BUFFER_FLAG_END_OF_STREAM)) {
      AMediaCodec_releaseOutputBuffer(slot.codec, ox, false);
      return -1;
    }
    *pts_us = info.presentationTimeUs;
    slot.decoded_pts_us = info.presentationTimeUs;
    return ox;
  }
  return -1;
}

/**
 * Playback pacing: show the newest frame whose pts has been reached by the
 * clock. A frame that is still in the future stays held in the codec until
 * the clock gets there, so video never runs ahead of the composition time.
 */
bool pump_slot_paced(DecoderSlot &slot, int64_t target_src_ms) {
  if (!slot.configured) return false;
  feed_slot(slot);
  const int64_t target_us = target_src_ms * 1000;
  const int64_t due_us = target_us + kEarlyToleranceUs;
  for (int i = 0; i < 16; ++i) {
    if (slot.held_index < 0) {
      int64_t pts = 0;
      const ssize_t ox = dequeue_frame(slot, &pts);
      if (ox < 0) {
        feed_slot(slot);
        return false;
      }
      slot.held_index = ox;
      slot.held_pts_us = pts;
    }
    if (slot.held_pts_us > due_us) return false;  // still in the future: keep holding

    // Held frame is due. If a newer frame is due too, drop this one (catch-up).
    int64_t next_pts = 0;
    const ssize_t next = dequeue_frame(slot, &next_pts);
    if (next >= 0 && next_pts <= due_us) {
      AMediaCodec_releaseOutputBuffer(slot.codec, slot.held_index, false);
      slot.held_index = next;
      slot.held_pts_us = next_pts;
      feed_slot(slot);
      continue;
    }
    // One render per pump: the newest due frame.
    AMediaCodec_releaseOutputBuffer(slot.codec, slot.held_index, true);
    slot.last_pts_us = slot.held_pts_us;
    slot.held_index = next;  // -1 or a future frame
    slot.held_pts_us = next >= 0 ? next_pts : -1;
    feed_slot(slot);
    return true;
  }
  // Still catching up after many drops: show the newest so the picture moves.
  if (slot.held_index >= 0 && slot.held_pts_us <= due_us) {
    AMediaCodec_releaseOutputBuffer(slot.codec, slot.held_index, true);
    slot.last_pts_us = slot.held_pts_us;
    slot.held_index = -1;
    slot.held_pts_us = -1;
    return true;
  }
  return false;
}

/**
 * Paused scrub: render only the frame on screen at [target_src_ms] — the
 * newest frame at or before it — never the frames decoded on the way there
 * from the keyframe. The candidate is held until the next frame proves it is
 * the newest (next pts is past the target) or the stream ends.
 */
bool pump_slot_scrub(DecoderSlot &slot, int64_t target_src_ms) {
  if (!slot.configured) return false;
  feed_slot(slot);
  const int64_t due_us = target_src_ms * 1000 + kEarlyToleranceUs;
  for (int i = 0; i < 32; ++i) {
    if (slot.held_index < 0) {
      int64_t pts = 0;
      const ssize_t ox = dequeue_frame(slot, &pts);
      if (ox < 0) {
        feed_slot(slot);
        return false;
      }
      slot.held_index = ox;
      slot.held_pts_us = pts;
    }
    if (slot.held_pts_us > due_us) {
      // First decoded frame is already past the target (seek landed late):
      // show it once rather than leaving the previous picture up.
      // After a render, held is simply the frame after the one on screen.
      if (slot.last_pts_us >= 0) return false;
      AMediaCodec_releaseOutputBuffer(slot.codec, slot.held_index, true);
      slot.last_pts_us = slot.held_pts_us;
      slot.held_index = -1;
      slot.held_pts_us = -1;
      return true;
    }
    int64_t next_pts = 0;
    const ssize_t next = dequeue_frame(slot, &next_pts);
    if (next < 0) {
      if (!slot.output_eos) {
        feed_slot(slot);
        return false;  // wait: the next frame decides whether held is the target
      }
      // Stream ended: held is the last frame.
      AMediaCodec_releaseOutputBuffer(slot.codec, slot.held_index, true);
      slot.last_pts_us = slot.held_pts_us;
      slot.held_index = -1;
      slot.held_pts_us = -1;
      return true;
    }
    if (next_pts <= due_us) {
      // Still on the way from the keyframe: drop silently.
      AMediaCodec_releaseOutputBuffer(slot.codec, slot.held_index, false);
      slot.held_index = next;
      slot.held_pts_us = next_pts;
      feed_slot(slot);
      continue;
    }
    // held is the newest frame at or before the target.
    AMediaCodec_releaseOutputBuffer(slot.codec, slot.held_index, true);
    slot.last_pts_us = slot.held_pts_us;
    slot.held_index = next;
    slot.held_pts_us = next_pts;
    feed_slot(slot);
    return true;
  }
  return false;
}

/** Export: true once the frame on screen is the one for [src_ms]. */
bool export_frame_ready(const DecoderSlot &slot, int64_t src_ms) {
  const int64_t due_us = src_ms * 1000 + kEarlyToleranceUs;
  if (slot.last_pts_us < 0 || slot.last_pts_us > due_us) return false;
  if (slot.held_index >= 0) return slot.held_pts_us > due_us;
  return slot.output_eos;
}

/** Export: decode until the frame for [src_ms] is rendered, at most ~2 s. */
void export_wait_for_frame(DecoderSlot &slot, int64_t src_ms) {
  for (int i = 0; i < 2000; ++i) {
    if (export_frame_ready(slot, src_ms)) return;
    if (pump_slot_scrub(slot, src_ms)) return;
    if (slot.output_eos && slot.held_index < 0) return;
    std::this_thread::sleep_for(std::chrono::milliseconds(1));
  }
  LOGE("export frame timeout src=%lld", (long long)src_ms);
}

}  // namespace

struct AveditorEngine {
  JavaVM *vm = nullptr;
  jobject j_engine = nullptr;  // global ref
  jmethodID on_progress = nullptr;
  jmethodID on_need_compose = nullptr;

  std::mutex mu;
  Plan plan;
  DecoderSlot slots[2];
  ANativeWindow *output_window = nullptr;  // unused for decode; GL writes here in Kotlin

  std::atomic<bool> playing{false};
  std::atomic<bool> cancel_export{false};
  // Export running elsewhere: hold no hardware decoders (see set_decoders_suspended).
  bool decoders_suspended = false;
  int64_t position_ms = 0;
  int64_t anchor_pos_ms = 0;
  int64_t anchor_us = 0;
  bool has_anchor = false;
  // Composition time of the picture last put on screen. A slow decoder
  // trails the clock, so pause parks here instead of at the clock.
  int64_t shown_pos_ms = -1;
};

/**
 * Source time [slot] should be decoding at composition time [pos]: the piece
 * on screen now, or the start of its next piece when that begins within
 * [kPrewarmMs] (so the blend's incoming picture is ready on time).
 */
static const Piece *playback_target(const Plan &plan, int slot, int64_t pos, int64_t *src_ms) {
  if (const Piece *piece = piece_covering(plan, slot, pos)) {
    *src_ms = source_ms_at(*piece, pos);
    return piece;
  }
  const Piece *next = nullptr;
  for (const auto &p : plan.pieces) {
    if (p.track != slot || p.hidden || p.comp_start_ms <= pos) continue;
    if (p.comp_start_ms - pos > kPrewarmMs) continue;
    if (!next || p.comp_start_ms < next->comp_start_ms) next = &p;
  }
  if (!next) return nullptr;
  *src_ms = next->src_start_ms;
  return next;
}

/** Playback: both decoders stay open; each one decodes toward its target. */
static int pump_playback_slots(AveditorEngine *engine, int64_t pos) {
  const bool scrub = !engine->playing.load();
  int framed = 0;
  for (int slot = 0; slot < 2; ++slot) {
    DecoderSlot &s = engine->slots[slot];
    int64_t src = 0;
    const Piece *piece = playback_target(engine->plan, slot, pos, &src);
    if (!piece) continue;
    if (piece->image) {
      // The compositor draws photos itself; free the decoder for the next video.
      if (s.configured) release_slot(s);
      if (!piece_covering(engine->plan, slot, pos)) continue;  // prewarm: nothing to do
      if (!scrub || s.shown_image != piece->path) framed = 1;
      s.shown_image = piece->path;
      continue;
    }
    s.shown_image.clear();
    // A piece from another file reopens the decoder on that file.
    if (!slot_on_path(s, piece->path)) continue;
    if (scrub) {
      if (slot_needs_scrub_seek(s, src)) seek_slot(s, src);
      if (pump_slot_scrub(s, src)) framed = 1;
      continue;
    }
    if (slot_needs_seek(s, src)) seek_slot(s, src);
    if (pump_slot_paced(s, src)) {
      framed = 1;
      const int64_t lag_ms = std::max<int64_t>(0, src - s.last_pts_us / 1000);
      engine->shown_pos_ms = std::max<int64_t>(0, pos - lag_ms);
    }
  }
  return framed;
}

AveditorEngine *aveditor_engine_create(JNIEnv *env, jobject j_engine) {
  auto *engine = new AveditorEngine();
  env->GetJavaVM(&engine->vm);
  engine->j_engine = env->NewGlobalRef(j_engine);
  jclass cls = env->GetObjectClass(j_engine);
  // A missing callback (e.g. stripped by R8) must not abort the process:
  // clear the NoSuchMethodError and skip the call instead.
  engine->on_progress = env->GetMethodID(cls, "nativeOnExportProgress", "(D)V");
  if (env->ExceptionCheck()) {
    env->ExceptionClear();
    engine->on_progress = nullptr;
    LOGE("nativeOnExportProgress not found");
  }
  engine->on_need_compose = env->GetMethodID(cls, "nativeOnFrame", "(JIFLjava/lang/String;)V");
  if (env->ExceptionCheck()) {
    env->ExceptionClear();
    engine->on_need_compose = nullptr;
    LOGE("nativeOnFrame not found");
  }
  env->DeleteLocalRef(cls);
  return engine;
}

void aveditor_engine_release(AveditorEngine *engine) {
  if (!engine) return;
  std::lock_guard<std::mutex> lock(engine->mu);
  release_slot(engine->slots[0]);
  release_slot(engine->slots[1]);
  if (engine->output_window) {
    ANativeWindow_release(engine->output_window);
    engine->output_window = nullptr;
  }
  if (engine->vm && engine->j_engine) {
    JNIEnv *env = nullptr;
    if (engine->vm->GetEnv(reinterpret_cast<void **>(&env), JNI_VERSION_1_6) == JNI_OK) {
      env->DeleteGlobalRef(engine->j_engine);
    }
  }
  delete engine;
}

int aveditor_engine_set_plan(AveditorEngine *engine, const char *json_utf8) {
  if (!engine || !json_utf8) return -1;
  std::lock_guard<std::mutex> lock(engine->mu);
  release_slot(engine->slots[0]);
  release_slot(engine->slots[1]);
  for (auto &slot : engine->slots) {
    slot.failed_path.clear();
    slot.shown_image.clear();
  }
  engine->plan = parse_plan(json_utf8);
  engine->position_ms = 0;
  engine->has_anchor = false;
  engine->playing = false;
  LOGI(
      "plan path=%s totalMs=%lld pieces=%zu blends=%zu",
      engine->plan.source_path.c_str(),
      (long long)engine->plan.total_ms,
      engine->plan.pieces.size(),
      engine->plan.blends.size());
  return 0;
}

int aveditor_engine_set_output_surface(JNIEnv *env, AveditorEngine *engine, jobject surface) {
  if (!engine) return -1;
  std::lock_guard<std::mutex> lock(engine->mu);
  if (engine->output_window) {
    ANativeWindow_release(engine->output_window);
    engine->output_window = nullptr;
  }
  if (surface) {
    engine->output_window = ANativeWindow_fromSurface(env, surface);
  }
  return 0;
}

int aveditor_engine_set_decoder_surface(
    JNIEnv *env, AveditorEngine *engine, int slot, jobject surface) {
  if (!engine || slot < 0 || slot > 1) return -1;
  std::lock_guard<std::mutex> lock(engine->mu);
  release_slot(engine->slots[slot]);
  if (engine->slots[slot].window) {
    // window owned by Surface/SurfaceTexture; only detach pointer
    engine->slots[slot].window = nullptr;
  }
  if (surface) {
    engine->slots[slot].window = ANativeWindow_fromSurface(env, surface);
  }
  return 0;
}

void aveditor_engine_play(AveditorEngine *engine) {
  if (!engine) return;
  std::lock_guard<std::mutex> lock(engine->mu);
  engine->shown_pos_ms = -1;
  engine->playing = true;
  engine->anchor_pos_ms = engine->position_ms;
  engine->anchor_us = now_us();
  engine->has_anchor = true;
}

void aveditor_engine_pause(AveditorEngine *engine) {
  if (!engine) return;
  std::lock_guard<std::mutex> lock(engine->mu);
  if (engine->playing && engine->has_anchor) {
    const int64_t clock_ms = engine->anchor_pos_ms + (now_us() - engine->anchor_us) / 1000;
    // Stop on the frame the user sees, not where the clock ran ahead to.
    const bool trailing = engine->shown_pos_ms >= engine->anchor_pos_ms &&
                          engine->shown_pos_ms <= clock_ms;
    engine->position_ms = trailing ? engine->shown_pos_ms : clock_ms;
  }
  engine->playing = false;
  engine->has_anchor = false;
}

void aveditor_engine_seek(AveditorEngine *engine, int64_t position_ms) {
  if (!engine) return;
  std::lock_guard<std::mutex> lock(engine->mu);
  engine->position_ms = std::clamp(position_ms, (int64_t)0, std::max(engine->plan.total_ms, (int64_t)0));
  engine->anchor_pos_ms = engine->position_ms;
  engine->anchor_us = now_us();
  engine->has_anchor = engine->playing.load();
  // A photo under the new playhead is composed again (the plan may have changed).
  engine->slots[0].shown_image.clear();
  engine->slots[1].shown_image.clear();
  // Paused scrubs let slot_needs_scrub_seek decide; a flush per drag tick
  // restarted decoding from the keyframe and the target was never reached.
  if (engine->playing.load()) {
    engine->slots[0].force_seek = true;
    engine->slots[1].force_seek = true;
  }
}

int64_t aveditor_engine_position_ms(AveditorEngine *engine) {
  if (!engine) return 0;
  std::lock_guard<std::mutex> lock(engine->mu);
  if (engine->playing && engine->has_anchor) {
    engine->position_ms = engine->anchor_pos_ms + (now_us() - engine->anchor_us) / 1000;
    if (engine->position_ms >= engine->plan.total_ms) {
      engine->position_ms = engine->plan.total_ms;
      engine->playing = false;
      engine->has_anchor = false;
    }
  }
  return engine->position_ms;
}

int64_t aveditor_engine_duration_ms(AveditorEngine *engine) {
  if (!engine) return 0;
  std::lock_guard<std::mutex> lock(engine->mu);
  return engine->plan.total_ms;
}

int aveditor_engine_is_playing(AveditorEngine *engine) {
  return engine && engine->playing.load() ? 1 : 0;
}

void aveditor_engine_active_slots(
    AveditorEngine *engine, int *out_a, int *out_b, float *blend_t, char *effect, int effect_cap) {
  if (out_a) *out_a = 0;
  if (out_b) *out_b = 0;
  if (blend_t) *blend_t = 0.f;
  if (effect && effect_cap > 0) effect[0] = 0;
  if (!engine) return;
  const int64_t pos = engine->position_ms;
  for (const auto &b : engine->plan.blends) {
    if (pos >= b.start_ms && pos < b.start_ms + b.duration_ms) {
      if (b.to_black) {
        // Outro into black pad — only the outgoing decoder is needed.
        if (b.outgoing == 0) {
          if (out_a) *out_a = 1;
        } else {
          if (out_b) *out_b = 1;
        }
      } else {
        if (out_a) *out_a = 1;
        if (out_b) *out_b = 1;
      }
      if (blend_t) {
        *blend_t = b.duration_ms > 0
                       ? static_cast<float>(pos - b.start_ms) / static_cast<float>(b.duration_ms)
                       : 1.f;
      }
      if (effect && effect_cap > 0) {
        strncpy(effect, b.effect.c_str(), effect_cap - 1);
        effect[effect_cap - 1] = 0;
      }
      return;
    }
  }
  // Solo: whichever track has a visible piece.
  if (piece_covering(engine->plan, 0, pos)) {
    if (out_a) *out_a = 1;
  } else if (piece_covering(engine->plan, 1, pos)) {
    if (out_b) *out_b = 1;
  } else if (pos < picture_end_ms(engine->plan)) {
    // Rounding gap between pieces: keep the last frame up.
    if (out_a) *out_a = 1;
  }
  // Past the picture (music / text tail): no track → black frame.
}

int aveditor_engine_pump(AveditorEngine *engine) {
  if (!engine) return 0;
  std::lock_guard<std::mutex> lock(engine->mu);
  if (engine->playing && engine->has_anchor) {
    engine->position_ms = engine->anchor_pos_ms + (now_us() - engine->anchor_us) / 1000;
    if (engine->position_ms >= engine->plan.total_ms) {
      engine->position_ms = engine->plan.total_ms;
      engine->playing = false;
      engine->has_anchor = false;
    }
  }
  const int64_t pos = engine->position_ms;
  if (engine->decoders_suspended) return 0;
  const int framed = pump_playback_slots(engine, pos);

  if (framed && engine->vm && engine->j_engine && engine->on_need_compose) {
    JNIEnv *env = nullptr;
    bool attached = false;
    if (engine->vm->GetEnv(reinterpret_cast<void **>(&env), JNI_VERSION_1_6) != JNI_OK) {
      if (engine->vm->AttachCurrentThread(&env, nullptr) == JNI_OK) attached = true;
    }
    if (env && engine->on_need_compose) {
      int a = 0, b = 0;
      float t = 0.f;
      char effect[64] = {};
      aveditor_engine_active_slots(engine, &a, &b, &t, effect, 64);
      const int mask = (a ? 1 : 0) | (b ? 2 : 0);
      jstring jEffect = env->NewStringUTF(effect);
      env->CallVoidMethod(engine->j_engine, engine->on_need_compose, (jlong)pos, mask, t, jEffect);
      if (env->ExceptionCheck()) env->ExceptionClear();
      env->DeleteLocalRef(jEffect);
      if (attached) engine->vm->DetachCurrentThread();
    }
  }
  return framed;
}

/**
 * Frees this (preview) engine's decoders while an export runs in another
 * engine: phones allow only a few hardware decoders at once. Slots reopen
 * lazily (with a seek) on the first pump after resuming.
 */
void aveditor_engine_set_decoders_suspended(AveditorEngine *engine, bool suspended) {
  if (!engine) return;
  std::lock_guard<std::mutex> lock(engine->mu);
  engine->decoders_suspended = suspended;
  if (suspended) {
    for (auto &slot : engine->slots) release_slot(slot);
  }
}

void aveditor_engine_cancel_export(AveditorEngine *engine) {
  if (engine) engine->cancel_export = true;
}

int aveditor_engine_export(
    AveditorEngine *engine, const char *path_utf8, int width, int height, int fps) {
  if (!engine || !path_utf8 || fps <= 0) return -1;
  engine->cancel_export = false;
  // Export is driven from Kotlin (compose → encoder). Native advances the
  // composition clock in discrete frame steps and pumps decoders.
  std::lock_guard<std::mutex> lock(engine->mu);
  if (engine->plan.total_ms <= 0) return -1;
  engine->playing = false;
  engine->has_anchor = false;
  for (int64_t frame = 0;; ++frame) {
    // From the frame number: adding whole milliseconds would drift.
    const int64_t pos = frame * 1000 / fps;
    if (pos > engine->plan.total_ms) break;
    if (engine->cancel_export.load()) return -2;
    engine->position_ms = pos;
    // Decode each clip forward, frame after frame (re-seek only on a cut or
    // jump), and wait for the exact frame. Seeking from the keyframe on every
    // frame and giving up after a few polls left a hardware decoder that is
    // slow to open (a phone's, not the emulator's) with no frame at all.
    for (int slot = 0; slot < 2; ++slot) {
      DecoderSlot &s = engine->slots[slot];
      const Piece *piece = piece_covering(engine->plan, slot, pos);
      if (!piece) continue;
      if (piece->image) {
        if (s.configured) release_slot(s);
        continue;
      }
      if (!slot_on_path(s, piece->path)) {
        // No decoder at all: fail instead of encoding a black picture.
        LOGE("export: no decoder for %s", piece->path.c_str());
        return -3;
      }
      const int64_t src = source_ms_at(*piece, pos);
      if (slot_needs_scrub_seek(s, src)) seek_slot(s, src);
      export_wait_for_frame(s, src);
    }
    if (engine->vm && engine->j_engine && engine->on_progress) {
      JNIEnv *env = nullptr;
      bool attached = false;
      if (engine->vm->GetEnv(reinterpret_cast<void **>(&env), JNI_VERSION_1_6) != JNI_OK) {
        if (engine->vm->AttachCurrentThread(&env, nullptr) == JNI_OK) attached = true;
      }
      if (env) {
        const double p =
            engine->plan.total_ms > 0 ? static_cast<double>(pos) / engine->plan.total_ms : 1.0;
        if (engine->on_progress) {
          env->CallVoidMethod(engine->j_engine, engine->on_progress, p);
          if (env->ExceptionCheck()) env->ExceptionClear();
        }
        if (engine->on_need_compose) {
          int a = 0, b = 0;
          float t = 0.f;
          char effect[64] = {};
          aveditor_engine_active_slots(engine, &a, &b, &t, effect, 64);
          const int mask = (a ? 1 : 0) | (b ? 2 : 0);
          jstring jEffect = env->NewStringUTF(effect);
          env->CallVoidMethod(
              engine->j_engine, engine->on_need_compose, (jlong)pos, mask, t, jEffect);
          env->DeleteLocalRef(jEffect);
        }
        if (attached) engine->vm->DetachCurrentThread();
      }
    }
  }
  (void)width;
  (void)height;
  (void)path_utf8;
  return 0;
}
