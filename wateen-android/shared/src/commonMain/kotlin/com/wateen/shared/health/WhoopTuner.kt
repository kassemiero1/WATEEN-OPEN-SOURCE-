package com.wateen.shared.health

import com.wateen.shared.imports.WhoopImport
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import com.wateen.shared.time.rounded
import kotlin.math.abs
import kotlinx.serialization.Serializable

/** The saved fit, and what it was made from. */
@Serializable
data class Tuned(val tuning: WhoopTuning = WhoopTuning.STANDARD, val import: String = "", val days: String = "", /** The sleep need the first fit replaced. */ val needBefore: Double? = null)

/** Fits the numbers to the person's own WHOOP export after each import, then works saved days out again. Port of WhoopTuningStore.swift. */
object WhoopTuner {
    /** As on the iPhone: raised when the fitting changes, so every phone tunes again. */
    const val METHOD = 11

    /** The new fit when there's an import it wasn't made from, else null. [WhoopTuning.current] follows. [stamp]: when it was imported. */
    fun fit(old: Tuned, stamp: Double, store: DayStore, person: Person, now: Moment, cal: Cal): Tuned? {
        val seen = "$METHOD|$stamp"; val export = store.whoop()
        if (export == null || old.import == seen) return null
        val pairs = breathingPairs(export, store, now)
        val offset = WhoopTuningFit.breathingOffset(pairs.map { it.first }, pairs.map { it.second })
        val t = WhoopTuningFit.fit(export.days, export.naps.orEmpty(), strainPoints(export, store, person, now)).copy(fittedAt = now, breathingFit = offset, breathingPairs = if (offset == null) null else pairs.size)
        WhoopTuning.current = t
        return old.copy(tuning = t, import = seen, needBefore = old.needBefore ?: if (need(t) == null) null else person.sleepNeed)
    }

    /** WHOOP's own baseline sleep need for this person, once enough nights say so. */
    fun need(t: WhoopTuning): Double? = t.sleepBaseHours?.takeIf { t.needPoints >= 3 }

    /**
     * Saved band days worked out again with the current numbers, once for each change of them, oldest first so each
     * night's need sees the day before's new strain. Imported days and days without records stay. null: nothing to do.
     */
    fun again(old: Tuned, store: DayStore, naps: NapFinder, person: Person, now: Moment, cal: Cal): Tuned? {
        val t = WhoopTuning.current
        val stamp = "$METHOD|" + listOf(t.curveStart, t.curveRise, t.wHRV, t.wRHR, t.wSleep, t.wBreathing, t.middle, t.sleepBaseHours ?: 0.0).joinToString(",") { "${(it * 10_000).rounded()}" }
        if (old.days == stamp) return null
        val today = cal.startOfDay(now)
        // Nights cut in two by a short wake-up, whole again from their records.
        for (n in store.nights()) if (!n.isImported)
            SleepAnalyzer.rejoined(n, Epoch.build(store.records(n.inBed - 5 * 3600.0, n.outOfBed + 1800.0)))?.let { store.save(it, cal) }
        for (saved in store.days().sortedBy { it.day.t }) if (saved.source == null && saved.day < today) {
            val past = PastDay.of(store, naps, person, saved.day, now, cal)?.takeIf { it.measured } ?: continue
            val new = saved.copy(strain = past.score?.strain ?: saved.strain, recovery = past.own?.score ?: saved.recovery, kcal = if (saved.kcal == null) null else past.kcal ?: saved.kcal)
            if (new != saved) store.save(new, cal)
        }
        return old.copy(days = stamp)
    }

    /** The band's breathing rate and WHOOP's for the same night (woke within an hour of each other), last 90 days. */
    fun breathingPairs(export: WhoopImport, store: DayStore, now: Moment): List<Pair<Double, Double>> = store.nights().filter { !it.isImported && it.outOfBed > now - 90 * 86400.0 }.mapNotNull { n ->
        val theirs = export.days.firstOrNull { d -> d.wakeOnset?.let { abs(it.since(n.outOfBed)) < 3600 } ?: false }?.respiratoryRate
        n.respiratoryRate?.let { own -> theirs?.let { own to it } }
    }

    /** WHOOP's strain for each full cycle and activity next to the band's load for the same hours, where it recorded at least 80 % of them. */
    fun strainPoints(export: WhoopImport, store: DayStore, person: Person, now: Moment): List<WhoopTuningFit.StrainPoint> {
        val nights = store.nights().filter { !it.isImported }.sortedBy { it.outOfBed.t }
        val all = store.nights(); val baseline = Baseline(all); val recent = now - 90 * 86400.0
        fun load(from: Moment, to: Moment): Double? {
            if (to <= from) return null
            val epochs = Epoch.build(store.records(from, to)).filter { it.start >= from && it.start < to }
            if (epochs.count { it.bpm != null } < 0.8 * to.since(from) / Epoch.LENGTH) return null
            // The usual before the night that ended in, or just before, these hours.
            val night = nights.lastOrNull { it.outOfBed <= to && to.since(it.outOfBed) < 30 * 3600 }
            val rest = night?.let { n -> Baseline(all.filter { it.outOfBed < n.outOfBed }).effortRestingHR } ?: night?.effortRestHR ?: baseline.effortRestingHR ?: 60.0
            return StrainScore.of(epochs, rest, person.age, person.female, person.zones(baseline.effortRestingHR ?: rest, person.highestSeen)).load
        }
        val days = export.days.sortedBy { it.cycleStart.t }
        val cycles = days.zipWithNext().mapNotNull { (d, next) ->
            // A cycle runs to the next one's start; the last may still be open.
            if (d.cycleStart <= recent || d.strain == null || next.cycleStart.since(d.cycleStart) >= 36 * 3600) null
            else load(d.cycleStart, next.cycleStart)?.let { WhoopTuningFit.StrainPoint(it, d.strain) }
        }
        return cycles + export.workouts.filter { it.start > recent && it.end != null && it.strain != null }.mapNotNull { w -> load(w.start, w.end!!)?.let { WhoopTuningFit.StrainPoint(it, w.strain!!) } }
    }
}
