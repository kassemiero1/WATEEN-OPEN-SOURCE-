package com.wateen.app.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.ShortcutInfo
import android.content.pm.ShortcutManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.os.Bundle
import android.os.SystemClock
import android.view.View
import android.widget.RemoteViews
import androidx.compose.ui.graphics.asAndroidPath
import androidx.compose.ui.graphics.vector.PathParser
import com.wateen.app.MainActivity
import com.wateen.app.R
import com.wateen.app.WateenApp
import com.wateen.app.design.Icon
import com.wateen.app.design.Words
import com.wateen.shared.health.Streak
import com.wateen.app.settings.Profile
import com.wateen.shared.faith.FastingDay
import com.wateen.shared.health.Today
import com.wateen.shared.age.WateenAgeResult
import com.wateen.shared.intake.CaffeineModel
import com.wateen.shared.intake.IntakeEntry
import com.wateen.shared.intake.doses
import com.wateen.shared.intake.on
import com.wateen.shared.intake.water
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import com.wateen.shared.time.roundedInt
import java.util.concurrent.Executors
import kotlin.math.abs
import kotlinx.coroutines.runBlocking

// The home-screen widgets (WateenWidget.swift, WateenBodyWidget.swift) and the app icon's menu (IconMenu.swift). The widgets read
// the app's own sealed data, so no copy of it is kept for them. Faces.kt draws them.

class FuelWidget : WateenWidget()
/** Today's Overview. Keeps its first name, so one already on a home screen turns into this. */
class BodyWidget : WateenWidget()
class SleepWidget : WateenWidget()
class RecoveryWidget : WateenWidget()
class StrainWidget : WateenWidget()
class RingsWidget : WateenWidget()
class AgeWidget : WateenWidget()

abstract class WateenWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) = draw(context)
    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle?) = draw(context)
    private fun draw(context: Context) { val wait = goAsync(); Widgets.update(context.applicationContext as WateenApp) { wait?.finish() } }
}

object Widgets {
    private val work = Executors.newSingleThreadExecutor()
    private val looks = mapOf(BodyWidget::class.java to Look.OVERVIEW, SleepWidget::class.java to Look.SLEEP, RecoveryWidget::class.java to Look.RECOVERY, StrainWidget::class.java to Look.STRAIN, RingsWidget::class.java to Look.RINGS, AgeWidget::class.java to Look.AGE)
    /** Wateen Age changes slowly and takes a while to work out, so once an hour is enough. */
    private var aged: Pair<Moment, WateenAgeResult?>? = null

