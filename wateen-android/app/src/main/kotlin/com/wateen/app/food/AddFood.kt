package com.wateen.app.food

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.ImageDecoder
import android.net.Uri
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import com.wateen.app.ai.LocalAI
import com.wateen.app.ai.aiErrorText
import com.wateen.app.alarm.BarcodeCamera
import com.wateen.app.design.*
import com.wateen.app.home.PendingNote
import com.wateen.app.home.Turning
import com.wateen.app.pages.*
import com.wateen.app.settings.Field
import com.wateen.shared.ai.AIMessage
import com.wateen.shared.ai.MealEstimate
import com.wateen.shared.ai.latinDigits
import com.wateen.shared.intake.*
import com.wateen.shared.time.Moment
import com.wateen.shared.time.rounded
import com.wateen.shared.time.roundedInt
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import kotlin.math.roundToInt
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

// AddFoodSheet.swift: every way of logging a meal, ending in the same review form.

@Composable
fun AddFood(close: () -> Unit, start: Draft? = null, /** When it was eaten, for another meal or day. */ at: Moment? = null, log: (Draft, Boolean) -> Unit) {
    var review by remember { mutableStateOf(start) }
    var way by remember { mutableStateOf<String?>(null) }
    var query by remember { mutableStateOf("") }
    val context = LocalContext.current; val arabic = isArabic; val food = LocalFood.current
    val built = remember { library(context) }
    val connected = LocalAI.current.connected
    val list = rememberLazyListState()
    val saved = food.foods.all.sortedByDescending { it.lastUsed.t }.filter { it.item.matches(query) }
    val found = remember(query) { if (query.isBlank()) null else built.search(query) }
    val r = review
    FixedSheet(close, page = false) { Column(Modifier.fillMaxSize().background(formGround.now).imePadding()) {
        if (r != null) { BackHandler { review = null }; ReviewForm(r, { review = null }, log) } else {
            Box(Modifier.fillMaxWidth().padding(top = 16.dp).height(44.dp).padding(horizontal = 16.dp)) { BarWord("Cancel", tap = close); W(tr("Add food"), 17.0, FontWeight.SemiBold, modifier = Modifier.align(Alignment.Center)) }
            Row(Modifier.padding(horizontal = 16.dp).padding(top = 12.dp, bottom = 8.dp).fillMaxWidth().background(formCell.now, CircleShape).height(44.dp).padding(horizontal = 14.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
                Glyph(Icon.SEARCH, 19.dp, Palette.text, 2.dp); Field(query, "Search foods and drinks, e.g. eggs or بيض", Modifier.weight(1f)) { query = it }
                if (query.isNotEmpty()) Box(Modifier.size(28.dp).tap(tr("Clear")) { query = "" }, Alignment.Center) { Glyph(Icon.CLOSE, 13.dp, Palette.text2, 2.2.dp) }
            }
            LazyColumn(Modifier.weight(1f), list, PaddingValues(start = 16.dp, end = 16.dp, top = 28.dp, bottom = 40.dp)) {
                item("ways") {
                    Column {
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            Way("Scan", Icon.BARCODE, Palette.activity) { way = "scan" }; Way("Describe", Icon.BUBBLE, Palette.ai) { way = "describe" }
                            Way("Photo", Icon.CAMERA, Palette.sleep) { way = "photo" }; Way("Manual", Icon.COMPOSE, Palette.nutrition) { review = Draft((at ?: Moment.now())) }
                        }
                        if (!connected) FormNote("Describe and Photo use your own AI. Connect one in Settings > AI.")
                    }
                }
                foods("My foods", saved.map { it.item }, null, { i -> food.foods.change { all -> all.filter { it.item.id != i.id } } }) { review = Draft.of(it, arabic, (at ?: Moment.now()), savedID = it.id) }
                val note = "Typical portions. Recipes and brands vary, so treat these as estimates."
                if (found == null) for (c in built.categories) foods(c, built.all.filter { it.category == c }, note.takeIf { c == built.categories.last() }) { review = Draft.of(it, arabic, (at ?: Moment.now()), true) }
                else foods("Foods and drinks", found, note) { review = Draft.of(it, arabic, (at ?: Moment.now()), true) }
            }
        }
    } }
    val done: (Draft) -> Unit = { way = null; review = it.copy(date = at ?: it.date) }
    way?.let { FullSheet { FoodWay(it, { way = null }, done) } }
}

