package com.wateen.app.ai

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.wateen.app.design.*
import com.wateen.app.home.Turning
import com.wateen.app.pages.*
import com.wateen.shared.ai.AIConfig
import com.wateen.shared.ai.AIModelInfo
import com.wateen.shared.ai.AIProvider
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

// Connect your own AI (AIConnectPanel.swift): pick a provider, paste a key, pick a model, then one tiny request tests it.

@Composable
fun AISettingsPage() = InnerPage("AI") {
    Column(Modifier.padding(top = 8.dp), Arrangement.spacedBy(22.dp)) {
        W(tr("Bring your own AI. Wateen works with Claude, ChatGPT, Gemini, or any OpenAI-compatible service."), 13.0, FontWeight.SemiBold, Palette.text2)
        Card { AIConnect() }
    }
}

private const val OPEN_ROUTER = "https://openrouter.ai/api/v1"

/** What the test said: the key of a sentence, or null when it worked. */
private class Tested(val wrong: String?)

/** The panel in Settings and in setup, which has its own look. */
@Composable
internal fun AIConnect(setup: Boolean = false, picked: (AIProvider) -> Unit = {}) = Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(16.dp)) {
    val ai = LocalAI.current; val words = LocalWords.current; val focus = LocalFocusManager.current; val web = LocalUriHandler.current; val scope = rememberCoroutineScope()
    var provider by rememberSaveable { mutableStateOf(ai.provider) }
    // Never kept in the page's saved state: that is written to the phone unsealed.
    var key by remember { mutableStateOf("") }
    LaunchedEffect(provider) { val k = withContext(Dispatchers.IO) { ai.key(provider) }; if (key.isEmpty()) key = k }
    var model by rememberSaveable { mutableStateOf(ai.model(ai.provider)) }
    var address by rememberSaveable { mutableStateOf(ai.baseURL) }
    var testing by remember { mutableStateOf(false) }; var tested by remember { mutableStateOf<Tested?>(null) }
    var reveal by remember { mutableStateOf(false) }; var browsing by remember { mutableStateOf(false) }
    fun pick(p: AIProvider) { if (p == provider) return; provider = p; picked(p); key = ""; model = ai.model(p); tested = null }
    fun test() {
        focus.clearFocus()
        if (provider == AIProvider.COMPATIBLE && address.isBlank()) address = OPEN_ROUTER
        // Say what's missing instead of doing nothing.
        if (key.isBlank()) { tested = Tested("Paste your API key first."); return }
        if (model.isBlank()) { tested = Tested(if (provider == AIProvider.COMPATIBLE) "Type a model name. On OpenRouter it looks like openai/gpt-4o-mini (copy it from the model's page)." else "Choose a model."); return }
        tested = null; testing = true
        val c = AIConfig(provider, key.trim(), model.trim(), address)
        scope.launch {
            try { AIClient.test(c); tested = Tested(if (withContext(Dispatchers.IO) { ai.connect(c) }) null else "Your key couldn't be saved on this phone. Try again.") }
            catch (e: kotlinx.coroutines.CancellationException) { throw e } catch (e: Exception) { tested = Tested(aiErrorText(e, words)) } finally { testing = false }
        }
    }

    if (setup) Column(verticalArrangement = Arrangement.spacedBy(11.dp)) {
        Caps(tr("Provider"), 12.0)
        com.wateen.app.setup.SetupChoices(AIProvider.entries, provider, title = { tr(it.title) }, pick = ::pick)
    } else Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        for (p in AIProvider.entries) { val on = p == provider; val name = tr(p.title) + ", " + tr(p.company); val tone = if (on) Palette.onInk else Palette.text
            Column(Modifier.weight(1f).heightIn(min = 64.dp).semantics(mergeDescendants = true) { selected = on; contentDescription = name }.tap { pick(p) }.background(if (on) Palette.ink.now else Palette.raised.now, RoundedCornerShape(14.dp)), Arrangement.spacedBy(4.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) {
                Glyph(when (p) { AIProvider.ANTHROPIC -> Icon.SPARKLE; AIProvider.OPENAI -> Icon.BUBBLES; AIProvider.GEMINI -> Icon.DIAMOND; else -> Icon.SERVER }, 24.dp, tone, 2.dp)
                W(tr(p.title), 12.0, FontWeight.SemiBold, tone, lines = 1, shrinkTo = 0.8)
            }
        }
    }
    @Composable fun field(label: String, content: @Composable RowScope.() -> Unit) = Column(verticalArrangement = Arrangement.spacedBy(if (setup) 9.dp else 4.dp)) {
        if (setup) Caps(tr(label), 12.0) else Caps(tr(label), 11.0, Palette.text2)
        LeftToRight { Row(Modifier.fillMaxWidth().background(if (setup) com.wateen.app.setup.well.now else Palette.raised.now, RoundedCornerShape(12.dp)).heightIn(min = 44.dp).padding(horizontal = 10.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically, content) }
    }
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        if (provider == AIProvider.COMPATIBLE) field("Address") { Code(address, OPEN_ROUTER, Modifier.weight(1f), mono = false) { address = it } }
        field("API key") {
            Code(key, tr(provider.keyHint), Modifier.weight(1f), hidden = !reveal) { key = it }
            Box(Modifier.size(36.dp, 44.dp).tap(tr(if (reveal) "Hide key" else "Show key")) { reveal = !reveal }, Alignment.Center) { Glyph(if (reveal) Icon.EYE_OFF else Icon.EYE, 21.dp, Palette.text2, 1.7.dp) }
        }
        field("Model") {
            Code(model, tr(if (provider == AIProvider.COMPATIBLE) "e.g. openai/gpt-4o-mini" else "model name"), Modifier.weight(1f)) { model = it }
            if (provider.models.isNotEmpty()) { var menu by remember { mutableStateOf(false) }
                Box(Modifier.size(36.dp, 44.dp).tap(tr("Choose a model")) { menu = true }, Alignment.Center) { Glyph(Icon.UP_DOWN, 19.dp, Palette.text2, 1.9.dp); if (menu) DropMenu({ menu = false }, provider.models.map { m -> Line(m) { model = m } }) }
            }
        }
    }
    @Composable fun link(icon: Icon, title: String, tap: () -> Unit) = Row(Modifier.tap(onClick = tap), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) { Glyph(icon, 17.dp, Palette.brand, 1.8.dp); W(title, 13.0, FontWeight.SemiBold, Palette.brand) }
    if (provider == AIProvider.COMPATIBLE) link(Icon.BOOKMARK_LIST, tr("Browse models")) { browsing = true }
    provider.keyURL?.let { url -> link(Icon.OPEN_OUT, tr("Get an API key from %@", provider.company)) { runCatching { web.openUri(url) } } }
    val label = if (testing) "Testing…" else if (ai.connected && tested == null) "Test again" else "Test and connect"
    if (setup) com.wateen.app.setup.SetupButton(label, Modifier.fillMaxWidth(), filled = false, enabled = !testing, height = 46.dp, onClick = ::test)
    else Row(Modifier.fillMaxWidth().heightIn(min = 52.dp).tap(enabled = !testing, onClick = ::test).background(Palette.ink.now.copy(alpha = if (testing) 0.4f else 1f), CircleShape), Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) {
        if (testing) Turning { Glyph(Icon.SYNC, 18.dp, Palette.onInk) }; Caps(tr(label), 14.0, Palette.onInk)
    }
    @Composable fun said(icon: Icon, text: String, tone: Tone) = Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) { Glyph(icon, 17.dp, tone, 2.dp); W(text, 13.0, FontWeight.SemiBold, tone) }
    tested.let { r ->
        if (r?.wrong != null) said(Icon.WARNING, tr(r.wrong), Palette.alert)
        else if (r != null) said(Icon.CHECK, tr("Connected to %@. Coach and AI meal logging are on.", tr(provider.title)), Palette.recoveryHigh)
        else if (ai.connected) said(Icon.CHECK, tr("Connected to %@ · %@", tr(ai.provider.title), ai.model(ai.provider)), Palette.recoveryHigh)
    }
    if (ai.connected) W(tr("Unlink"), 13.0, FontWeight.SemiBold, Palette.alert, Modifier.tap { if (provider == ai.provider) key = ""; ai.unlink(); tested = null })
    if (!setup) W(aiPrivacy(provider), 12.0, color = Palette.text3)
    if (browsing) FullSheet { ModelBrowser(address.ifBlank { OPEN_ROUTER }, key.trim(), { browsing = false }) { m -> model = m; if (address.isBlank()) address = OPEN_ROUTER; tested = null; browsing = false } }
}

