package com.wateen.app.journal

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import com.wateen.app.pages.Kept
import com.wateen.app.settings.Choices
import com.wateen.shared.journal.*
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import java.io.File
import java.util.UUID
import javax.crypto.SecretKey

/** Your journal, and the habits you answer about (JournalStore). */
class JournalLog(folder: File, key: () -> SecretKey, log: (String) -> Unit, private val choices: Choices, failed: () -> Unit = {}, private val changed: () -> Unit = {}) {
    val days = Kept(File(folder, "journal.sealed"), JournalEntry.serializer(), key, log, failed)
    val custom = Kept(File(folder, "habits.sealed"), Habit.serializer(), key, log, failed)

    private var chosen by mutableStateOf(choices.text("journal.habits")?.split(',')?.filter { it.isNotEmpty() } ?: Habit.defaults)
    /** You've chosen habits yourself, or answered some, so what's there stays. */
    val started get() = choices.text("journal.habits") != null || days.all.any { it.answers.isNotEmpty() }
    var selected: List<String>
        get() = chosen
        set(v) { chosen = v; choices.text("journal.habits", v.joinToString(",")) }
    val habits get() = Habit.library + custom.all
    val active get() = habits.associateBy { it.id }.let { h -> selected.mapNotNull(h::get) }
    fun toggle(id: String) { selected = if (id in selected) selected - id else selected + id }
    fun add(title: String) { val t = title.trim(); if (t.isEmpty()) return; val h = Habit("custom-" + UUID.randomUUID().toString().take(8), t, t, Group.CUSTOM); if (custom.change { it + h }) selected = selected + h.id }

    /** Opens by itself after you wake up, asking about yesterday. */
    var morning: Boolean get() = choices.on("journal.morning", true); set(v) = choices.turn("journal.morning", v)
    fun due(now: Moment, woke: Moment?, cal: Cal = Cal()) = morning && !choices.hideJournal && MorningJournal.due(now, woke, choices.number("journal.asked").takeIf { it > 0 }?.let(::Moment), days.all, cal)
    fun asked(now: Moment) = choices.number("journal.asked", now.t)

    fun day(d: Moment, cal: Cal = Cal()): JournalEntry { val k = cal.startOfDay(d); return days.all.firstOrNull { cal.sameDay(it.day, k) }?.copy(day = k) ?: JournalEntry(k) }
    fun has(d: Moment, cal: Cal = Cal()) = days.all.any { cal.sameDay(it.day, d) }
    fun save(e: JournalEntry, cal: Cal = Cal()) { if (days.all.any { it == e }) return; if (days.change { all -> (all.filter { !cal.sameDay(it.day, e.day) } + e).sortedBy { it.day.t } }) changed() }
    /** Days with at least one answer. */
    val answered get() = days.all.filter { it.answers.isNotEmpty() }.map { it.day }
    /** What you did the day before [day] that can move its recovery. */
    fun moved(day: Moment, cal: Cal = Cal()): List<String> { val a = day(cal.startOfDay(day, -1), cal).answers; return Habit.affecting.filter { a[it]?.yes == true }.mapNotNull { id -> habits.firstOrNull { it.id == id }?.title } }
}
val LocalJournal = staticCompositionLocalOf<JournalLog> { error("no journal") }