@Composable
fun FoodWay(way: String, close: () -> Unit = {}, done: (Draft) -> Unit = {}) {
    val arabic = isArabic
    when (way) {
        "scan" -> ScanFood(close) { done(Draft.of(it, arabic, Moment.now())) }
        "describe" -> DescribeMeal(close, done)
        else -> PhotoMeal(close, done)
    }
}

private fun LazyListScope.foods(title: String, items: List<FoodItem>, note: String?, delete: ((FoodItem) -> Unit)? = null, pick: (FoodItem) -> Unit) {
    if (items.isEmpty()) return
    item("head $title") { Box(Modifier.padding(top = 22.dp)) { FormHeader(title) } }
    itemsIndexed(items, { _, f -> "$title ${f.id}" }) { i, f ->
        val shape = RoundedCornerShape(topStart = if (i == 0) 26.dp else 0.dp, topEnd = if (i == 0) 26.dp else 0.dp, bottomStart = if (i == items.lastIndex) 26.dp else 0.dp, bottomEnd = if (i == items.lastIndex) 26.dp else 0.dp)
        Box(Modifier.clip(shape).background(formCell.now)) {
            if (delete != null) SwipeAway({ delete(f) }) { Box(Modifier.background(formCell.now)) { FoodRow(f) { pick(f) } } } else FoodRow(f) { pick(f) }
            if (i > 0) Rule(Modifier.padding(horizontal = 16.dp))
        }
    }
    if (note != null) item("note $title") { FormNote(note) }
}

@Composable
private fun RowScope.Way(title: String, icon: Icon, color: Tone, tap: () -> Unit) = Column(Modifier.weight(1f).tap(onClick = tap).background(formCell.now, RoundedCornerShape(16.dp)).heightIn(min = 72.dp), Arrangement.spacedBy(6.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) {
    Glyph(icon, 24.dp, color, 1.9.dp); W(tr(title), 12.0, FontWeight.SemiBold, lines = 1, shrinkTo = 0.7)
}

@Composable
private fun FoodRow(f: FoodItem, tap: () -> Unit) = Row(Modifier.fillMaxWidth().tap(onClick = tap).semantics(mergeDescendants = true) {}.heightIn(min = 62.dp).padding(horizontal = 16.dp, vertical = 11.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
    Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) {
        val ar = f.arabicName
        if (isArabic && ar != null) W(ar, 15.0, FontWeight.SemiBold)
        else FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) { W(f.name, 15.0, FontWeight.SemiBold); if (ar != null) W(ar, 15.0, color = Palette.text2) }
        W(listOfNotNull(f.brand, servingText(f.serving, f.arabicServing, LocalWords.current)).joinToString(" · "), 12.0, color = Palette.text2)
    }
    W(grouped(f.kcal), 15.0, FontWeight.Bold, lines = 1); W(tr("kcal"), 12.0, color = Palette.text3, lines = 1)
}

