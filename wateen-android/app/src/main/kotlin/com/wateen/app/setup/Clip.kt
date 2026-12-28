package com.wateen.app.setup

import android.graphics.BitmapFactory
import android.graphics.SurfaceTexture
import android.media.MediaPlayer
import android.view.Surface
import android.view.TextureView
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.compose.LifecycleStartEffect
import com.wateen.app.design.LocalDark
import com.wateen.app.design.LocalStill
import java.io.IOException

/** A looping, silent clip from the iPhone app's files. Its first frame shows until it plays, when it can't, and when motion is off. */
@Composable
internal fun Clip(film: String, moves: Boolean, modifier: Modifier) = Box(modifier) {
    val name = film + if (LocalDark.current) "-dark" else "-light"
    val assets = LocalContext.current.assets
    // The clips aren't in the public copy, so the drawn band stands in.
    val (picture, own) = remember(name) {
        try { assets.open("pairing/$name.jpg").use(BitmapFactory::decodeStream).asImageBitmap() to true }
        catch (_: IOException) { assets.open("band.png").use(BitmapFactory::decodeStream).asImageBitmap() to false }
    }
    Image(picture, null, Modifier.fillMaxSize(), contentScale = if (own) ContentScale.Crop else ContentScale.Fit)
    if (!own) return@Box
    if (moves && !LocalStill.current) {
        val player = remember(name) { Player() }
        androidx.compose.runtime.key(name) { AndroidView({ context ->
            TextureView(context).apply {
                isOpaque = false
                surfaceTextureListener = object : TextureView.SurfaceTextureListener {
                    override fun onSurfaceTextureAvailable(t: SurfaceTexture, w: Int, h: Int) = player.open(Surface(t)) {
                        assets.openFd("pairing/$name.mp4").use { setDataSource(it.fileDescriptor, it.startOffset, it.length) }
                    }
                    override fun onSurfaceTextureSizeChanged(t: SurfaceTexture, w: Int, h: Int) {}
                    override fun onSurfaceTextureDestroyed(t: SurfaceTexture): Boolean { player.close(); return true }
                    override fun onSurfaceTextureUpdated(t: SurfaceTexture) {}
                }
            }
        }, Modifier.fillMaxSize()) }
        LifecycleStartEffect(player) { player.play(true); onStopOrDispose { player.play(false) } }
    }
}

private class Player {
    private var media: MediaPlayer? = null
    private var surface: Surface? = null
    private var ready = false
    private var wanted = true

    fun open(on: Surface, source: MediaPlayer.() -> Unit) {
        close()
        surface = on
        media = MediaPlayer().apply {
            isLooping = true
            setVolume(0f, 0f)
            setSurface(on)
            setOnPreparedListener { ready = true; if (wanted) start() }
            // The still picture stays.
            setOnErrorListener { _, _, _ -> ready = false; true }
            try { source(); prepareAsync() } catch (_: IOException) {} catch (_: IllegalStateException) {}
        }
    }
    fun play(on: Boolean) { wanted = on; if (ready) media?.let { if (on) it.start() else it.pause() } }
    fun close() { ready = false; media?.release(); media = null; surface?.release(); surface = null }
}
