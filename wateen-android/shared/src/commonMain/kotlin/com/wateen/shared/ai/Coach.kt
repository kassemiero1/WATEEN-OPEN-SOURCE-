package com.wateen.shared.ai

import com.wateen.shared.time.Moment
import kotlinx.serialization.Serializable

// Coach's words, without the phone: CoachMemory.swift, CoachContext.swift, CoachOpenings.swift, PageCoach.swift and CoachStreaming.swift.

enum class MemoryKind(val key: String, val title: String, /** The tag Coach writes at the end of a reply to save one. */ val tag: String) {
    GOAL("goal", "Goals", "goal"), SUPPLEMENT("supplement", "Supplements", "supplement"), ABOUT("about", "About you", "remember")
}

/** One thing Coach remembers: a goal, a supplement, or something about you. */
@Serializable
data class MemoryItem(val title: String, val detail: String = "", val kind: MemoryKind = MemoryKind.ABOUT, val start: Moment, val active: Boolean = true, val id: String)

/** One conversation. Photos aren't kept, only the words. */
@Serializable
data class ChatSession(val id: String, val started: Moment, val updated: Moment, val messages: List<ChatLine> = emptyList()) {
    /** The first line of the first thing you asked; "" when it was only a photo. */
    val title: String get() = messages.firstOrNull { it.mine }?.text?.lineSequence()?.firstOrNull { it.isNotEmpty() } ?: ""
}
@Serializable data class ChatLine(val mine: Boolean, val text: String)

/** The pages with a Coach bar. */
enum class CoachPage(val title: String, val focus: String, private val topic: String?, val suggestions: List<String>) {
    TODAY("Today", "their whole day so far (recovery, sleep, strain, food)", null,
        listOf("How should I plan my day?", "Why is my recovery where it is?")),
    RECOVERY("Recovery", "today's recovery score and what moved it", "recovery",
        listOf("What moved my recovery today?", "How can I recover better tonight?")),
    SLEEP("Sleep", "last night's sleep and tonight's sleep need", "sleep",
        listOf("How can I sleep better tonight?", "When should I go to bed?")),
    STRAIN("Strain", "today's strain so far against today's target", "strain",
        listOf("How hard should I train today?", "What counts toward my strain?")),
    STRESS("Stress", "today's stress readings: where it is now, its peak and when, how long they spent in high, medium and low stress, and what to do about it", "stress",
        listOf("How can I bring my stress down?", "What raised my stress today?")),
    VITALS("Vitals", "their overnight vitals against their usual range", "vitals",
        listOf("What stands out in my numbers?")),
    TRENDS("Trends", "how their numbers have moved over recent weeks", null,
        listOf("What stands out in my numbers?")),
    HEALTH("Health", "the overall picture from the band", null,
        listOf("What stands out in my numbers?")),
    NUTRITION("Nutrition", "what they ate and drank today against their goals", "food and drink",
        listOf("What stands out in my numbers?"));
    val key get() = name.lowercase()
    /** The pages whose bar stays long, with a line about the page. */
    val longBar get() = this in setOf(RECOVERY, SLEEP, STRAIN, STRESS)
    /** Other pages' topics, which this page's opening should leave alone; null for overview pages. */
    val offTopic: String? get() = topic?.let { entries.filter { it != this }.mapNotNull { it.topic }.sorted().joinToString(", ") }
}

enum class CoachOpening { PAGE, OUTLOOK, REVIEW }

object Coach {
    const val WEEKLY = "Write my weekly report for the last 7 days: what went well, what to fix, and one or two concrete things to try next week. Keep it short."
    /** Seconds to wait for the first words before giving up. */
    const val TIMEOUT = 45

    // Memory

    /** What Coach is told about you, in plain lines. */
    fun summary(items: List<MemoryItem>, date: (Moment) -> String): String =
        if (items.isEmpty()) "Nothing yet." else MemoryKind.entries.flatMap { kind ->
            val list = items.filter { it.kind == kind }
            if (list.isEmpty()) emptyList() else listOf(kind.title + ":") + list.map { m ->
                "- " + (if (m.detail.isEmpty()) m.title else "${m.title} (${m.detail})") + (if (m.active) ", since " else ", no longer, started ") + date(m.start)
            }
        }.joinToString("\n")