/** What will be logged, to check and correct. */
@Composable
fun ColumnScope.ReviewForm(start: Draft, back: () -> Unit, log: (Draft, Boolean) -> Unit) {
    var d by remember { mutableStateOf(start) }
    var save by remember { mutableStateOf(start.barcode != null && start.savedID == null) }
    val fine = MealValues.valid(d.kcal, d.protein, d.carbs, d.fat)
    FormBody(if (d.estimate) "Check the estimate" else "Log food", back, "Cancel", true, "Log", d.kcal > 0 && fine, false, 22.dp, {}, { log(d, save) }) {
        val unit = d.per100Unit
        FormSection(null, if (!fine && d.kcal != 0.0) MealValues.HINT else d.note ?: if (d.estimate) "Estimate. Adjust the numbers if you know better." else null, false,
            { FormText(d.name, "What did you eat?") { d = d.copy(name = it) } },
            if (d.base == null) null else if (unit != null) ({
                val g = (d.servings * 100).rounded()
                FormStep("Amount", if (unit == "ml") tr("%lld ml", g.toInt()) else tr("%lld g", g.toInt()), if (g > 10) ({ d = d.scaled((g - 10) / 100) }) else null, if (g < 2000) ({ d = d.scaled((g + 10) / 100) }) else null)
            }) else ({ FormStep("Servings", numberText(d.servings) + " × " + servingText(d.serving, d.arabicServing, LocalWords.current), if (d.servings > 0.5) ({ d = d.scaled(d.servings - 0.5) }) else null, if (d.servings < 10) ({ d = d.scaled(d.servings + 0.5) }) else null) }),
            { FormNumber("Calories", d.kcal, "kcal") { d = d.copy(kcal = it ?: 0.0) } },
            d.caffeine?.takeIf { it > 0 }?.let { mg -> { FormValue("Caffeine", tr("%lld mg", mg.roundedInt())) } })
        FormSection("Macros", null, false, { FormNumber("Protein", d.protein, "g") { d = d.copy(protein = it) } }, { FormNumber("Carbs", d.carbs, "g") { d = d.copy(carbs = it) } }, { FormNumber("Fat", d.fat, "g") { d = d.copy(fat = it) } })
        FormSection(null, null, false, { FormDate("Time", d.date) { d = d.copy(date = it) } }, if (d.savedID == null) ({ FormSwitch("Save to My foods", save) { save = it } }) else null)
    }
}

/** Reads what Open Food Facts knows of a barcode; null when it doesn't have it. Only the number is sent. */
private suspend fun lookUp(url: String, code: String): FoodItem? = withContext(Dispatchers.IO) {
    val c = URL(url).openConnection() as HttpURLConnection
    try {
        c.connectTimeout = 15_000; c.readTimeout = 20_000; c.setRequestProperty("User-Agent", "Wateen/0.1 (personal Android app)")
        val answer = c.responseCode
        if (answer >= 500 || answer == 429) throw IOException("$answer")
        OpenFoodFacts.parse((if (answer in 200..299) c.inputStream else c.errorStream)?.use { it.bufferedReader().readText() } ?: "", code)
    } finally { c.disconnect() }
}

@Composable
private fun PlainSheet(title: String, close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = FixedSheet(close) {
    Box(Modifier.fillMaxWidth().padding(top = 16.dp).height(44.dp).padding(horizontal = 16.dp)) { BarWord("Cancel", tap = close); W(tr(title), 17.0, FontWeight.SemiBold, modifier = Modifier.align(Alignment.Center), lines = 1) }
    Column(Modifier.weight(1f).imePadding().verticalScroll(rememberScrollState()).padding(16.dp), Arrangement.spacedBy(16.dp), Alignment.CenterHorizontally, content)
}

@Composable
private fun Boxed(text: String, hint: String, modifier: Modifier = Modifier, keyboard: KeyboardType = KeyboardType.Text, change: (String) -> Unit) =
    Box(modifier.background(Palette.raised.now, RoundedCornerShape(12.dp)).heightIn(min = 44.dp).padding(horizontal = 10.dp), Alignment.CenterStart) { Field(text, hint, Modifier.fillMaxWidth(), keyboard = keyboard, change = change) }

@Composable
private fun ScanFood(close: () -> Unit, found: (FoodItem) -> Unit) = PlainSheet("Scan a barcode", close) {
    val context = LocalContext.current; val scope = rememberCoroutineScope(); val feel = LocalHapticFeedback.current
    var ready by remember { mutableStateOf(ContextCompat.checkSelfPermission(context, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) }
    var asked by remember { mutableStateOf(ready) }
    var broken by remember { mutableStateOf(false) }
    if (!LocalStill.current) {
        val ask = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { ready = it; asked = true }
        LaunchedEffect(Unit) { if (!ready) ask.launch(Manifest.permission.CAMERA) }
    } else asked = true
    var code by remember { mutableStateOf("") }
    var looking by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf<String?>(null) }
    var missing by remember { mutableStateOf<String?>(null) }
    var last by remember { mutableStateOf("") }
    fun look() {
        val digits = latinDigits(code)
        val url = OpenFoodFacts.productURL(digits)
        if (url == null) { message = "That doesn't look like a barcode."; return }
        looking = true; message = null; missing = null
        scope.launch {
            try { lookUp(url, digits)?.let(found) ?: run { message = "Not in Open Food Facts yet. Enter it by hand and save it to My foods so the next scan finds it."; missing = digits } }
            catch (e: IOException) { message = "Couldn't reach Open Food Facts. Check the Wi-Fi." }
            finally { looking = false }
        }
    }
    if (ready && !broken) BarcodeCamera(340.dp, { broken = true }) { c -> if (!looking && c != last) { last = c; code = c; feel.performHapticFeedback(HapticFeedbackType.Confirm); look() } }
    else if (asked) PendingNote(tr("The camera scanner isn't available here. Type the number under the barcode instead."))
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) { Boxed(code, "Barcode number", Modifier.weight(1f), KeyboardType.Number) { code = it }; SecondaryButton("Look up", code.length >= 6 && !looking, ::look) }
    if (looking) Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) { Turning { Glyph(Icon.SYNC, 18.dp) }; W(tr("Looking up %@…", code), 15.0, color = Palette.text2) }
    message?.let { W(tr(it), 13.0, color = Palette.text2, align = TextAlign.Center) }
    missing?.let { m -> SecondaryButton("Enter it by hand") { found(FoodItem("", null, "1 serving", 0.0, 0.0, 0.0, 0.0, m)) } }
}

