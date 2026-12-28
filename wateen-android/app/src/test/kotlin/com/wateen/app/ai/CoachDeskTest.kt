package com.wateen.app.ai

import com.wateen.app.design.Words
import com.wateen.app.settings.Choices
import com.wateen.shared.ai.*
import com.wateen.shared.time.Moment
import java.net.ServerSocket
import java.nio.file.Files
import javax.crypto.spec.SecretKeySpec
import kotlin.concurrent.thread
import kotlinx.coroutines.*
import org.junit.After
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

/** Coach against a pretend AI on this machine. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36])
@OptIn(ExperimentalCoroutinesApi::class, DelicateCoroutinesApi::class)
class CoachDeskTest {
    private val main = newSingleThreadContext("main")
    private val server = ServerSocket(0)
    private val folder = Files.createTempDirectory("coach").toFile()
    private val key = SecretKeySpec(ByteArray(32), "AES")
    private var asked = ""
    /** What the pretend AI sends, or null to say nothing. */
    @Volatile private var pieces: List<String>? = listOf("Sleep ", "well.\n[goal: Sleep better | 8 hours]\n", "[reply: Yes]")
    private lateinit var desk: CoachDesk
    private val choices by lazy { Choices(RuntimeEnvironment.getApplication().getSharedPreferences("coach", 0)) }

    @Before fun start() {
        thread(isDaemon = true) {
            while (true) { val s = runCatching { server.accept() }.getOrNull() ?: return@thread
                thread(isDaemon = true) { runCatching { s.use {
                    val r = s.getInputStream().bufferedReader(); var size = 0
                    while (true) { val l = r.readLine(); if (l.isNullOrEmpty()) break; if (l.startsWith("Content-Length", true)) size = l.substringAfter(':').trim().toInt() }
                    val body = CharArray(size); var at = 0; while (at < size) { val n = r.read(body, at, size - at); if (n < 0) break; at += n; if (String(body, 0, at).toByteArray().size >= size) break }
                    asked = String(body, 0, at)
                    val o = s.getOutputStream(); val all = pieces ?: return@use Thread.sleep(60_000)
                    o.write("HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nConnection: close\r\n\r\n".toByteArray())
                    for (p in all) { o.write("data: {\"choices\":[{\"delta\":{\"content\":${kotlinx.serialization.json.JsonPrimitive(p)}}}]}\n\n".toByteArray()); o.flush() }
                    o.write("data: [DONE]\n\n".toByteArray())
                } } }
            }
        }
        val ai = AIStore(folder, choices, { }, { key })
        assertTrue(ai.connect(AIConfig(AIProvider.COMPATIBLE, "k", "m", "http://127.0.0.1:${server.localPort}")))
        desk = made(ai)
    }
    private fun made(ai: AIStore) = CoachDesk(folder, { key }, { }, ai, choices, { Words(false, emptyMap()) }, { listOf("Fact one") }, main)
    @After fun end() { server.close(); main.close() }

    private fun until(test: () -> Boolean) = runBlocking { withTimeout(20_000) { while (!withContext(main) { test() }) delay(20) } }

    @Test fun aChatIsKeptAndRemembers() {
        val c = desk.chat("a")
        runBlocking(main) { c.send("  Hello ") }
        until { !c.thinking }
        assertNull(c.error); assertEquals(listOf("Hello", "Sleep well.\n[reply: Yes]"), c.messages.map { it.text })
        assertTrue("Fact one" in asked && "Memory rule" in asked)
        assertEquals("Sleep better" to "8 hours", desk.memory.single().let { it.title to it.detail })
        val again = made(AIStore(folder, choices, { }, { key }))
        assertEquals("Hello", again.sessions.single().title); assertEquals(2, again.chat("a").messages.size); assertEquals(1, again.memory.size)
        again.deleteChats(); assertTrue(again.sessions.isEmpty())
    }

    @Test fun anOpeningIsWrittenOnce() {
        val key = desk.openingKey(CoachOpening.OUTLOOK, CoachPage.TODAY, null, Moment(0.0))
        runBlocking(main) { desk.begin(key, CoachOpening.OUTLOOK, CoachPage.TODAY, null, "Sara K") }
        until { desk.job(key)?.done == true }
        assertEquals("Sleep well.\n\n[reply: Yes]".replace("\n\n", "\n"), desk.answer(key)); assertTrue("(Sara)" in asked)
        assertEquals(desk.answer(key), made(AIStore(folder, choices, { }, { this.key })).answer(key))
        desk.reset(key); assertNull(desk.answer(key))
    }

    @Test fun stoppingHangsUpAtOnce() {
        pieces = null
        val c = desk.chat("b")
        runBlocking(main) { c.send("Hi") }
        until { asked.isNotEmpty() }
        val t = System.currentTimeMillis(); runBlocking(main) { c.stop() }
        until { !c.thinking }
        assertTrue(System.currentTimeMillis() - t < 5000); assertEquals("Stopped.", c.error)
    }
}