    fun memoryLines(summary: String) = """What you remember about this person (from earlier chats; they can edit it in Profile > My memory):
$summary
Memory rule: when the person tells you a lasting goal, a supplement they take, or a lasting preference or fact about themselves (not a one-off), end your reply with one line per item: [goal: short title | one sentence], [supplement: short title | one sentence with the dose and timing], or [remember: short fact]. Never repeat items already listed."""

    class Kept(val kind: MemoryKind, val title: String, val detail: String)
    /** The reply without its [goal: …], [supplement: …] and [remember: …] lines, and what they said. */
    fun extract(reply: String): Pair<String, List<Kept>> {
        val found = mutableListOf<Kept>()
        val rest = reply.split("\n").filter { line ->
            val t = line.trim(); val kind = MemoryKind.entries.firstOrNull { t.lowercase().startsWith("[" + it.tag + ":") }
            if (kind == null || !t.endsWith("]")) return@filter true
            val parts = t.drop(kind.tag.length + 2).dropLast(1).split("|", limit = 2).map { it.trim() }
            found += Kept(kind, parts[0], parts.getOrElse(1) { "" }); false
        }
        return rest.joinToString("\n").trim() to found
    }

    // What is asked

    fun system(facts: List<String>, arabic: Boolean) = """You are Coach inside Wateen, a personal health app. You explain the person's own data like a calm, smart friend who knows sports science and nutrition.
Rules:
- Use only the facts below. Never invent numbers. If something needs band data that doesn't exist yet, say so plainly.
- Mark claims: (measured) for logged numbers, (estimate) for model guesses like caffeine, (pattern) for something seen repeating. Patterns are likely related, not proven.
- Be brief: a few short sentences or a short list. No headings. Metric units.
- Plain words: never write statistics such as z-scores, standard deviations or p-values; say "within your usual range", "higher than usual" and the like.
- You are not a doctor. For symptoms or anything worrying, suggest seeing one.
${languageRules(arabic)}

Facts:
${facts.joinToString("\n")}"""

    /** How Coach talks: the app's language decides, and Arabic means simple modern standard Arabic, not dialect (docs/arabic-style.md). */
    fun languageRules(arabic: Boolean): String {
        val understand = """- Understand Saudi and Gulf dialect, Arabizi and Arabic-English mixing, and everyday Saudi phrasing: "شربت ريد بول قبل ساعتين" (a Red Bull, about 80 mg caffeine, two hours ago), "نمت متأخر أمس", "أكلت كبسة على الغدا", "وش سبب ارتفاع نبضي؟", "كم باقي لي بروتين اليوم؟", "أحس إني تعبان اليوم". Know Saudi foods and drinks (كبسة، مندي، مطازيز، جريش، سليق، شاورما، فول، تميس، لبن، قهوة سعودية، شاي، كرك) and everyday amounts (صحن، نص صحن، كوب، فنجال، حبة، ملعقة، ربع دجاج)."""
        if (!arabic) return understand + "\n- Reply in English, the language the app is set to, even if the person writes in Arabic, unless they ask for Arabic."
        return understand + "\n" + """
- Reply in clear, simple Modern Standard Arabic (فصحى حديثة مبسطة): everyday words, short sentences, correct grammar. Warm, confident and respectful, like a knowledgeable friend. Not a dialect, even when the person writes in one; not heavy news or classical style; not a literal translation. Examples of the tone: "تعافيك اليوم ممتاز", "يحتاج جسمك إلى نوم أكثر", "نبضك أعلى من المعتاد", "لا تنسَ شرب الماء".
- Write الآن، ماذا، جيد، قليلًا، ماء، غدًا، حتى, never their dialect forms (الحين، وش، زين، شوي، موية، بكرة، عشان). Keep the names of dishes as people know them (كبسة، مندي، جريش). Always write numbers with Western digits 0-9, never Arabic-Indic digits (٠١٢٣٤٥٦٧٨٩) or ٪: write "6 ساعات و42 دقيقة", "11:32 م", "93%". Use metric units. Keep English terms people use as-is where natural (HRV, REM, Whoop).
- Tag claims in Arabic: (مقاس) for logged numbers, (تقدير) for model guesses, (نمط) for patterns, which are likely related but not proven ("مرتبط غالبًا، لكنه غير مثبت").
- For medical or safety matters (chest pain, fainting, very high or low heart rate, symptoms), drop the casual tone: be precise, serious and unambiguous, and tell them to see a doctor or call 997 in an emergency.
- If the person writes in English, reply in English.
- Write ONLY in Arabic script (plus Western digits and the English terms above). Never use Chinese, Hebrew, Russian or any other script, not even one word. Before you answer, check every word."""
    }

