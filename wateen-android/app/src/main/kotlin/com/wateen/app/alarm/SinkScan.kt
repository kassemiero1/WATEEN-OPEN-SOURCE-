package com.wateen.app.alarm

import android.Manifest
import android.content.pm.PackageManager
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageProxy
import androidx.camera.core.Preview
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.content.ContextCompat
import androidx.lifecycle.compose.LocalLifecycleOwner
import com.google.zxing.BinaryBitmap
import com.google.zxing.DecodeHintType
import com.google.zxing.MultiFormatReader
import com.google.zxing.NotFoundException
import com.google.zxing.PlanarYUVLuminanceSource
import com.google.zxing.common.HybridBinarizer
import com.wateen.app.design.*
import com.wateen.app.home.PendingNote
import com.wateen.app.pages.FixedSheet
import java.util.concurrent.Executors

/** Scans the thing kept by the sink; [expected] null is choosing it for the first time (SinkScanSheet). */
@Composable
fun SinkScan(expected: String?, close: () -> Unit, code: (String) -> Unit) = FixedSheet(close) {
    val context = LocalContext.current
    fun allowed() = ContextCompat.checkSelfPermission(context, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED
    var ready by remember { mutableStateOf(allowed()) }
    var asked by remember { mutableStateOf(ready) }
    var broken by remember { mutableStateOf(false) }
    var wrong by remember { mutableStateOf(false) }
    if (!LocalStill.current) {
        val ask = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { ready = it; asked = true }
        LaunchedEffect(Unit) { if (!ready) ask.launch(Manifest.permission.CAMERA) }
    } else asked = true
    Column(Modifier.fillMaxSize().padding(16.dp), Arrangement.spacedBy(16.dp), Alignment.CenterHorizontally) {
        Box(Modifier.fillMaxWidth().heightIn(min = 44.dp)) {
            Box(Modifier.align(Alignment.CenterStart).height(44.dp).tap(onClick = close).border(0.5.dp, Palette.text.now.copy(alpha = 0.12f), CircleShape).padding(horizontal = 16.dp), Alignment.Center) { W(tr("Cancel"), 17.0, color = Palette.brand, lines = 1) }
            W(tr(if (expected == null) "Pick your sink item" else "Wash your face"), 17.0, FontWeight.SemiBold, modifier = Modifier.align(Alignment.Center))
        }
        if (ready && !broken) BarcodeCamera(420.dp, { broken = true }) { c -> if (expected == null || c == expected) code(c) else wrong = true }
        else if (asked) PendingNote(tr("The camera isn't available. Allow it for Wateen in Settings, or do the breathing instead."))
        W(tr(if (wrong) "That's a different barcode. Scan the one you picked." else if (expected == null) "Scan the barcode on something you keep by the sink, like your toothpaste or face wash. Leave it there."
            else "Wash your face, then scan the barcode you keep by the sink."), 15.0, color = Palette.text2, align = TextAlign.Center)
    }
}

@Composable
fun BarcodeCamera(tall: androidx.compose.ui.unit.Dp, broken: () -> Unit, code: (String) -> Unit) {
    val context = LocalContext.current
    val owner = LocalLifecycleOwner.current
    val view = remember { PreviewView(context) }
    val found by rememberUpdatedState(code)
    DisposableEffect(owner) {
        val worker = Executors.newSingleThreadExecutor()
        val main = ContextCompat.getMainExecutor(context)
        val coming = ProcessCameraProvider.getInstance(context)
        var gone = false; var provider: ProcessCameraProvider? = null
        coming.addListener({
            if (gone) return@addListener
            try {
                val preview = Preview.Builder().build().apply { surfaceProvider = view.surfaceProvider }
                val look = ImageAnalysis.Builder().setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST).build()
                look.setAnalyzer(worker) { image -> image.use { read(it) }?.let { c -> main.execute { if (!gone) found(c) } } }
                provider = coming.get().apply { unbindAll(); bindToLifecycle(owner, CameraSelector.DEFAULT_BACK_CAMERA, preview, look) }
            } catch (e: Exception) { broken() }
        }, main)
        onDispose { gone = true; provider?.unbindAll(); worker.shutdown() }
    }
    AndroidView({ view }, Modifier.fillMaxWidth().height(tall).clip(RoundedCornerShape(12.dp)))
}

private fun read(image: ImageProxy): String? {
    val plane = image.planes[0]
    val bytes = ByteArray(plane.buffer.remaining()).also(plane.buffer::get)
    return barcode(bytes, plane.rowStride, image.width, image.height)
}

private val reader = MultiFormatReader().apply { setHints(mapOf(DecodeHintType.TRY_HARDER to true)) }

/** The barcode in a grey picture, held either way up. Read on the phone; nothing is kept but the code you pick. */
fun barcode(light: ByteArray, stride: Int, width: Int, height: Int): String? {
    fun of(b: ByteArray, s: Int, w: Int, h: Int) = try { reader.decodeWithState(BinaryBitmap(HybridBinarizer(PlanarYUVLuminanceSource(b, s, h, 0, 0, w, h, false)))).text } catch (e: NotFoundException) { null } finally { reader.reset() }
    of(light, stride, width, height)?.let { return it }
    val turned = ByteArray(width * height)
    for (y in 0 until height) for (x in 0 until width) turned[x * height + (height - 1 - y)] = light[y * stride + x]
    return of(turned, height, height, width)
}