@Composable
fun aiPrivacy(p: AIProvider) = tr("Your key is stored in this iPhone's Keychain and only sent to %@. Coach sends your logged numbers with each question; you pay the provider for what you use.", if (p == AIProvider.COMPATIBLE) tr("the address above") else p.company)

/** A field for keys and model names: no corrections, left to right. */
@Composable
private fun Code(text: String, hint: String, modifier: Modifier, hidden: Boolean = false, mono: Boolean = true, change: (String) -> Unit) = BasicTextField(text, change, modifier.semantics { contentDescription = hint }, singleLine = true,
    textStyle = TextStyle(Palette.text.now, 17.sp, fontFamily = if (mono) FontFamily.Monospace else LocalFonts.current.text, textDirection = TextDirection.Ltr), cursorBrush = SolidColor(Palette.brand.now), visualTransformation = if (hidden) PasswordVisualTransformation() else VisualTransformation.None,
    keyboardOptions = KeyboardOptions(KeyboardCapitalization.None, autoCorrectEnabled = false, keyboardType = if (hidden) KeyboardType.Password else KeyboardType.Uri)) { field -> Box { if (text.isEmpty()) W(hint, 17.0, color = Palette.text3, lines = 1); field() } }

/** The models at an address, to search. */
@Composable
private fun ModelBrowser(address: String, key: String, close: () -> Unit, pick: (String) -> Unit) {
    val words = LocalWords.current
    var models by remember { mutableStateOf<List<AIModelInfo>?>(null) }; var wrong by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(Unit) { try { models = AIClient.models(address, key).also { if (it.isEmpty()) wrong = words.tr("That address didn't return a model list.") } } catch (e: kotlinx.coroutines.CancellationException) { throw e } catch (e: Exception) { wrong = aiErrorText(e, words) } }
    ModelList(models, wrong, close, pick)
}

