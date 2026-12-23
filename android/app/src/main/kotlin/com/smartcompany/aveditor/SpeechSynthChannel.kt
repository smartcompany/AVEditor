package com.smartcompany.aveditor

import android.content.Context
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.Locale
import java.util.UUID

/// Device text-to-speech for narration (lib/services/device_speech_service.dart):
/// lists the installed voices for a language and speaks one text into a WAV
/// file with the system TTS engine.
object SpeechSynthChannel {
  private const val CHANNEL = "aveditor/speech_synth"

  private val main = Handler(Looper.getMainLooper())
  private var tts: TextToSpeech? = null
  private var ready = false
  /// Calls that came before the engine finished starting.
  private val waiting = mutableListOf<(Boolean) -> Unit>()
  /// The running synthesize call by utterance id; one at a time.
  private var pendingId: String? = null
  private var pending: MethodChannel.Result? = null

  fun register(engine: FlutterEngine, context: Context) {
    val app = context.applicationContext
    MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
      withEngine(app) { ok ->
        if (!ok) {
          result.error("unavailable", "no TTS engine", null)
        } else {
          handle(call, result)
        }
      }
    }
  }

  private fun withEngine(context: Context, block: (Boolean) -> Unit) {
    if (ready) {
      block(true)
      return
    }
    waiting.add(block)
    if (tts != null) return
    tts = TextToSpeech(context) { status ->
      main.post {
        ready = status == TextToSpeech.SUCCESS
        if (ready) tts?.setOnUtteranceProgressListener(listener)
        val calls = waiting.toList()
        waiting.clear()
        if (!ready) {
          tts?.shutdown()
          tts = null
        }
        calls.forEach { it(ready) }
      }
    }
  }

  private val listener = object : UtteranceProgressListener() {
    override fun onStart(utteranceId: String?) {}

    override fun onDone(utteranceId: String?) {
      main.post { finish(utteranceId, null) }
    }

    @Deprecated("Deprecated in Java")
    override fun onError(utteranceId: String?) {
      main.post { finish(utteranceId, "failed") }
    }

    override fun onError(utteranceId: String?, errorCode: Int) {
      main.post { finish(utteranceId, "failed $errorCode") }
    }

    override fun onStop(utteranceId: String?, interrupted: Boolean) {
      main.post { finish(utteranceId, "cancelled") }
    }
  }

  private fun finish(utteranceId: String?, error: String?) {
    if (utteranceId == null || utteranceId != pendingId) return
    val result = pending ?: return
    pending = null
    pendingId = null
    if (error == null) result.success(true) else result.error("failed", error, null)
  }

  private fun handle(call: MethodCall, result: MethodChannel.Result) {
    val engine = tts ?: return result.error("unavailable", "no TTS engine", null)
    when (call.method) {
      "voices" -> {
        val lang = call.argument<String>("lang")
          ?: return result.error("bad_args", "lang", null)
        result.success(voices(engine, lang))
      }
      "synthesize" -> {
        val text = call.argument<String>("text")
        val path = call.argument<String>("path")
        val lang = call.argument<String>("lang")
        if (text == null || path == null || lang == null) {
          return result.error("bad_args", "text/path/lang", null)
        }
        if (pending != null) return result.error("busy", null, null)
        val voiceId = call.argument<String>("voiceId")
        val voice = voiceId?.let { id -> engine.voices?.firstOrNull { it.name == id } }
        if (voice != null) {
          engine.voice = voice
        } else {
          engine.language = Locale.forLanguageTag(lang)
        }
        engine.setSpeechRate((call.argument<Double>("rate") ?: 1.0).toFloat())
        engine.setPitch((call.argument<Double>("pitch") ?: 1.0).toFloat())
        val file = File(path)
        file.delete()
        val id = UUID.randomUUID().toString()
        pendingId = id
        pending = result
        if (engine.synthesizeToFile(text, Bundle(), file, id) != TextToSpeech.SUCCESS) {
          finish(id, "failed")
        }
      }
      "stop" -> {
        engine.stop()
        finish(pendingId, "cancelled")
        result.success(null)
      }
      else -> result.notImplemented()
    }
  }

  /// Installed voices whose language is [lang] (`ko`, `en`, …), offline ones
  /// first, best quality first. Android doesn't say a voice's gender.
  private fun voices(engine: TextToSpeech, lang: String): List<Map<String, Any>> {
    val all = engine.voices ?: return emptyList()
    return all
      .filter { it.locale.language.equals(lang, ignoreCase = true) }
      .filter { !it.features.contains(TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED) }
      .sortedWith(
        compareBy<android.speech.tts.Voice> { it.isNetworkConnectionRequired }
          .thenByDescending { it.quality },
      )
      .map {
        mapOf(
          "id" to it.name,
          "name" to it.name,
          "language" to it.locale.toLanguageTag(),
          "gender" to "",
          "quality" to it.quality,
        )
      }
  }
}
