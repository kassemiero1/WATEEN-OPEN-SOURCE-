package com.wateen.app.intro

import com.wateen.app.age.OrbLook

/** What stands under an orb. */
sealed interface Under {
    data object Nothing : Under
    /** Younger to older, marked at 0...1. */
    class Gap(val place: Double) : Under
    /** Pace of aging, -1 to 3. */
    class Pace(val pace: Double) : Under
}

class IntroCard private constructor(val scene: String?, val orb: OrbLook?, val under: Under, val title: String, val body: String?) {
    constructor(scene: String, title: String, body: String? = null) : this(scene, null, Under.Nothing, title, body)
    constructor(orb: OrbLook, under: Under, title: String, body: String) : this(null, orb, under, title, body)
}

/** Feature introductions: Wateen's own words under pictures drawn live. Shown once per feature; the info button replays them. */
enum class IntroSet(val colors: Pair<Int, Int>, val title: String, val last: String, val cards: List<IntroCard>) {
    SP(0x6F8BFF to 0xFFC45A, "Sleep planner", "Get started", listOf(
        IntroCard("sp1", "Create an alarm schedule with Sleep Planner"),
        IntroCard("sp2", "Make different schedules for different days"),
        IntroCard("sp4", "Set your wake time from your sleep goal"),
        IntroCard("sp5", "Double-tap your band to turn the alarm off"),
        IntroCard("sp8", "Improve your sleep consistency and performance", "An alarm schedule helps Sleep Planner learn your routine, so bedtime tips and consistency get better."),
    )),
    JR(0xA06BFF to 0xFF7BD0, "Journal", "Add first entry", listOf(
        IntroCard("j1", "Welcome to your Daily Journal"),
        IntroCard("j2", "Track your habits to see how they affect you"),
        IntroCard("j5", "See patterns appear as you track your habits over time."),
        IntroCard("j6", "Let's add your first journal entry", "Log it as it happens, or look back the next day. Whatever works for you."),
    )),
    ST(0x7D8CFF to 0x4AD6FF, "Strength trainer", "Done", listOf(
        IntroCard("st1", "Welcome to Strength Trainer", "Log every set as you lift and see your strength grow, workout by workout."),
        IntroCard("st2", "Strain stays heart-based", "Wateen's Strain comes from your heart rate on the band. Logging sets doesn't change it, so Strain means the same thing every day."),
        IntroCard("st3", "Track every set", "Weight, reps and a rest timer between sets. Wateen fills in last time's weights so you know what to beat."),
        IntroCard("st4", "Visualize your training journey", "Weekly volume, personal records and every workout you finish, kept on this iPhone."),
        IntroCard("st5", "Let's start lifting!", "Open Strength Trainer while you train so every set is logged."),
    )),
    SM(0x35C8E0 to 0x7FF0D0, "Stress monitor", "Let's go", listOf(
        IntroCard("sm1", "Welcome to Stress Monitor", "See how your body responds to stress, and use breathing to take back control of body and mind."),
        IntroCard("sm2", "Your stress score", "It shows how stressed your body is right now. Stress isn't always bad: low stress helps you relax, and high stress can lift your performance."),
        IntroCard("sm3", "Watch your stress", "Follow how body and mind connect, and spot what sets your stress off."),
        IntroCard("sm4", "Try breathing exercises", "Breathing can raise or lower your stress. Practice often to handle stress better."),
        IntroCard("sm5", "Daily stress summary", "Every evening Wateen sums up your day's stress, so you see what affects you and can act with breathing."),
        IntroCard(OrbLook.onTrack, Under.Nothing, "Let's go!", "Now you know the basics. Let's explore Stress Monitor."),
    )),
    CO(0x8A6BFF to 0x3FA9FF, "Coach", "Done", listOf(
        IntroCard("co1", "Hey! I'm here to make sense of your data and guide you toward your goals. I remember what you share, so my advice keeps getting better."),
        IntroCard("co2", "Tap the + button to send a photo or start a new chat."),
        IntroCard("co3", "There are two ways to talk to me, and you can switch anytime. Type, just like a normal chat…"),
        IntroCard("co4", "…or speak out loud and I'll turn it into text."),
        IntroCard("co5", "I learn from our chats. You'll find them all in History, at the top."),
    )),
    CM(0xA06BFF to 0x3FA9FF, "Coach memory", "View my memory", listOf(
        IntroCard("cm1", "Your life changes. Your coaching should too.", "Wateen now learns your goals, routine and health, so check-ins and advice fit you when it matters."),
        IntroCard("cm2", "Tell Wateen what's going on.", "Add updates about your goals, routine or health anytime. The more Wateen knows, the better it guides you."),
        IntroCard("cm3", "You're always in control.", "See what Wateen knows about you and change it anytime. Fix what's wrong, and your coaching follows."),
    )),
    HC(0xFF6FA3 to 0xFFC45A, "Cycle insights", "Done", listOf(
        IntroCard("hc1", "Feel in tune with your body", "Get guidance that follows your cycle and hormonal changes, so you work with your body, not against it."),
        IntroCard("hc2", "You control your data", "Your health data is private. You can see or delete it anytime."),
        IntroCard("hc3", "Your cycle tells a story", "See how your symptoms, cycle and body data connect, and feel in control of your hormonal health."),
        IntroCard("hc4", "A deeper connection to your body starts today", "Track your cycle, log symptoms and spot patterns. Wateen is with you every step."),
    )),
    SV(0x4AA8FF to 0x19EC8A, "Strain & recovery", "Got it", listOf(
        IntroCard("sv1", "Recovery: how ready you are", "Each morning Wateen scores how ready your body is, from 0 to 100%, in green, yellow or red."),
        IntroCard("sv2", "Strain: how hard you worked", "Strain measures how hard your heart worked on a 0 to 21 scale, for your whole day and each activity."),
        IntroCard("sv3", "Balance the two", "On green days your body can take more Strain. On red days, go easier. It is always your choice."),
        IntroCard("sv4", "Your daily Strain target", "Each day Wateen suggests a Strain range that fits your Recovery, so effort and rest stay balanced."),
    )),
    LB(0x2FE0A0 to 0x4AA8FF, "Lab", "Done", listOf(
        IntroCard("lb1", "Welcome to Lab", "Lab is where Wateen tests itself: its scores, your band data, and how they compare to Whoop."),
        IntroCard("lb2", "Scores bake-off", "Wateen runs many scoring versions on your nights and keeps the one closest to Whoop on nights it hasn't seen."),
        IntroCard("lb3", "Wateen vs Whoop", "See last night's sleep, HRV and heart rate from both apps, side by side."),
        IntroCard("lb4", "Your data, yours to keep", "Look at raw band data, import your Whoop export, or back up everything to a file."),
    )),
    NU(0xFF9250 to 0xFFC45A, "Nutrition", "Done", listOf(
        IntroCard("nu1", "Welcome to Nutrition", "Log what you eat and see how food affects your sleep and recovery."),
        IntroCard("nu2", "Snap or scan", "Take a photo of your meal or scan a barcode. Wateen knows Saudi foods and brands."),
        IntroCard("nu3", "Your daily targets", "Calories and protein set from your goal: lose, keep or gain."),
        IntroCard("nu4", "Food meets recovery", "Over time, see which meals help or hurt your sleep and recovery."),
    )),
    RA(0xF0A94A to 0xFFD98A, "Ramadan mode", "Done", listOf(
        IntroCard("ra1", "Ramadan mode", "Wateen adjusts to fasting days, late meals and short nights."),
        IntroCard("ra2", "Your times, your plan", "Set your suhoor and iftar times. Wateen plans your sleep and meals around them."),
        IntroCard("ra3", "Fair scores while fasting", "Sleep and recovery tips account for fasting, so a short night isn't treated like a bad one."),
    )),
    IX(0x7D8CFF to 0x19EC8A, "Import Whoop export", "Import", listOf(
        IntroCard("im1", "Bring your Whoop history", "Import your Whoop data export so Wateen starts with your past, not from zero."),
        IntroCard("im2", "Ask Whoop for your file", "In the Whoop app, open App settings, then Data export. Whoop emails you a file."),
        IntroCard("im3", "Pick the file", "Save the file from the email, then pick it here. Your data stays on your phone."),
    )),
    WA(0xC23BE0 to 0xFF8FA0, "Wateen Age", "Done", listOf(
        IntroCard("wa1", "Meet your Wateen Age", "It reads your sleep, activity and fitness together, then says how old your habits make your body look."),
        IntroCard(OrbLook.locked, Under.Nothing, "Most of it is in your hands", "Your birthday keeps coming, but the way you sleep, move and train can pull your Wateen Age the other way."),
        IntroCard(OrbLook.younger, Under.Gap(0.14), "Green: younger", "Your habits are taking years off. Keep doing what works."),
        IntroCard(OrbLook.onTrack, Under.Gap(0.42), "Blue: on track", "Your Wateen Age matches your real age. You're meeting the guidelines for long-term health."),
        IntroCard(OrbLook.older, Under.Gap(0.86), "Gold: older", "Some habits are adding years. The page shows which ones, and how much each one adds."),
        IntroCard("wa2", "Pace of Aging", "Wateen Age is where you stand. Pace of Aging is where you're heading, from your last 30 days."),
        IntroCard(OrbLook.hidden, Under.Pace(-1.0), "Slow and smooth", "Below 1.0x, your last month is better than your last six. The orb turns round and calm."),
        IntroCard(OrbLook.hidden, Under.Pace(1.0), "Steady", "At 1.0x, you're aging one year for every year that passes."),
        IntroCard(OrbLook.hidden, Under.Pace(3.0), "Fast and restless", "Above 1.0x, your last month is behind your last six. The edge gets rougher, so you'll see it before you read it."),
    )),
    TD(0x4AA8FF to 0x19EC8A, "Home", "Let's go", listOf(
        IntroCard("td1", "Your day at a glance", "How you slept, how ready you are and how hard you've pushed, in three rings."),
        IntroCard("td2", "Swipe through your cards", "Each card picks out something worth knowing today. Swipe to see the next one."),
        IntroCard("td3", "Go back to any day", "Use the arrows at the top to see an earlier day. Tap a ring or a card to see more."),
    )),
    RC(0x19EC8A to 0x4AA8FF, "Recovery", "Done", listOf(
        IntroCard("rc1", "How ready is your body?", "Every morning Wateen reads your HRV, resting heart rate and sleep, and turns them into one score."),
        IntroCard("rc2", "Compared only with you", "Your numbers are set against your own usual, never against other people."),
        IntroCard("rc3", "Green, yellow, red", "Green means your body can take more today. Yellow is steady. Red means go easier and rest."),
    )),
    SL(0x6F8BFF to 0xB08CFF, "Sleep", "Done", listOf(
        IntroCard("sl1", "How did you sleep?", "Wear the band to bed. In the morning this page shows how long you slept, and how well."),
        IntroCard("sl2", "Your night, stage by stage", "See when you were awake, and how much light, deep and REM sleep you got."),
        IntroCard("sl3", "Your need changes every night", "A hard day or a short night raises it, and a nap lowers it. Wateen works out what you need tonight."),
    )),
    VI(0xFF6F7D to 0x4AA8FF, "Vitals", "Done", listOf(
        IntroCard("vi1", "Your overnight vitals", "Breathing rate, resting heart rate, HRV and skin temperature, measured while you sleep."),
        IntroCard("vi2", "Your own normal range", "Each one is shown against the range your body usually stays in."),
        IntroCard("vi3", "Spot a change early", "When a number leaves your range, it stands out here. One odd night can happen, so look for a few in a row."),
    )),
    TR(0xA06BFF to 0x4AD6FF, "Trends", "Done", listOf(
        IntroCard("tr1", "See the bigger picture", "Your numbers over weeks and months, not only today."),
        IntroCard("tr2", "Look for direction", "Single days go up and down. What matters is where the line is heading."),
        IntroCard("tr3", "Your bests and lows", "Highlights picks out days like your best recovery, longest sleep and highest strain."),
    )),
    HE(0x19EC8A to 0x4AA8FF, "Health", "Done", listOf(
        IntroCard("he1", "Everything your band measures", "Sleep, recovery, strain, stress and vitals, together in one place."),
        IntroCard("he2", "Every row opens its own page", "Tap one to see your numbers, your usual, and what they mean."),
        IntroCard("he3", "For wellness, not diagnosis", "Wateen isn't a medical device. If something feels wrong, see a doctor."),
    )),
    ;

    val seen get() = "intro3.seen." + name.lowercase()
}
