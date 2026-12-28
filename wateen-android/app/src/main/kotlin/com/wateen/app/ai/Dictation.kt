package com.wateen.app.ai

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.*
import androidx.compose.ui.platform.LocalContext
import androidx.core.content.ContextCompat
import com.wateen.app.design.LocalStill
import com.wateen.app.design.LocalWords

/** Speech to text (Dictation in CoachMemory.swift), on the phone itself where the phone can. Nothing is recorded. */
class Dictation(private val context: Context, private val arabic: Boolean) {
    var listening by mutableStateOf(false); private set
    var text by mutableStateOf("")
    /** Why it couldn't listen: a sentence to translate. */
    var failed by mutableStateOf<String?>(null)
    internal var ask: (() -> Unit)? = null
    private var ears: SpeechRecognizer? = null

    fun start() { failed = null; text = ""; if (ContextCompat.checkSelfPermission(context, Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED) begin(true) else ask?.invoke() }
    internal fun allowed(yes: Boolean) { if (yes) begin(true) else failed = "Allow the microphone for Wateen in Settings to talk." }

    private fun begin(here: Boolean) {
        close()
        val local = here && Build.VERSION.SDK_INT >= 31 && SpeechRecognizer.isOnDeviceRecognitionAvailable(context)
        if (!local && !SpeechRecognizer.isRecognitionAvailable(context)) { failed = "Speech recognition isn't available right now."; return }
        try {
            ears = (if (local) SpeechRecognizer.createOnDeviceSpeechRecognizer(context) else SpeechRecognizer.createSpeechRecognizer(context)).also { r ->
                r.setRecognitionListener(object : RecognitionListener {
                    private fun take(b: Bundle?) { b?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull()?.takeIf { it.isNotBlank() }?.let { text = it } }
                    override fun onPartialResults(b: Bundle?) = take(b)
                    override fun onResults(b: Bundle?) { take(b); end() }
                    override fun onError(error: Int) {
                        if (ears !== r) return
                        // The phone's own recogniser may not have this language yet.
                        if (local && error in setOf(SpeechRecognizer.ERROR_LANGUAGE_NOT_SUPPORTED, SpeechRecognizer.ERROR_LANGUAGE_UNAVAILABLE)) return begin(false)
                        if (error == SpeechRecognizer.ERROR_AUDIO) failed = "The microphone couldn't start."
                        else if (error != SpeechRecognizer.ERROR_NO_MATCH && error != SpeechRecognizer.ERROR_SPEECH_TIMEOUT && text.isEmpty()) failed = "Speech recognition isn't available right now."
                        end()
                    }
                    override fun onReadyForSpeech(b: Bundle?) {}
                    override fun onBeginningOfSpeech() {}
                    override fun onRmsChanged(v: Float) {}
                    override fun onBufferReceived(b: ByteArray?) {}
                    override fun onEndOfSpeech() {}
                    override fun onEvent(type: Int, b: Bundle?) {}
                })
                r.startListening(Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                    .putExtra(RecognizerIntent.EXTRA_LANGUAGE, if (arabic) "ar-SA" else "en-US").putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true).putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, true)
                    .putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_COMPLETE_SILENCE_LENGTH_MILLIS, 4000L))
            }
            listening = true
        } catch (e: Exception) { failed = "The microphone couldn't start."; end() }
    }
    private fun close() { ears?.let { ears = null; runCatching { it.destroy() } } }
    private fun end() { close(); listening = false }
    /** Ends it with what was heard so far. */
    fun stop() = end()
}

@Composable
fun rememberDictation(): Dictation {
    val context = LocalContext.current; val arabic = LocalWords.current.arabic
    val d = remember(arabic) { Dictation(context.applicationContext, arabic) }
    if (!LocalStill.current) { val ask = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { d.allowed(it) }; SideEffect { d.ask = { ask.launch(Manifest.permission.RECORD_AUDIO) } } }
    DisposableEffect(d) { onDispose { d.stop() } }
    return d
}
