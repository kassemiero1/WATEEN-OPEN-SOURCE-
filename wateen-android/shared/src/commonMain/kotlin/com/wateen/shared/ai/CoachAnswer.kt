package com.wateen.shared.ai

import com.wateen.shared.health.TrendMetric

// How the new Coach reads an answer and what it offers to ask (CoachAnswer.swift). Nothing here is sent to the AI.

/** A number of today's that an answer can speak about, and the words that name it. */
enum class CoachNumber(val metric: TrendMetric, val page: CoachPage, words: String) {
    SLEEP(TrendMetric.SLEEP_HOURS, CoachPage.SLEEP, "slept|sleep|asleep|نوم|نمت"),
    RECOVERY(TrendMetric.RECOVERY, CoachPage.RECOVERY, "recovery|recovered|تعاف"),
    HRV(TrendMetric.HRV, CoachPage.RECOVERY, "hrv|heart rate variability|تقلب النبض|تقلب نبضك"),
    RESTING_HR(TrendMetric.RESTING_HR, CoachPage.RECOVERY, "resting heart rate|resting hr|نبض الراحة|نبضك وقت الراحة"),
    STRAIN(TrendMetric.STRAIN, CoachPage.STRAIN, "strain|إجهاد");
    // English words stand alone; Arabic ones take prefixes and endings.
    private val find = Regex(words.split('|').joinToString("|") { if (it[0] < '\u0600') "(?<![a-z])$it(?![a-z])" else it })
    fun at(text: String): Int? = find.find(text)?.range?.first
}

/** A question the opening offers, why it is offered, and the picture beside it. */
data class CoachTopic(val question: String, val note: String, val picture: Picture) { enum class Picture { RECOVERY, SLEEP, STRESS, CAFFEINE, FOOD, WEEK } }

object CoachAnswer {
    private val marks = Regex("[\u064B-\u0652]")
    /** The numbers an answer speaks about, in the order it does. */
    fun numbers(text: String): List<CoachNumber> {
        val t = text.lowercase().replace(marks, "")
        return CoachNumber.entries.mapNotNull { n -> n.at(t)?.let { it to n } }.sortedBy { it.first }.map { it.second }
    }

    private val first = Regex("^([^.!?؟\\n]{3,42}[.!?؟])\\s+(\\S[\\s\\S]*)$")
    /** The answer as it is laid out: a short first sentence is its headline, and points are numbered. */
    fun arrange(blocks: List<CoachBlock>): List<CoachBlock> {
        val out = blocks.toMutableList()
        (out.firstOrNull() as? CoachBlock.Paragraph)?.let { p ->
            val m = first.find(p.text) ?: return@let
            val (head, rest) = m.destructured
            if (head.split("**").size % 2 == 1 && head.none { it == '(' }) { out[0] = CoachBlock.Heading(head); out.add(1, CoachBlock.Paragraph(rest)) }
        }
        var n = 0
        return out.map { b -> if (b is CoachBlock.Bullet) { n = b.mark.trimEnd('.', ')').toIntOrNull() ?: (n + 1); b.copy(mark = "$n") } else { n = 0; b } }
    }
    /** Where the numbers go: before the second heading, or after everything. */
    fun numbersAt(blocks: List<CoachBlock>): Int = (1..blocks.lastIndex).firstOrNull { blocks[it] is CoachBlock.Heading } ?: blocks.size

    /** [count] questions that fit today. */
    fun topics(recovery: Int?, stress: Double?, asleep: Double?, count: Int = 3): List<CoachTopic> = buildList {
        recovery?.let {
            add(if (it < 34) CoachTopic("Why is my recovery low today?", "Your recovery is low", CoachTopic.Picture.RECOVERY)
                else if (it >= 67) CoachTopic("How hard should I train today?", "Your recovery is high", CoachTopic.Picture.RECOVERY)
                else CoachTopic("What does my recovery mean today?", "Your recovery is in the middle", CoachTopic.Picture.RECOVERY))
        }
        if ((stress ?: 0.0) >= 2) add(CoachTopic("How can I calm my body down?", "Your stress is high right now", CoachTopic.Picture.STRESS))
        if (asleep != null && asleep < 360) add(CoachTopic("I slept badly. What should I do today?", "You had a short night", CoachTopic.Picture.SLEEP))
        add(CoachTopic("When should I stop caffeine?", "To protect tonight's sleep", CoachTopic.Picture.CAFFEINE))
        add(CoachTopic("What should I eat tonight?", "From what you logged today", CoachTopic.Picture.FOOD))
        add(CoachTopic("How was my week?", "Your last 7 days", CoachTopic.Picture.WEEK))
    }.take(count)

    /** Two questions to go on with after an answer, about what it spoke of and not [asked] yet. */
    fun next(answer: String, asked: (String) -> Boolean = { false }): List<String> {
        val pages = numbers(answer).map { it.page }.distinct().ifEmpty { listOf(CoachPage.TODAY) }
        val depth = pages.maxOf { it.suggestions.size }
        return (0 until depth).flatMap { i -> pages.mapNotNull { it.suggestions.getOrNull(i) } }.distinct().filterNot(asked).take(2)
    }
}