    /** The whole system prompt of the panel. [past]: an earlier day's facts. */
    fun panel(system: String, summary: String, past: String?) = system + "\n\n" + memoryLines(summary) +
        "\n\nWrite in Markdown when it helps: **bold** for key numbers, short bullets for options." +
        "\n\nWhen it helps, end with up to two lines [reply: text] the person might tap next." +
        (past?.let { "\n\nThe person is looking at an earlier day, not today. That day, from the band:\n$it\nAnswer about that day unless they ask about today." } ?: "")

    fun ask(opening: CoachOpening, page: CoachPage, past: String?, firstName: String, arabic: Boolean): String {
        val lang = if (arabic) "simple Modern Standard Arabic, with Western digits (0-9)" else "English"
        val called = if (firstName.isEmpty()) "" else " and their first name ($firstName)"
        return when (opening) {
            CoachOpening.OUTLOOK -> """Write today's Daily Outlook for this person from their numbers in your context, as a warm, sharp coach opening their day. Reply in $lang, in Markdown, in exactly this shape:
# A short headline with one fitting emoji$called
One paragraph of three or four sentences: how ready they came into today, with their key numbers in **bold** (recovery %, HRV in ms, sleep performance or efficiency), what yesterday's load means for today, and what kind of day their body is set up for.
## A short heading for today's movement (in $lang)
Two or three bullets, each "- **Activity** emoji – one sentence on why it fits today's recovery, strain target and their goals".
One closing sentence inviting them to pick one so you can help shape the rest of the day.
Then, on separate lines, two small things to commit to today, each as [commit: text], and two short answers they might tap, each as [reply: text], written as the person speaking.
Use only numbers that are in your context; never make one up."""
            CoachOpening.REVIEW -> """Write a short Day In Review of ${past?.let { "this earlier day, using only these stored numbers:\n$it" } ?: "today, which is ending, using only today's numbers in your context; never make one up. Close with one sentence on winding down for tonight's sleep."}
Reply in $lang, in Markdown, in exactly this shape:
# A short headline with one fitting emoji
One paragraph of two or three sentences on how the day went, with the key numbers in **bold**.
## A short heading for how they moved (in $lang)
One bullet per activity, at most three, each "- **Activity** – one sentence on its load".
Then, on separate lines, two short answers they might tap, each as [reply: text], written as the person speaking."""
            CoachOpening.PAGE -> {
                // The bar shows the first words, so they must say something real at once.
                val opener = "Start with one fitting emoji$called, then go straight to what stands out."
                val avoid = page.offTopic?.let { "Don't open with or dwell on other pages' numbers ($it); mention one only in passing if it clearly explains this page's numbers. " } ?: ""
                if (past != null) """The person opened the ${page.title} page of an earlier day (in your instructions), not today, so focus on that day's ${page.title.lowercase()}. Reply in $lang. Write a short, warm analysis (two to four sentences) of how that day went, with key numbers in **bold**, tied to their main goal if your memory has one. $opener End with one short follow-up question. Then, on separate lines, give two short answers they might tap, each as [reply: text], written as the person speaking."""
                else """The person opened the ${page.title} page, so talk only about ${page.focus}. ${avoid}Reply in $lang. Write a short, warm analysis (two to four sentences) of their ${page.title.lowercase()} numbers for today, with key numbers in **bold**, tied to their main goal if your memory has one. $opener End with one short follow-up question. Then, on separate lines, give two short answers they might tap, each as [reply: text], written as the person speaking."""
            }
        }
    }

    // What came back

    class Parts(val body: String, val replies: List<String>, val commits: List<String>)
    fun split(reply: String): Parts {
        val text = mutableListOf<String>(); val replies = mutableListOf<String>(); val commits = mutableListOf<String>()
        for (line in reply.split("\n")) {
            val t = line.trim()
            fun tag(name: String) = if (t.lowercase().startsWith("[$name:") && t.endsWith("]")) t.drop(name.length + 2).dropLast(1).trim() else null
            tag("reply")?.let { replies += it } ?: tag("commit")?.let { commits += it } ?: text.add(line)
        }
        return Parts(text.joinToString("\n").trim(), replies.take(3), commits.take(3))
    }

    /** While text arrives: everything but the [tag: …] lines, one still being written included. */
    fun visible(raw: String) = raw.split("\n").filter { !it.trimStart().startsWith("[") }.joinToString("\n").trim('\n')

