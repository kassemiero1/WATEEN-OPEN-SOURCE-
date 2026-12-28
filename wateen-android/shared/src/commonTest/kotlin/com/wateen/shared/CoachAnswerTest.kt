package com.wateen.shared

import com.wateen.shared.ai.*
import kotlin.test.*

class CoachAnswerTest {
    @Test fun numbersComeInTheOrderOfTheAnswer() {
        assertEquals(listOf(CoachNumber.SLEEP, CoachNumber.RECOVERY), CoachAnswer.numbers("You slept **7 h 34 min** and your Recovery is **84%**. Sleep helped."))
        assertEquals(listOf(CoachNumber.HRV, CoachNumber.RESTING_HR), CoachAnswer.numbers("HRV is up, resting heart rate is down."))
        assertEquals(emptyList(), CoachAnswer.numbers("The restraint and constraints are yours."))
        assertEquals(listOf(CoachNumber.SLEEP, CoachNumber.RECOVERY, CoachNumber.HRV), CoachAnswer.numbers("نمت 7 ساعات وتعافيك 84% لأن تقلّب النبض أعلى."))
        assertEquals(listOf(CoachNumber.STRAIN), CoachAnswer.numbers("إجهادك اليوم 8.4"))
    }
    private fun laid(s: String) = CoachAnswer.arrange(CoachBlock.parse(s))
    @Test fun aShortFirstSentenceIsTheHeadline() {
        assertEquals(listOf(CoachBlock.Heading("A good night."), CoachBlock.Paragraph("You slept 7.5 hours.")), laid("A good night. You slept 7.5 hours."))
        assertEquals(listOf<CoachBlock>(CoachBlock.Paragraph("You slept 7.5 hours.")), laid("You slept 7.5 hours."))
        assertEquals(1, laid("This first sentence is much too long to be a headline here. So it stays.").size)
        assertEquals(1, laid("You **slept. Very** well today.").size)
        assertEquals(CoachBlock.Heading("ليلة جيدة."), laid("ليلة جيدة. نمت 7 ساعات.")[0])
    }
    @Test fun pointsAreNumberedAndEachListStartsAgain() {
        val b = laid("## Today\n- Walk\n- Rest\n\nThen\n- Sleep\n\nAnd\n3. Third")
        assertEquals(listOf("1", "2", "1", "3"), b.filterIsInstance<CoachBlock.Bullet>().map { it.mark })
    }
    @Test fun numbersGoBeforeTheSecondHeading() {
        assertEquals(2, CoachAnswer.numbersAt(laid("A good night. You slept.\n\n## What helps\n- Walk")))
        assertEquals(1, CoachAnswer.numbersAt(laid("Fine")))
        assertEquals(0, CoachAnswer.numbersAt(emptyList()))
    }
    @Test fun questionsFitTheDay() {
        assertEquals(listOf("How hard should I train today?", "When should I stop caffeine?", "What should I eat tonight?"), CoachAnswer.topics(84, 1.0, 454.0).map { it.question })
        assertEquals(listOf("Why is my recovery low today?", "How can I calm my body down?", "I slept badly. What should I do today?"), CoachAnswer.topics(20, 2.1, 200.0).map { it.question })
        assertEquals(3, CoachAnswer.topics(null, null, null, 4).size); assertEquals(4, CoachAnswer.topics(84, 1.0, 454.0, 4).size)
    }
    @Test fun nextQuestionsAreNotAskedAgain() {
        assertEquals(listOf("How can I sleep better tonight?", "What moved my recovery today?"), CoachAnswer.next("You slept well and your recovery is 84%."))
        assertEquals(listOf("When should I go to bed?"), CoachAnswer.next("You slept well.", listOf("How can I sleep better tonight?")::contains))
        assertEquals(2, CoachAnswer.next("Hello").size)
    }
}
