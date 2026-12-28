package com.wateen.app

import com.wateen.app.food.FoodLog
import com.wateen.shared.intake.*
import com.wateen.shared.time.Moment
import java.nio.file.Files
import javax.crypto.spec.SecretKeySpec
import org.junit.Assert.*
import org.junit.Test

class FoodEditTest {
    private val folder = Files.createTempDirectory("edit").toFile()
    private val told = mutableListOf<Pair<IntakeEntry?, IntakeEntry?>>()
    private fun log() = FoodLog(folder, { SecretKeySpec(ByteArray(32), "AES") }, { error(it) }) { a, r -> told += a to r }
    private val noon = Moment(1_797_930_000.0)

    @Test fun editingAMealPutsTheNewOneInItsPlace() {
        val food = log(); food.meal("Kabsa", 600.0, 30.0, 70.0, 20.0, noon); food.water(250.0, noon + 60.0); val e = food.entries.all.first { it.kind == IntakeEntry.MEAL }
        food.replace(e, Draft(noon - 3600.0, "كبسة", kcal = 700.0, protein = 35.0), "كبسة")
        val saved = log().entries.all
        assertEquals(2, saved.size); val n = saved.single { it.kind == IntakeEntry.MEAL }
        assertEquals("Kabsa", n.label); assertEquals(700.0, n.amount, 0.0); assertEquals(35.0, n.protein!!, 0.0); assertNull(n.fat); assertEquals(noon - 3600.0, n.date)
        assertEquals(n to e, told.last())
        food.replace(n, Draft(noon, "Rice", kcal = 300.0), "Kabsa"); assertEquals("Rice", log().entries.all.single { it.kind == IntakeEntry.MEAL }.label)
    }
    @Test fun eatingAgainLogsTheMealAndItsCaffeine() {
        val food = log(); food.meal("Latte", 150.0, 8.0, 12.0, 6.0, noon); food.caffeine(75.0, "Latte", noon)
        food.again(food.entries.all.again(noon + 60.0).single(), noon + 3600.0)
        assertEquals(4, log().entries.all.size); assertEquals(150.0, log().doses.sumOf { it.milligrams }, 0.0)
    }
}
