package com.wateen.shared

import com.wateen.shared.ai.*
import com.wateen.shared.time.Moment
import kotlin.test.*

class CoachTest {
    @Test fun memory() {
        val (text, kept) = Coach.extract("Good plan.\n[goal: Sleep better | Wants 8 hours]\n[Remember: Works nights]\nDone")
        assertEquals("Good plan.\nDone", text)
        assertEquals(listOf("Sleep better" to "Wants 8 hours", "Works nights" to ""), kept.map { it.title to it.detail }); assertEquals(MemoryKind.ABOUT, kept[1].kind)
        assertEquals("Goals:\n- Run (5 km), since D\nSupplements:\n- Iron, no longer, started D", Coach.summary(listOf(
            MemoryItem("Iron", kind = MemoryKind.SUPPLEMENT, start = Moment(0.0), active = false, id = "1"), MemoryItem("Run", "5 km", MemoryKind.GOAL, Moment(0.0), id = "2"))) { "D" })
        assertEquals("Nothing yet.", Coach.summary(emptyList()) { "" })
    }
    @Test fun parts() {
        val p = Coach.split("# Hi\nText\n[commit: Walk]\n[reply: Yes]\n[Reply: No]")
        assertEquals("# Hi\nText", p.body); assertEquals(listOf("Yes", "No"), p.replies); assertEquals(listOf("Walk"), p.commits)
        assertEquals("Hi", Coach.visible("Hi\n[rep")); assertEquals("Hello Sara 82% today", Coach.preview("# Hello Sara\n**82%** today\n[reply: x]"))
    }
    @Test fun blocks() {
        assertEquals(listOf(CoachBlock.Heading("Hello"), CoachBlock.Paragraph("a\nb"), CoachBlock.Bullet("•", "**x** y"), CoachBlock.Bullet("2.", "z"), CoachBlock.Heading("All bold")), CoachBlock.parse("## Hello\na\nb\n- **x** y\n2. z\n\n**All bold**"))
        assertEquals(listOf(CoachBlock.Span("HRV ", false, false), CoachBlock.Span("82", true, false), CoachBlock.Span(" ok ", false, false), CoachBlock.Span("well", false, true)), CoachBlock.spans("HRV **82** ok *well*"))
        assertEquals(listOf(CoachBlock.Span("a ", false, false), CoachBlock.Span("open", true, false)), CoachBlock.spans("a **open"))
        assertEquals(listOf(CoachBlock.Span("3 * 4 and a_b", false, false)), CoachBlock.spans("3 * 4 and a_b"))
    }
    @Test fun names() {
        assertEquals("Nemotron", Coach.friendlyName("nvidia/nemotron-3.5-super-vl:free")); assertEquals("ChatGPT", Coach.friendlyName("openai/gpt-4o-mini")); assertEquals("Qwen", Coach.friendlyName("qwen3-vl")); assertNull(Coach.friendlyName(""))
        assertTrue(Coach.foreign("مرحبا 你好")); assertFalse(Coach.foreign("مرحبا HRV 82%"))
    }
    @Test fun asks() {
        assertEquals("food and drink, recovery, sleep, strain, stress", CoachPage.VITALS.offTopic); assertNull(CoachPage.TODAY.offTopic)
        val a = Coach.ask(CoachOpening.PAGE, CoachPage.SLEEP, null, "Sara", false)
        assertTrue("talk only about last night's sleep and tonight's sleep need. Don't open with" in a && "their first name (Sara)" in a && "Reply in English." in a)
        assertTrue("Reply in simple Modern Standard Arabic, with Western digits (0-9), in Markdown" in Coach.ask(CoachOpening.OUTLOOK, CoachPage.TODAY, null, "", true))
        assertTrue("Recovery: 40%" in Coach.ask(CoachOpening.REVIEW, CoachPage.TODAY, "Recovery: 40%", "", false))
        assertTrue(Coach.system(listOf("A", "B"), true).let { it.endsWith("Facts:\nA\nB") && "فصحى حديثة مبسطة" in it }); assertFalse("- Reply in natural" in Coach.system(emptyList(), false))
    }
}