private const val IN_ARABIC = "\nWrite \"name\" and \"note\" in simple Modern Standard Arabic (e.g. \"كبسة دجاج ولبن\", \"افترضت طبقًا متوسطًا\"), not dialect."

/** Asks the connected AI about a meal. [failed] gets the reason, in words. */
@Composable
private fun estimator(done: (Draft) -> Unit, failed: (String?) -> Unit): Pair<Boolean, (AIMessage) -> Unit> {
    val ai = LocalAI.current; val words = LocalWords.current; val scope = rememberCoroutineScope()
    var busy by remember { mutableStateOf(false) }
    return busy to { m ->
        if (!busy) { busy = true; failed(null); scope.launch {
            try { MealEstimate.parse(latinDigits(ai.ask(MealEstimate.INSTRUCTIONS + if (words.arabic) IN_ARABIC else "", listOf(m), 8000, "low")))?.let { done(Draft.of(it, Moment.now())) } ?: failed(words.tr("The AI's answer wasn't readable. Try again.")) }
            catch (e: CancellationException) { throw e } catch (e: Exception) { failed(aiErrorText(e, words)) } finally { busy = false }
        } }
    }
}

@Composable
private fun DescribeMeal(close: () -> Unit, done: (Draft) -> Unit) {
    var text by remember { mutableStateOf("") }
    var error by remember { mutableStateOf<String?>(null) }
    val (busy, ask) = estimator(done) { error = it }
    FormSheet("Describe your meal", close, action = "Estimate", enabled = text.isNotBlank(), share = 0.6f, busy = busy, onAction = { ask(AIMessage(true, text)) }) {
        Column {
            Box(Modifier.fillMaxWidth().background(formCell.now, RoundedCornerShape(26.dp)).heightIn(min = 96.dp).padding(16.dp)) { Field(text, "e.g. a plate of chicken kabsa and a laban, or نص دجاج مع رز", Modifier.fillMaxWidth(), lines = 6) { text = it } }
            W(error ?: tr("Your AI estimates calories and macros. English or Arabic both work."), 13.0, color = if (error == null) Palette.text2 else Palette.alert, modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 8.dp))
        }
    }
}

