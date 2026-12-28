package com.wateen.shared

import com.wateen.shared.ai.*
import com.wateen.shared.intake.*
import com.wateen.shared.time.Moment
import kotlin.test.*
import kotlinx.serialization.json.*

/** CoreTests.swift's AITests, and the food form. */
class AITest {
    private fun body(r: AIRequest) = Json.parseToJsonElement(r.body).jsonObject
    @Test fun anthropic() {
        val r = AI.request(AIConfig(AIProvider.ANTHROPIC, "k", "claude-opus-5-5"), "s", listOf(AIMessage(true, "hi", byteArrayOf(1, 2, 3))), 100, stream = true)
        assertEquals("k", r.headers["x-api-key"]); assertEquals("2026-10-21", r.headers["anthropic-version"])
        val b = body(r)
        assertEquals("claude-opus-5-5", b["model"]!!.jsonPrimitive.content); assertNull(b["temperature"]); assertEquals(true, b["stream"]!!.jsonPrimitive.boolean)
        assertEquals("AQID", b["messages"]!!.jsonArray[0].jsonObject["content"]!!.jsonArray[0].jsonObject["source"]!!.jsonObject["data"]!!.jsonPrimitive.content)
        assertEquals("Hello", AI.reply(AIProvider.ANTHROPIC, """{"content":[{"type":"thinking","thinking":""},{"type":"text","text":"Hello"}],"stop_reason":"end_turn"}"""))
        assertFailsWith<AIError.Refused> { AI.reply(AIProvider.ANTHROPIC, """{"content":[],"stop_reason":"refusal"}""") }
        assertFailsWith<AIError.RanOutOfRoom> { AI.reply(AIProvider.ANTHROPIC, """{"content":[{"type":"thinking","thinking":""}],"stop_reason":"max_tokens"}""") }
    }
    @Test fun others() {
        assertEquals("Hi", AI.reply(AIProvider.OPENAI, """{"choices":[{"message":{"role":"assistant","content":"Hi"}}]}"""))
        assertFailsWith<AIError.RanOutOfRoom> { AI.reply(AIProvider.OPENAI, """{"choices":[{"message":{"content":""},"finish_reason":"length"}]}""") }
        assertEquals("Hey", AI.reply(AIProvider.GEMINI, """{"candidates":[{"content":{"parts":[{"text":"Hey"}]}}]}"""))
        assertEquals("https://openrouter.ai/api/v1/chat/completions", AI.request(AIConfig(AIProvider.COMPATIBLE, "k", "m", "https://openrouter.ai/api/v1/"), "", emptyList(), 1).url)
        assertFailsWith<AIError.BadURL> { AI.request(AIConfig(AIProvider.COMPATIBLE, "k", "m", "openrouter"), "", emptyList(), 1) }
        assertTrue(AI.request(AIConfig(AIProvider.GEMINI, "k", "gemini-2.5-pro"), "", emptyList(), 1, stream = true).url.endsWith(":streamGenerateContent?alt=sse"))
        assertEquals("No", AI.errorMessage("""{"error":{"message":"No"}}""")); assertEquals("", AI.errorMessage("<html>"))
    }
    @Test fun streams() {
        val a = AIStreamParser(AIProvider.ANTHROPIC)
        val got = listOf("event: message_start", """data: {"type":"content_block_delta","index":0,"delta":{"type":"thinking_delta","thinking":""}}""", """data: {"type":"content_block_delta","index":1,"delta":{"type":"text_delta","text":"Steady "}}""",
            """data: {"type":"content_block_delta","index":1,"delta":{"type":"text_delta","text":"start"}}""", """data: {"type":"message_delta","delta":{"stop_reason":"end_turn"}}""").mapNotNull(a::feed)
        assertEquals(listOf("Steady ", "start"), got); assertEquals("Steady start", a.text); a.finish()
        val cut = AIStreamParser(AIProvider.ANTHROPIC); cut.feed("""data: {"type":"message_delta","delta":{"stop_reason":"max_tokens"}}"""); assertFailsWith<AIError.RanOutOfRoom> { cut.finish() }
        val o = AIStreamParser(AIProvider.OPENAI); o.feed("""data: {"choices":[{"delta":{"content":"Hi"}}]}"""); o.feed("data: [DONE]"); assertEquals("Hi", o.text)
        val g = AIStreamParser(AIProvider.GEMINI); g.feed("""data: {"candidates":[{"content":{"parts":[{"text":"plan","thought":true},{"text":"Hey"}]}}]}"""); assertEquals("Hey", g.text)
    }
    @Test fun mealsAndModels() {
        val e = MealEstimate.parse("Sure! {\"name\":\"Chicken kabsa\",\"kcal\":650.4,\"protein\":38,\"carbs\":\"80 g\",\"fat\":19,\"note\":\"One plate\"}")!!
        assertEquals(650.0, e.kcal); assertEquals(80.0, e.carbs); assertNull(MealEstimate.parse("no json"))
        assertEquals(450.0, MealEstimate.parse("{\"kcal\":\"450-600\"}")!!.kcal)
        val m = AIModelInfo.parseList("""{"data":[{"id":"b/z:free","name":"Z"},{"id":"openai/a","name":"a","architecture":{"input_modalities":["text","image"]}},{"id":"x-embed"}]}""")
        assertEquals(listOf("openai/a", "b/z:free"), m.map { it.id }); assertTrue(m[1].free && m[0].images && m[0].goodAtArabic)
    }
    @Test fun aDraftScalesWhatWasCorrected() {
        val item = FoodItem("Coffee", "قهوة", "1 cup", 10.0, 1.0, 2.0, 0.5, caffeine = 95.0)
        var d = Draft.of(item, true, Moment(0.0)).copy(kcal = 20.0).scaled(2.0)
        assertEquals("قهوة", d.name); assertEquals(40.0, d.kcal); assertEquals(190.0, d.caffeine)
        d = d.scaled(0.5); assertEquals(10.0, d.kcal)
        val saved = d.copy(name = "قهوة").perServing()!!
        assertEquals("Coffee", saved.name); assertEquals(20.0, saved.kcal)
        assertEquals("ml", Draft.of(item.copy(serving = "100 ml"), false, Moment(0.0)).per100Unit)
        assertNull(Draft.of(item.copy(serving = "1100 ml"), false, Moment(0.0)).per100Unit)
    }
    @Test fun typedNumbers() {
        assertEquals(1.5, typedNumber("١٫٥")); assertEquals(1.5, typedNumber("1,5")); assertNull(typedNumber("")); assertNull(typedNumber("abc"))
        assertFalse(MealValues.valid(-1.0)); assertFalse(MealValues.valid(20_001.0)); assertFalse(MealValues.valid(100.0, 2001.0)); assertTrue(MealValues.valid(100.0, null, 20.0))
    }
}
