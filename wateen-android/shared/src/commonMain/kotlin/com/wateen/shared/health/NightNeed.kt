package com.wateen.shared.health

import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlinx.serialization.Serializable

/** One night's sleep need: baseline, the day before's strain, the debt carried in, less naps. Port of NightNeed.swift. */
@Serializable
data class NightNeed(val base: Double, val strain: Double, val debt: Double, val nap: Double, val total: Double) {
    companion object {
        /** A nap lowers the need by its minutes asleep. */
        fun lessNap(need: Double, napMinutes: Double): Double = maxOf(SleepDebt.MIN_NEED_HOURS, need - maxOf(0.0, napMinutes) / 60)

        /** Debt and naps count only when the last sleep ended within this long (a night without the band makes the gap about 40 hours). */
        const val CARRY = 36 * 3600.0

        fun of(night: SleepNight, nights: List<SleepNight>, base: Double, strainOfDay: (Moment) -> Double?, naps: NapFinder, cal: Cal): NightNeed {
            val earlier = nights.filter { it.outOfBed <= night.inBed && !cal.sameDay(it.outOfBed, night.outOfBed) }.sortedBy { it.outOfBed.t }
            // A long sleep close to a longer one is a nap (MainSleep).
            val split = MainSleep.split(earlier + night)
            val before = split.mains.filter { it != night }
            val napped = split.naps.filter { it != night }
            val recent = earlier.lastOrNull()?.let { night.inBed.since(it.outOfBed) < CARRY } ?: false
            val previous = if (recent) before.lastOrNull() else null
            val chain = if (previous == null) emptyList() else before
            val chainNaps = if (previous == null) emptyList() else naps.chain(before, napped)
            val strain = strainOfDay(cal.startOfDay(night.outOfBed, -1))
            // After the night before (half an hour on, so its tail isn't read as a nap) until bed.
            val from = (previous?.outOfBed ?: (night.inBed - 16 * 3600.0)) + 1800.0
            val nap = naps.between(from, night.inBed, napped).sumOf { it.asleepMinutes }
            val parts = SleepNeed.parts(base, strain, chain, chainNaps, cal, strainOfDay)
            val raw = SleepNeed.hours(base, strain, chain, chainNaps, cal, strainOfDay)
            val total = lessNap(raw, nap)
            return NightNeed(base, parts.strain, parts.debt, maxOf(0.0, raw - total), total)
        }
    }
}

/** Naps in any stretch of the saved records and, from before the band was worn, the WHOOP export. A day takes a while to read, so each answer is kept until its records change. */
class NapFinder(private val store: DayStore) {
    private val found = LinkedHashMap<String, List<Nap>>()
    /** Windows long over that aren't kept for the next launch yet (one still growing changes every minute). */
    private var unsaved = false

    @Synchronized fun start(from: Map<String, List<Nap>>) { found.putAll(from) }
    /** The answers to keep for the next launch, or null when there is nothing new. */
    @Synchronized fun news(): Map<String, List<Nap>>? = if (unsaved) found.toMap().also { unsaved = false } else null
    @Synchronized fun forget() { found.clear(); unsaved = false }

    private fun detect(from: Moment, to: Moment): List<Nap> {
        val theirs = store.whoop()?.naps.orEmpty().filter { it.onset >= from && it.wake != null && it.wake <= to && it.asleepMin != null }
        val key = "asleep|${from.t}-${to.t}|" + store.stamp(from, to) + theirs.joinToString("") { "|w${it.onset.t}" }
        return kept(key) ?: run {
            val own = NapDetector.all(Epoch.build(store.records(from, to)))
            // WHOOP's own naps count only where the band recorded nothing (under 60 readings), as before it was worn with Wateen.
            own + theirs.map { it to Nap(it.onset, it.onset + it.asleepMin!! * 60) }
                .filter { (w, n) -> own.none { it.start < n.end && n.start < it.end } && store.records(w.onset, w.wake!!).size < 60 }.map { it.second }
        }.also {
            keep(key, it, to < Moment.now() - 3600.0)
        }
    }

    @Synchronized private fun kept(key: String) = found[key]
    @Synchronized private fun keep(key: String, naps: List<Nap>, over: Boolean) {
        if (found.size > 400) found.clear()
        found[key] = naps; if (over) unsaved = true
    }

    /** The saved [sleeps] that count as naps, and what the detector finds around them. */
    fun between(from: Moment, to: Moment, sleeps: List<SleepNight>): List<Nap> {
        val out = mutableListOf<Nap>()
        var start = from
        for (s in sleeps.sortedBy { it.inBed.t }) if (s.inBed >= from - 1800.0 && s.outOfBed <= to) {
            if (start < s.inBed) out += detect(start, s.inBed)
            out += s.asNap
            start = s.outOfBed + 1800.0
        }
        if (start < to) out += detect(start, to)
        return out
    }

    /** The naps in the days up to [night], for its sleep consistency. */
    fun recent(night: SleepNight, nights: List<SleepNight>): List<Nap> {
        val split = MainSleep.split(nights.filter { it.outOfBed <= night.inBed }.sortedBy { it.outOfBed.t }.takeLast(16) + night)
        return chain(split.mains, split.naps, 5)
    }

    /** Naps before each of the last 4 nights ([last]), for the debt chain. */
    fun chain(nights: List<SleepNight>, sleeps: List<SleepNight>, last: Int = 4): List<Nap> {
        val sorted = nights.sortedBy { it.outOfBed.t }
        return sorted.indices.toList().takeLast(last).flatMap { i ->
            val from = (if (i > 0) sorted[i - 1].outOfBed else sorted[i].inBed - 16 * 3600.0) + 1800.0
            between(from, sorted[i].inBed, sleeps)
        }
    }
}
