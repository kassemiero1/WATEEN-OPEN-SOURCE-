package com.wateen.app.profile

import android.content.Context
import android.graphics.Bitmap
import android.graphics.ImageDecoder
import android.net.Uri
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import com.wateen.app.design.*
import java.io.File
import kotlin.math.roundToInt

/** The profile picture (ProfileKit.swift), kept on this phone only: it is never uploaded or sent anywhere. */
class Photo(private val folder: File, private val log: (String) -> Unit = {}) {
    private val file get() = File(folder, "photo.jpg")
    var picture by mutableStateOf<ImageBitmap?>(null); private set

    fun load() { if (picture == null && file.exists()) picture = android.graphics.BitmapFactory.decodeFile(file.path)?.asImageBitmap() }

    /** Cut to a centred square of 600 pixels. */
    fun set(context: Context, uri: Uri): Boolean = try {
        val cut = ImageDecoder.decodeBitmap(ImageDecoder.createSource(context.contentResolver, uri)) { d, info, _ ->
            val k = 600.0 / minOf(info.size.width, info.size.height)
            val w = maxOf(600, (info.size.width * k).roundToInt()); val h = maxOf(600, (info.size.height * k).roundToInt())
            d.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
            d.setTargetSize(w, h); d.crop = android.graphics.Rect((w - 600) / 2, (h - 600) / 2, (w - 600) / 2 + 600, (h - 600) / 2 + 600)
        }
        folder.mkdirs()
        val temp = File(folder, "photo.tmp")
        temp.outputStream().use { check(cut.compress(Bitmap.CompressFormat.JPEG, 85, it)) }
        check(temp.renameTo(file))
        picture = cut.asImageBitmap(); true
    } catch (e: Exception) { log("the photo couldn't be saved: ${e.javaClass.simpleName}"); false }

    fun remove() { file.delete(); picture = null }
}

val LocalPhoto = staticCompositionLocalOf<Photo?> { null }
/** Opens Android's own photo picker, which needs no permission. */
val LocalPickPhoto = staticCompositionLocalOf<() -> Unit> { {} }

/** The photo, or the name's first letter on black. */
@Composable
fun Avatar(name: String, size: Dp, modifier: Modifier = Modifier) = Box(modifier.size(size).clip(CircleShape).background(hex(0x050505)).clearAndSetSemantics {}, Alignment.Center) {
    val p = LocalPhoto.current?.picture
    if (p != null) Image(p, null, Modifier.matchParentSize())
    else W(name.ifEmpty { "و" }.let { it.substring(0, it.offsetByCodePoints(0, 1)) }, size.value * 0.4, FontWeight.SemiBold, always(0xFFFFFF, 0.85f))
}

/** Tap to choose a photo; press and hold to remove it. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun AvatarButton(name: String, size: Dp, modifier: Modifier = Modifier, remove: () -> Unit) {
    val photo = LocalPhoto.current; val pick = LocalPickPhoto.current
    val label = tr("Profile picture") + ", " + tr("Choose a photo")
    Avatar(name, size, modifier.combinedClickable(null, null, onClickLabel = label, onLongClick = if (photo?.picture != null) remove else null, onClick = pick))
}