/** Longest side 1024, the right way up. Kept in memory only. */
fun smallPicture(context: Context, uri: Uri, longest: Int = 1024): Bitmap? = runCatching {
    ImageDecoder.decodeBitmap(ImageDecoder.createSource(context.contentResolver, uri)) { d, info, _ ->
        val k = minOf(1f, longest.toFloat() / maxOf(info.size.width, info.size.height))
        d.allocator = ImageDecoder.ALLOCATOR_SOFTWARE; d.setTargetSize(maxOf(1, (info.size.width * k).roundToInt()), maxOf(1, (info.size.height * k).roundToInt()))
    }
}.getOrNull()
fun Bitmap.jpeg(quality: Int = 70): ByteArray = ByteArrayOutputStream().also { compress(Bitmap.CompressFormat.JPEG, quality, it) }.toByteArray()

/** Take a photo or pick one: the two actions. A taken photo is deleted from the phone once read. */
@Composable
fun rememberPictures(longest: Int = 1024, picked: (Bitmap) -> Unit): Pair<() -> Unit, () -> Unit> {
    if (LocalStill.current) return ({}) to ({})
    val context = LocalContext.current; val scope = rememberCoroutineScope()
    val file = remember { File(File(context.cacheDir, "shared").apply { mkdirs() }, "camera.jpg") }
    val uri = remember { FileProvider.getUriForFile(context, "${context.packageName}.files", file) }
    fun read(from: Uri, then: () -> Unit = {}) { scope.launch { withContext(Dispatchers.IO) { smallPicture(context, from, longest).also { then() } }?.let(picked) } }
    val take = rememberLauncherForActivityResult(ActivityResultContracts.TakePicture()) { ok -> if (ok) read(uri) { file.delete() } else file.delete() }
    val allow = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { if (it) runCatching { take.launch(uri) } }
    val pick = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { it?.let { u -> read(u) } }
    return { allow.launch(Manifest.permission.CAMERA) } to { pick.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)) }
}

@Composable
private fun PhotoMeal(close: () -> Unit, done: (Draft) -> Unit) = PlainSheet("Photo of your meal", close) {
    var image by remember { mutableStateOf<Bitmap?>(null) }
    var extra by remember { mutableStateOf("") }
    var error by remember { mutableStateOf<String?>(null) }
    val (busy, ask) = estimator(done) { error = it }
    val (take, pick) = rememberPictures { image = it }
    Box(Modifier.fillMaxWidth().height(260.dp).clip(RoundedCornerShape(12.dp)).background(Palette.raised.now), Alignment.Center) {
        image?.let { Image(it.asImageBitmap(), null, Modifier.fillMaxSize(), contentScale = ContentScale.Crop) } ?: Box(Modifier.size(56.dp).border(3.dp, Palette.text3.now, CircleShape), Alignment.Center) { Glyph(Icon.FORK, 32.dp, Palette.text3, 2.2.dp) }
    }
    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        for ((title, icon, act) in listOf(Triple("Camera", Icon.CAMERA, take), Triple("Library", Icon.PICTURE, pick)))
            Row(Modifier.weight(1f).heightIn(min = 48.dp).tap(onClick = act).border(1.5.dp, Palette.text.now.copy(alpha = 0.7f), CircleShape).padding(horizontal = 14.dp), Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) { Glyph(icon, 17.dp, Palette.text, 1.8.dp); Caps(tr(title), 13.0, lines = 1, shrinkTo = 0.8) }
    }
    Boxed(extra, "Anything to add? e.g. half portion, no rice", Modifier.fillMaxWidth()) { extra = it }
    val on = image != null && !busy
    Row(Modifier.fillMaxWidth().alpha(if (on) 1f else 0.4f).heightIn(min = 52.dp).tap(enabled = on) { image?.let { ask(AIMessage(true, "Estimate this meal." + if (extra.isEmpty()) "" else " Note from me: $extra", it.jpeg())) } }.background(Palette.ink.now, CircleShape), Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) {
        if (busy) Turning { Glyph(Icon.SYNC, 18.dp, Palette.onInk) }; Caps(tr(if (busy) "Estimating…" else "Estimate"), 14.0, Palette.onInk)
    }
    error?.let { W(it, 13.0, color = Palette.alert) }
    W(tr("The photo goes to your AI provider for this estimate and isn't stored by Wateen."), 12.0, color = Palette.text3, align = TextAlign.Center)
}
