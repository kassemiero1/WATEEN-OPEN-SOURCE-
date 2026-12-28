package com.wateen.app.settings

import com.wateen.app.band.SealedList
import com.wateen.app.band.dataKey
import com.wateen.app.band.keystoreKey
import com.wateen.shared.age.Sex
import com.wateen.shared.health.Person
import com.wateen.shared.intake.ActivityLevel
import com.wateen.shared.intake.EnergyTarget
import com.wateen.shared.intake.WeightGoal
import com.wateen.shared.faith.FastingDay
import com.wateen.shared.faith.HijriDate
import com.wateen.shared.faith.SunTimes
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import java.io.File
import javax.crypto.SecretKey
import kotlin.time.Instant
import kotlinx.datetime.toLocalDateTime
import kotlinx.serialization.Serializable

/** What setup asks (SettingsKey on the iPhone, with its starting values and saved words). */
@Serializable
data class Profile(
    val name: String = "", val sex: String = "unset", val birthYear: Int = 1995, val heightCm: Double = 175.0, val weightKg: Double = 75.0,
    val cycle: Boolean = false, val caffeine: Boolean = true, val hijri: Boolean = true, val ramadan: String = "automatic",
    val waterGoal: Double = 2500.0, val kcalGoal: Double = 2300.0, val proteinGoal: Double = 140.0, val carbsGoal: Double = 260.0, val fatGoal: Double = 75.0,
    val activity: String = ActivityLevel.MODERATE.key, val weightGoal: String = WeightGoal.MAINTAIN.key,
    /** Days to move the Hijri date for a local moon sighting. */
    val hijriShift: Int = 0,
    /** Minutes after midnight; -1 is not set (4:50, and sunset in Riyadh). */
    val suhoorEnd: Int = -1, val iftar: Int = -1,
    val cycleSetUp: Boolean = false, val contraception: String = "none", val cycleGoals: String = "", val cycleSymptoms: String = "", val periodLength: Int = 5, val cycleLength: Int = 28,
) {
    val woman get() = sex == "woman"
    val level get() = ActivityLevel.entries.firstOrNull { it.key == activity } ?: ActivityLevel.MODERATE
    val goal get() = WeightGoal.entries.firstOrNull { it.key == weightGoal } ?: WeightGoal.MAINTAIN
    fun hijri(now: Moment) = HijriDate.of(now, hijriShift)
    val suhoorEndMinutes get() = if (suhoorEnd >= 0) suhoorEnd else 4 * 60 + 50
    fun iftarMinutes(now: Moment, cal: Cal = Cal()) = if (iftar >= 0) iftar else SunTimes.of(now, SunTimes.RIYADH, cal).sunset?.let(cal::minuteOfDay) ?: (17 * 60 + 45)
    fun fast(now: Moment, cal: Cal = Cal()) = FastingDay.of(now, suhoorEndMinutes, iftarMinutes(now, cal), cal)
    /** Ramadan mode is showing. After iftar on the last day the next morning is Eid, so it isn't. */
    fun fasting(now: Moment, cal: Cal = Cal()): Boolean = when (ramadan) {
        "on" -> true; "off" -> false
        else -> hijri(now).isRamadan && fast(now, cal).let { it.state == FastingDay.State.FASTING || HijriDate.of(it.fastStart, hijriShift, cal).isRamadan }
    }
    fun age(now: Moment) = maxOf(14, Instant.fromEpochSeconds(now.t.toLong()).toLocalDateTime(Cal().zone).year - birthYear)
    fun person(now: Moment, highestSeen: Double?) = Person(age(now), woman, weightKg, heightCm, highestSeen = highestSeen)
    fun target(now: Moment) = EnergyTarget.of(if (woman) Sex.FEMALE else Sex.MALE, age(now), heightCm, weightKg, level, goal)
    fun withTarget(now: Moment) = target(now).let { copy(kcalGoal = it.kcal, proteinGoal = it.proteinG, carbsGoal = it.carbsG, fatGoal = it.fatG) }
}

/** The profile, sealed like the band's data but in its own folder, so erasing band data keeps it. */
class ProfileStore(private val folder: File, private val log: (String) -> Unit = {}, private val master: () -> SecretKey = ::keystoreKey) {
    private val key by lazy { folder.mkdirs(); dataKey(folder, master) }
    private val list = SealedList(File(folder, "profile.sealed"), Profile.serializer(), { key }, log)
    fun read(): Profile = list.read().lastOrNull() ?: Profile()
    /** False when it couldn't be saved. */
    fun save(p: Profile): Boolean = list.change { listOf(p) }
}