    /** Draws the widgets that are on the home screen. Nothing is read when there are none. */
    fun update(app: WateenApp, then: () -> Unit = {}) {
        work.execute {
            try {
                val manager = AppWidgetManager.getInstance(app)
                fun on(kind: Class<*>) = manager.getAppWidgetIds(ComponentName(app, kind))
                val now = Moment.now(); val words = app.words
                /** Portrait's size: the narrowest and the tallest it gets. */
                fun each(ids: IntArray, draw: (Int, Int) -> RemoteViews) { for (id in ids) manager.getAppWidgetOptions(id).let { o ->
                    manager.updateAppWidget(id, draw(o.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH).takeIf { it > 60 } ?: 155, o.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT).takeIf { it > 60 } ?: 155)) } }
                on(FuelWidget::class.java).takeIf { it.isNotEmpty() }?.let { ids -> val all = app.food.entries.all; val p = app.profiles.read(); each(ids) { w, h -> fuel(app, words, all, p, app.choices.halfLife, now, w, h) } }
                val shown = looks.mapValues { on(it.key) }.filterValues { it.isNotEmpty() }
                if (shown.isNotEmpty()) {
                    val old = aged?.takeIf { now.since(it.first) in 0.0..3600.0 }
                    // Made-up days stay off the home screen.
                    val age = if (AgeWidget::class.java !in shown || !app.choices.ageRevealed) null else if (old != null || app.demo) old?.second else runBlocking { app.reader.healthspan(app.profiles.read(), now) }.age.also { aged = now to it }
                    val s = scores(app.realStore.lastToday, now, app.band.current.value.band.battery?.roundedInt(), app.choices::strainTarget, age)
                    for ((kind, ids) in shown) each(ids) { w, h -> face(app, words, looks.getValue(kind), s, w, h) }
                }
            } catch (e: Exception) { app.log.add("the widgets couldn't be drawn: ${e.javaClass.simpleName}") } finally { then() }
        }
    }

    /** Yesterday's recovery shouldn't read as this morning's. */
    fun scores(last: Today?, now: Moment, battery: Int?, target: (Int?) -> ClosedFloatingPointRange<Double>?, age: WateenAgeResult?): Scores {
        val cal = Cal(); val t = last?.takeIf { cal.sameDay(it.at, now) && (it.recovery != null || it.night != null || it.strain != null) } ?: return Scores(false, last != null, age = age?.age, gap = age?.gap)
        return Scores(true, true, t.recovery?.score, t.sleepPercent, t.strain?.strain, t.night?.rmssd, t.burn?.totalKcal, Streak.of(Streak.wornDays(t, cal), now, cal), battery, target(t.recovery?.score), age?.age, age?.gap)
    }

    private fun shell(context: Context, page: String, picture: Bitmap, spoken: List<String>) = RemoteViews(context.packageName, R.layout.widget_face).apply {
        setImageViewBitmap(R.id.face, picture); setContentDescription(R.id.face, spoken.joinToString(". "))
        setOnClickPendingIntent(R.id.widget, PendingIntent.getActivity(context, page.hashCode(), Intent(context, MainActivity::class.java).setAction("page/$page").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT))
    }
    private fun px(context: Context, dp: Int) = (dp * context.resources.displayMetrics.density).toDouble().roundedInt().coerceAtMost(1400)

    fun face(context: Context, w: Words, look: Look, s: Scores, width: Int, height: Int): RemoteViews {
        val f = Faces(context, w, px(context, width), px(context, height), look == Look.RINGS || (look == Look.OVERVIEW && width > height * 1.6))
        return shell(context, when (look) { Look.SLEEP -> "sleep"; Look.RECOVERY -> "recovery"; Look.STRAIN -> "strain"; Look.AGE -> "age"; else -> "" }, f.draw(look, s), f.spoken)
    }

    fun fuel(context: Context, w: Words, all: List<IntakeEntry>, p: Profile, halfLife: Double, now: Moment, width: Int, height: Int): RemoteViews {
        val today = all.on(now, Cal()); val meals = today.filter { it.kind == IntakeEntry.MEAL }; val kcal = meals.sumOf { it.amount }; val goal = maxOf(p.kcalGoal, 1.0)
        val wide = width > height * 1.6; val fast = if (wide && p.fasting(now)) p.fast(now) else null
        val f = Faces(context, w, px(context, width), px(context, height), wide)
        val picture = f.fuel(Fuel(abs(goal - kcal).roundedInt(), kcal.roundedInt() > goal.roundedInt(), minOf(1.0, kcal / goal), today.water(), maxOf(p.waterGoal, 1.0), meals.sumOf { it.protein ?: 0.0 }, maxOf(p.proteinGoal, 1.0),
            CaffeineModel(halfLife).amount(now, all.doses).roundedInt(), fast?.let { if (it.state == FastingDay.State.FASTING) "Iftar" else "Suhoor ends" }))
        return shell(context, "tab1", picture, f.spoken).apply {
            setViewVisibility(R.id.fast, if (fast == null) View.GONE else View.VISIBLE)
            // The one part that moves: Android counts it down by itself.
            if (fast != null) f.countdown().let { r ->
                setInt(R.id.widget, "setLayoutDirection", if (w.arabic) View.LAYOUT_DIRECTION_RTL else View.LAYOUT_DIRECTION_LTR)
                setViewPadding(R.id.fast, if (w.arabic) r.right else 0, r.top, if (w.arabic) 0 else r.right, r.bottom); setChronometer(R.id.fastLeft, SystemClock.elapsedRealtime() + (fast.nextChange.since(now) * 1000).toLong(), null, true)
            }
        }
    }

    /** Press and hold on the app icon: Start activity and Sleep planner, as WHOOP's. Its Start Sleep is left out: Wateen finds your sleep by itself. */
    fun iconMenu(context: Context, w: Words) {
        fun item(id: String, page: String, name: String, icon: Icon) = ShortcutInfo.Builder(context, id).setShortLabel(w.tr(name)).setIcon(android.graphics.drawable.Icon.createWithAdaptiveBitmap(
            Bitmap.createBitmap(216, 216, Bitmap.Config.ARGB_8888).also { b -> Canvas(b).run {
                drawColor(0xFF000000.toInt()); translate(66f, 66f); scale(3.5f, 3.5f)
                drawPath(PathParser().parsePathString(icon.fill.ifEmpty { icon.line }).toPath().asAndroidPath(), Paint(Paint.ANTI_ALIAS_FLAG).apply { color = -1; if (icon.fill.isEmpty()) { style = Paint.Style.STROKE; strokeWidth = 1.8f } })
            } })).setIntent(Intent(context, MainActivity::class.java).setAction("page/$page").addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)).build()
        context.getSystemService(ShortcutManager::class.java)?.dynamicShortcuts = listOf(item("activity", "live", "Start activity", Icon.STOPWATCH), item("planner", "alarm", "Sleep planner", Icon.MOON))
    }
}