    /** The first words of an answer for a bar: no Markdown marks or tags. */
    fun preview(raw: String) = visible(raw).replace("**", "").replace("__", "").split("\n").map { it.trim('#', '-', '*', '•', ' ', '\t') }.filter { it.isNotEmpty() }.joinToString(" ")

    /** For "Other", a friendly name from the model's id ("nvidia/nemotron-3.5-super-vl:free" is Nemotron). */
    fun friendlyName(id: String): String? {
        var word = id.split('/').lastOrNull { it.isNotEmpty() }.orEmpty().substringBefore(':').split('-', '_', '.', ' ').firstOrNull { it.isNotEmpty() } ?: return null
        while (word.length > 2 && word.last().isDigit()) word = word.dropLast(1)
        val key = word.lowercase()
        return known[key] ?: key.replaceFirstChar { it.uppercase() }
    }
    private val known = mapOf("gpt" to "ChatGPT", "chatgpt" to "ChatGPT", "o" to "ChatGPT", "claude" to "Claude", "gemini" to "Gemini", "gemma" to "Gemma", "deepseek" to "DeepSeek", "llama" to "Llama",
        "qwen" to "Qwen", "glm" to "GLM", "mistral" to "Mistral", "kimi" to "Kimi", "grok" to "Grok", "phi" to "Phi", "nemotron" to "Nemotron")

    /** Chinese, Japanese, Korean, Hebrew or Cyrillic letters: signs a weak model drifted. */
    fun foreign(s: String) = s.any { it.code in 0x0400..0x04FF || it.code in 0x0590..0x05FF || it.code in 0x3040..0x30FF || it.code in 0x3400..0x4DBF || it.code in 0x4E00..0x9FFF || it.code in 0xAC00..0xD7AF }
}

/** A piece of a model's answer: headings, paragraphs with bold spans, bullets. */
sealed class CoachBlock {
    abstract val text: String
    data class Heading(override val text: String) : CoachBlock()
    data class Paragraph(override val text: String) : CoachBlock()
    /** [mark]: "•" or "1." */
    data class Bullet(val mark: String, override val text: String) : CoachBlock()

    /** A run of the line's text, as it is written. */
    data class Span(val text: String, val bold: Boolean, val italic: Boolean)

    companion object {
        private val numbered = Regex("^[0-9]{1,2}[.)] ")
        fun parse(text: String): List<CoachBlock> {
            val out = mutableListOf<CoachBlock>(); val para = mutableListOf<String>()
            fun flush() { if (para.isNotEmpty()) { out += Paragraph(para.joinToString("\n")); para.clear() } }
            for (raw in text.split("\n")) {
                val line = raw.trim(); val number = numbered.find(line)
                when {
                    line.isEmpty() -> flush()
                    line.startsWith("#") -> { flush(); out += Heading(line.trimStart('#').trim()) }
                    line.length > 1 && line[0] in "-*•" && line[1] == ' ' -> { flush(); out += Bullet("•", line.drop(2)) }
                    number != null -> { flush(); out += Bullet(number.value.trim(), line.drop(number.value.length)) }
                    // A line that is all bold, on its own, is a heading.
                    line.startsWith("**") && line.endsWith("**") && line.length > 4 && "**" !in line.drop(2).dropLast(2) && para.isEmpty() -> { flush(); out += Heading(line.drop(2).dropLast(2)) }
                    else -> para += line
                }
            }
            flush()
            return out
        }

        private val marks = Regex("\\*\\*|(?<![\\p{L}\\p{N}*])[*_](?=[^\\s*_])|(?<=[^\\s*_])[*_](?![\\p{L}\\p{N}*])|`")
        /** Bold and italics; one still open is taken as closed at the end. */
        fun spans(s: String): List<Span> {
            val out = mutableListOf<Span>(); var bold = false; var italic = false; var at = 0
            fun put(to: Int) { if (to > at) out += Span(s.substring(at, to), bold, italic) }
            for (m in marks.findAll(s)) {
                val one = m.value == "*" || m.value == "_"
                // A lone star or line that nothing closes is only a character.
                if (one && !italic && s.indexOf(m.value, m.range.last + 1) < 0) continue
                put(m.range.first); at = m.range.last + 1
                if (m.value == "**") bold = !bold else if (one) italic = !italic
            }
            put(s.length)
            return out
        }
    }
}