private const val AT_ONCE = 60
@Composable
fun ModelList(models: List<AIModelInfo>?, wrong: String?, close: () -> Unit, pick: (String) -> Unit) {
    var search by remember { mutableStateOf("") }; var free by remember { mutableStateOf(true) }; var photos by remember { mutableStateOf(true) }
    var room by remember(search, free, photos) { mutableIntStateOf(AT_ONCE) }
    // Those that write Arabic well first, otherwise the provider's order.
    val shown = remember(models, search, free, photos) { models.orEmpty().filter { (!free || it.free) && (!photos || it.images) && (search.isEmpty() || it.name.contains(search, true) || it.id.contains(search, true)) }.sortedByDescending { it.goodAtArabic } }
    FormSheet("Models", close, leave = "Close", below = {
        Row(Modifier.fillMaxWidth().padding(16.dp).background(Palette.text.now.copy(alpha = 0.08f), CircleShape).heightIn(min = 44.dp).padding(horizontal = 14.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) { Glyph(Icon.SEARCH, 18.dp, Palette.text2, 1.9.dp); com.wateen.app.settings.Field(search, "Search models", Modifier.weight(1f)) { search = it } }
    }) {
        FormSection(null, null, false, { FormSwitch("Free only", free) { free = it } }, { FormSwitch("Reads photos (for meal logging)", photos) { photos = it } })
        val rows = buildList<@Composable () -> Unit> {
            if (wrong != null) add { FormRow { W(wrong, 17.0, color = Palette.alert) } }
            else if (models == null) add { FormRow { Turning { Glyph(Icon.SYNC, 18.dp, Palette.text2) }; W(tr("Loading models…"), 17.0, color = Palette.text2) } }
            else if (shown.isEmpty()) add { FormRow { W(tr("No models match."), 17.0, color = Palette.text2) } }
            for (m in shown.take(room)) add { Column(Modifier.fillMaxWidth().tap { pick(m.id) }.padding(horizontal = 16.dp, vertical = 10.dp), Arrangement.spacedBy(2.dp)) {
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) { W(m.name, 15.0, FontWeight.SemiBold); if (m.goodAtArabic) Box(Modifier.background(Palette.recoveryHigh.now.copy(alpha = 0.15f), CircleShape).padding(horizontal = 6.dp, vertical = 2.dp)) { W(tr("Good at Arabic"), 11.0, FontWeight.SemiBold, Palette.recoveryHigh) } }
                androidx.compose.foundation.text.BasicText(m.id, style = TextStyle(Palette.text2.now, 12.sp, fontFamily = FontFamily.Monospace))
            } }
            if (shown.size > room) add { FormRow(Modifier.tap { room += AT_ONCE }) { W(tr("Show more"), 17.0, color = Palette.brand) } }
        }
        FormSection(null, null, false, *rows.toTypedArray())
        if (models != null && wrong == null) FormNote(tr("%lld of %lld models. Free models have daily limits.", shown.size, models.size))
    }
}
