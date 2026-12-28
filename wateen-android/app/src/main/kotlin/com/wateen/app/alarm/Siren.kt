package com.wateen.app.alarm

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import kotlin.math.PI
import kotlin.math.min
import kotlin.math.sin

/** Wateen's own alarm sound and the phone's vibration (WakeSiren). It plays as an alarm, so also on Silent. */
class Siren(private val context: Context) {
    private var track: AudioTrack? = null
    private val shaker get() = context.getSystemService(Vibrator::class.java)

    fun start() {
        if (track != null) return
        val sound = sound()
        track = runCatching {
            AudioTrack.Builder()
                .setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build())
                .setAudioFormat(AudioFormat.Builder().setEncoding(AudioFormat.ENCODING_PCM_16BIT).setSampleRate(RATE).setChannelMask(AudioFormat.CHANNEL_OUT_MONO).build())
                .setTransferMode(AudioTrack.MODE_STATIC).setBufferSizeInBytes(sound.size * 2).build()
                .apply { write(sound, 0, sound.size); setLoopPoints(0, sound.size, -1); play() }
        }.getOrNull()
        val beat = VibrationEffect.createWaveform(longArrayOf(0, 700, 300), 0)
        if (android.os.Build.VERSION.SDK_INT >= 33) shaker.vibrate(beat, VibrationAttributes.createForUsage(VibrationAttributes.USAGE_ALARM))
        else @Suppress("DEPRECATION") shaker.vibrate(beat, AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).build())
    }

    /** Quieter while a breath is under way, so you can follow it. */
    fun soften(on: Boolean) { track?.setVolume(if (on) 0.15f else 1f) }

    fun stop() {
        shaker.cancel()
        track?.run { runCatching { stop() }; release() }
        track = null
    }

    companion object {
        const val RATE = 44_100
        /** Four sharp beeps and a short gap, one second long, made here (no sound file to license). */
        fun sound(): ShortArray {
            val beep = 0.12; val gap = 0.06
            return ShortArray(RATE) { i ->
                val t = i.toDouble() / RATE
                val n = (t / (beep + gap)).toInt(); val into = t - n * (beep + gap)
                if (n >= 4 || into >= beep) return@ShortArray 0
                val hz = if (n % 2 == 0) 2100.0 else 2700.0
                val edge = min(1.0, min(into, beep - into) / 0.004)   // no clicks
                ((1.8 * sin(2 * PI * hz * t)).coerceIn(-1.0, 1.0) * edge * 32_000).toInt().toShort()
            }
        }
    }
}
