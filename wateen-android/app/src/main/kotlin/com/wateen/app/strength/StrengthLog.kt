package com.wateen.app.strength

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import com.wateen.app.pages.Activities
import com.wateen.app.pages.Kept
import com.wateen.app.pages.ManualActivity
import com.wateen.shared.strength.*
import com.wateen.shared.time.rounded
import java.io.File
import javax.crypto.SecretKey

/** Your workouts and what you lifted (StrengthStore). */
class StrengthLog(folder: File, key: () -> SecretKey, log: (String) -> Unit, private val activities: Activities, failed: () -> Unit = {}) {
    val templates = Kept(File(folder, "workouts.sealed"), Template.serializer(), key, log, failed)
    val sessions = Kept(File(folder, "lifting.sealed"), Session.serializer(), key, log, failed)

    /** The workout under way; it stays when the page is left and drawn again. */
    var running by mutableStateOf<Session?>(null)
    private var counted: String? = null
    /** The 3, 2, 1 is shown once. */
    fun counted(s: Session) = counted == s.id
    fun count(s: Session) { counted = s.id }

    fun save(t: Template) = templates.change { all -> if (all.any { it.id == t.id }) all.map { if (it.id == t.id) t else it } else all + t }
    fun delete(t: Template) = templates.change { all -> all.filter { it.id != t.id } }
    fun delete(s: Session) { if (sessions.change { all -> all.filter { it.id != s.id } }) activities.manual.change { all -> all.filter { it.notes != tag(s) } } }
    /** Saves a finished session, and logs it as a Weightlifting activity without strain. The records it set, or null when it couldn't be saved. */
    fun finish(session: Session): List<Record>? {
        val s = session.finished() ?: return emptyList()
        val before = sessions.all
        if (!sessions.change { it + s }) return null
        activities.manual.change { it + ManualActivity(s.name, s.start, maxOf(1.0, s.minutes.rounded()), "gym", notes = tag(s)) }
        return Strength.broken(before, s)
    }
    private fun tag(s: Session) = "strength:" + s.id
}
val LocalStrength = staticCompositionLocalOf<StrengthLog> { error("no strength log") }
