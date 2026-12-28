package com.wateen.app.profile

import android.content.Context
import android.graphics.Bitmap
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.graphics.rememberGraphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import com.wateen.app.band.BandStore
import com.wateen.app.pages.Activities
import com.wateen.app.pages.ActivityType
import com.wateen.app.pages.shareFile
import com.wateen.app.settings.Choices
import com.wateen.shared.age.WateenAgeResult
import com.wateen.shared.health.Achievements
import com.wateen.shared.health.Badge
import com.wateen.shared.health.LoggedType
import com.wateen.shared.health.StreakMilestones
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File

/** Works the achievements out again, and remembers which ones were celebrated. */
class MedalCenter(private val store: BandStore?, private val choices: Choices, private val activities: Activities, private val journal: () -> List<Moment> = { emptyList() }) {
    var all by mutableStateOf(Achievements.NONE); private set

    suspend fun refresh(age: WateenAgeResult?, types: List<ActivityType>, now: Moment) {
        if (store == null) return // demo mode
        val byId = types.associateBy { it.id }; val byName = types.associateBy { it.name }
        fun typed(t: ActivityType?, at: Moment) = t?.let { LoggedType(it.id, it.name, it.symbol, at) }
        val named = activities.names.all.associateBy { it.minute }
        val done = activities.manual.all.mapNotNull { typed(byId[it.type] ?: byName[it.name], it.start) } +
            activities.log.all.mapNotNull { e -> named[(e.start.t / 60).toLong()]?.let { typed(byId[it.type] ?: byName[it.name], e.start) } }
        all = withContext(Dispatchers.Default) { Achievements.of(store.nights(), store.days(), choices.sleepNeed, done, journal(), choices.breathSessions, age, now, Cal()) }
    }

    /** A streak milestone reached and not shown yet. */
    fun milestone() = StreakMilestones.due(all.streak, choices.streakCelebrated)
    fun shown(milestone: Int) { choices.streakCelebrated = milestone }

    /** Achievements earned since the last look, at most three. */
    fun news(): List<Badge> {
        if (all.badges.isEmpty()) return emptyList()
        val (new, seen) = all.news(choices.celebrated)
        if (seen != choices.celebrated) choices.celebrated = seen
        return new
    }
    fun shown(b: Badge) { choices.celebrated = Achievements.mark(choices.celebrated.orEmpty(), listOf(b)) }
}

/** Draws [badge]'s card out of sight, three times its size, and shares the picture. */
@Composable
fun BadgeShare(badge: Badge?, done: () -> Unit) {
    if (badge == null) return
    val context = LocalContext.current; val layer = rememberGraphicsLayer()
    CompositionLocalProvider(LocalDensity provides Density(3f, 1f)) {
        Box(Modifier.size(0.dp)) { Box(Modifier.requiredSize(360.dp, 480.dp).offset((-2000).dp).drawWithContent { layer.record(size = IntSize(1080, 1440)) { this@drawWithContent.drawContent() } }) { BadgeCard(badge) } }
    }
    LaunchedEffect(badge) {
        repeat(3) { withFrameNanos {} }
        val picture = layer.toImageBitmap().asAndroidBitmap()
        val file = withContext(Dispatchers.IO) { save(context, picture) }
        shareFile(context, file, "image/png")
        done()
    }
}

private fun save(context: Context, b: Bitmap): File = File(File(context.cacheDir, "shared").apply { mkdirs() }, "Wateen achievement.png").also { f ->
    f.outputStream().use { (if (b.config == Bitmap.Config.HARDWARE) b.copy(Bitmap.Config.ARGB_8888, false) else b).compress(Bitmap.CompressFormat.PNG, 100, it) }
}
