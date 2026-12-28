import SwiftUI

// MARK: - Feature intros: Wateen's own words under pictures the app draws live
// (IntroScenes). Shown once per feature; the info button replays them.

struct IntroCard {
    enum Art {
        /// One of the moving pictures in IntroScenes.
        case scene(String)
        /// Wateen Age's own orb, with a scale under it or not.
        case orb(OrbLook, Scale)
    }
    enum Scale {
        case none
        /// Younger to older, marked at 0...1.
        case gap(Double)
        /// Pace of aging, -1 to 3.
        case pace(Double)
    }
    let art: Art
    let title: String
    var body: String? = nil
}

enum IntroSet: String, CaseIterable, Identifiable {
    case sp, jr, st, sm, co, cm, hc, sv, lb, nu, ra, ix, wa, td, rc, sl, vi, tr, he
    var id: String { rawValue }
    var seenKey: String { "intro3.seen." + rawValue }
    /// Settings: every introduction shows once more.
    static func showAgain() { for s in allCases { UserDefaults.standard.removeObject(forKey: s.seenKey) } }

    /// The feature's two colours.
    var colors: (Int, Int) {
        switch self {
        case .sp: (0x6F8BFF, 0xFFC45A)
        case .jr: (0xA06BFF, 0xFF7BD0)
        case .st: (0x7D8CFF, 0x4AD6FF)
        case .sm: (0x35C8E0, 0x7FF0D0)
        case .co: (0x8A6BFF, 0x3FA9FF)
        case .cm: (0xA06BFF, 0x3FA9FF)
        case .hc: (0xFF6FA3, 0xFFC45A)
        case .sv: (0x4AA8FF, 0x19EC8A)
        case .lb: (0x2FE0A0, 0x4AA8FF)
        case .nu: (0xFF9250, 0xFFC45A)
        case .ra: (0xF0A94A, 0xFFD98A)
        case .ix: (0x7D8CFF, 0x19EC8A)
        case .wa: (0xC23BE0, 0xFF8FA0)
        case .td: (0x4AA8FF, 0x19EC8A)
        case .rc: (0x19EC8A, 0x4AA8FF)
        case .sl: (0x6F8BFF, 0xB08CFF)
        case .vi: (0xFF6F7D, 0x4AA8FF)
        case .tr: (0xA06BFF, 0x4AD6FF)
        case .he: (0x19EC8A, 0x4AA8FF)
        }
    }

    var title: String {
        switch self {
        case .sp: "Sleep planner"
        case .jr: "Journal"
        case .st: "Strength trainer"
        case .sm: "Stress monitor"
        case .co: "Coach"
        case .cm: "Coach memory"
        case .hc: "Cycle insights"
        case .sv: "Strain & recovery"
        case .lb: "Lab"
        case .nu: "Nutrition"
        case .ra: "Ramadan mode"
        case .ix: "Import Whoop export"
        case .wa: "Wateen Age"
        case .td: "Home"
        case .rc: "Recovery"
        case .sl: "Sleep"
        case .vi: "Vitals"
        case .tr: "Trends"
        case .he: "Health"
        }
    }

    /// Label on the last card's button.
    var lastLabel: String {
        switch self {
        case .sp: "Get started"
        case .jr: "Add first entry"
        case .st: "Done"
        case .sm: "Let's go"
        case .co: "Done"
        case .cm: "View my memory"
        case .hc: "Done"
        case .sv: "Got it"
        case .lb: "Done"
        case .nu: "Done"
        case .ra: "Done"
        case .ix: "Import"
        case .wa: "Done"
        case .td: "Let's go"
        case .rc: "Done"
        case .sl: "Done"
        case .vi: "Done"
        case .tr: "Done"
        case .he: "Done"
        }
    }

    var cards: [IntroCard] {
        switch self {
        case .sp: return [
            .init(art: .scene("sp1"), title: "Create an alarm schedule with Sleep Planner"),
            .init(art: .scene("sp2"), title: "Make different schedules for different days"),
            .init(art: .scene("sp4"), title: "Set your wake time from your sleep goal"),
            .init(art: .scene("sp5"), title: "Double-tap your band to turn the alarm off"),
            .init(art: .scene("sp8"), title: "Improve your sleep consistency and performance", body: "An alarm schedule helps Sleep Planner learn your routine, so bedtime tips and consistency get better.")
        ]
        case .jr: return [
            .init(art: .scene("j1"), title: "Welcome to your Daily Journal"),
            .init(art: .scene("j2"), title: "Track your habits to see how they affect you"),
            .init(art: .scene("j5"), title: "See patterns appear as you track your habits over time."),
            .init(art: .scene("j6"), title: "Let's add your first journal entry", body: "Log it as it happens, or look back the next day. Whatever works for you.")
        ]
        case .st: return [
            .init(art: .scene("st1"), title: "Welcome to Strength Trainer", body: "Log every set as you lift and see your strength grow, workout by workout."),
            .init(art: .scene("st2"), title: "Strain stays heart-based", body: "Wateen's Strain comes from your heart rate on the band. Logging sets doesn't change it, so Strain means the same thing every day."),
            .init(art: .scene("st3"), title: "Track every set", body: "Weight, reps and a rest timer between sets. Wateen fills in last time's weights so you know what to beat."),
            .init(art: .scene("st4"), title: "Visualize your training journey", body: "Weekly volume, personal records and every workout you finish, kept on this iPhone."),
            .init(art: .scene("st5"), title: "Let's start lifting!", body: "Open Strength Trainer while you train so every set is logged.")
        ]
        case .sm: return [
            .init(art: .scene("sm1"), title: "Welcome to Stress Monitor", body: "See how your body responds to stress, and use breathing to take back control of body and mind."),
            .init(art: .scene("sm2"), title: "Your stress score", body: "It shows how stressed your body is right now. Stress isn't always bad: low stress helps you relax, and high stress can lift your performance."),
            .init(art: .scene("sm3"), title: "Watch your stress", body: "Follow how body and mind connect, and spot what sets your stress off."),
            .init(art: .scene("sm4"), title: "Try breathing exercises", body: "Breathing can raise or lower your stress. Practice often to handle stress better."),
            .init(art: .scene("sm5"), title: "Daily stress summary", body: "Every evening Wateen sums up your day's stress, so you see what affects you and can act with breathing."),
            .init(art: .orb(.onTrack, .none), title: "Let's go!", body: "Now you know the basics. Let's explore Stress Monitor.")
        ]
        case .co: return [
            .init(art: .scene("co1"), title: "Hey! I'm here to make sense of your data and guide you toward your goals. I remember what you share, so my advice keeps getting better."),
            .init(art: .scene("co2"), title: "Tap the + button to send a photo or start a new chat."),
            .init(art: .scene("co3"), title: "There are two ways to talk to me, and you can switch anytime. Type, just like a normal chat…"),
            .init(art: .scene("co4"), title: "…or speak out loud and I'll turn it into text."),
            .init(art: .scene("co5"), title: "I learn from our chats. You'll find them all in History, at the top.")
        ]
        case .cm: return [
            .init(art: .scene("cm1"), title: "Your life changes. Your coaching should too.", body: "Wateen now learns your goals, routine and health, so check-ins and advice fit you when it matters."),
            .init(art: .scene("cm2"), title: "Tell Wateen what's going on.", body: "Add updates about your goals, routine or health anytime. The more Wateen knows, the better it guides you."),
            .init(art: .scene("cm3"), title: "You're always in control.", body: "See what Wateen knows about you and change it anytime. Fix what's wrong, and your coaching follows.")
        ]
        case .hc: return [
            .init(art: .scene("hc1"), title: "Feel in tune with your body", body: "Get guidance that follows your cycle and hormonal changes, so you work with your body, not against it."),
            .init(art: .scene("hc2"), title: "You control your data", body: "Your health data is private. You can see or delete it anytime."),
            .init(art: .scene("hc3"), title: "Your cycle tells a story", body: "See how your symptoms, cycle and body data connect, and feel in control of your hormonal health."),
            .init(art: .scene("hc4"), title: "A deeper connection to your body starts today", body: "Track your cycle, log symptoms and spot patterns. Wateen is with you every step.")
        ]
        case .sv: return [
            .init(art: .scene("sv1"), title: "Recovery: how ready you are", body: "Each morning Wateen scores how ready your body is, from 0 to 100%, in green, yellow or red."),
            .init(art: .scene("sv2"), title: "Strain: how hard you worked", body: "Strain measures how hard your heart worked on a 0 to 21 scale, for your whole day and each activity."),
            .init(art: .scene("sv3"), title: "Balance the two", body: "On green days your body can take more Strain. On red days, go easier. It is always your choice."),
            .init(art: .scene("sv4"), title: "Your daily Strain target", body: "Each day Wateen suggests a Strain range that fits your Recovery, so effort and rest stay balanced.")
        ]
        case .lb: return [
            .init(art: .scene("lb1"), title: "Welcome to Lab", body: "Lab is where Wateen tests itself: its scores, your band data, and how they compare to Whoop."),
            .init(art: .scene("lb2"), title: "Scores bake-off", body: "Wateen runs many scoring versions on your nights and keeps the one closest to Whoop on nights it hasn't seen."),
            .init(art: .scene("lb3"), title: "Wateen vs Whoop", body: "See last night's sleep, HRV and heart rate from both apps, side by side."),
            .init(art: .scene("lb4"), title: "Your data, yours to keep", body: "Look at raw band data, import your Whoop export, or back up everything to a file.")
        ]
        case .nu: return [
            .init(art: .scene("nu1"), title: "Welcome to Nutrition", body: "Log what you eat and see how food affects your sleep and recovery."),
            .init(art: .scene("nu2"), title: "Snap or scan", body: "Take a photo of your meal or scan a barcode. Wateen knows Saudi foods and brands."),
            .init(art: .scene("nu3"), title: "Your daily targets", body: "Calories and protein set from your goal: lose, keep or gain."),
            .init(art: .scene("nu4"), title: "Food meets recovery", body: "Over time, see which meals help or hurt your sleep and recovery.")
        ]
        case .ra: return [
            .init(art: .scene("ra1"), title: "Ramadan mode", body: "Wateen adjusts to fasting days, late meals and short nights."),
            .init(art: .scene("ra2"), title: "Your times, your plan", body: "Set your suhoor and iftar times. Wateen plans your sleep and meals around them."),
            .init(art: .scene("ra3"), title: "Fair scores while fasting", body: "Sleep and recovery tips account for fasting, so a short night isn't treated like a bad one.")
        ]
        case .ix: return [
            .init(art: .scene("im1"), title: "Bring your Whoop history", body: "Import your Whoop data export so Wateen starts with your past, not from zero."),
            .init(art: .scene("im2"), title: "Ask Whoop for your file", body: "In the Whoop app, open App settings, then Data export. Whoop emails you a file."),
            .init(art: .scene("im3"), title: "Pick the file", body: "Save the file from the email, then pick it here. Your data stays on your phone.")
        ]
        case .wa: return [
            .init(art: .scene("wa1"), title: "Meet your Wateen Age", body: "It reads your sleep, activity and fitness together, then says how old your habits make your body look."),
            .init(art: .orb(.locked, .none), title: "Most of it is in your hands", body: "Your birthday keeps coming, but the way you sleep, move and train can pull your Wateen Age the other way."),
            .init(art: .orb(.younger, .gap(0.14)), title: "Green: younger", body: "Your habits are taking years off. Keep doing what works."),
            .init(art: .orb(.onTrack, .gap(0.42)), title: "Blue: on track", body: "Your Wateen Age matches your real age. You're meeting the guidelines for long-term health."),
            .init(art: .orb(.older, .gap(0.86)), title: "Gold: older", body: "Some habits are adding years. The page shows which ones, and how much each one adds."),
            .init(art: .scene("wa2"), title: "Pace of Aging", body: "Wateen Age is where you stand. Pace of Aging is where you're heading, from your last 30 days."),
            .init(art: .orb(.hidden, .pace(-1)), title: "Slow and smooth", body: "Below 1.0x, your last month is better than your last six. The orb turns round and calm."),
            .init(art: .orb(.hidden, .pace(1)), title: "Steady", body: "At 1.0x, you're aging one year for every year that passes."),
            .init(art: .orb(.hidden, .pace(3)), title: "Fast and restless", body: "Above 1.0x, your last month is behind your last six. The edge gets rougher, so you'll see it before you read it.")
        ]
        case .td: return [
            .init(art: .scene("td1"), title: "Your day at a glance", body: "How you slept, how ready you are and how hard you've pushed, in three rings."),
            .init(art: .scene("td2"), title: "Swipe through your cards", body: "Each card picks out something worth knowing today. Swipe to see the next one."),
            .init(art: .scene("td3"), title: "Go back to any day", body: "Use the arrows at the top to see an earlier day. Tap a ring or a card to see more.")
        ]
        case .rc: return [
            .init(art: .scene("rc1"), title: "How ready is your body?", body: "Every morning Wateen reads your HRV, resting heart rate and sleep, and turns them into one score."),
            .init(art: .scene("rc2"), title: "Compared only with you", body: "Your numbers are set against your own usual, never against other people."),
            .init(art: .scene("rc3"), title: "Green, yellow, red", body: "Green means your body can take more today. Yellow is steady. Red means go easier and rest.")
        ]
        case .sl: return [
            .init(art: .scene("sl1"), title: "How did you sleep?", body: "Wear the band to bed. In the morning this page shows how long you slept, and how well."),
            .init(art: .scene("sl2"), title: "Your night, stage by stage", body: "See when you were awake, and how much light, deep and REM sleep you got."),
            .init(art: .scene("sl3"), title: "Your need changes every night", body: "A hard day or a short night raises it, and a nap lowers it. Wateen works out what you need tonight.")
        ]
        case .vi: return [
            .init(art: .scene("vi1"), title: "Your overnight vitals", body: "Breathing rate, resting heart rate, HRV and skin temperature, measured while you sleep."),
            .init(art: .scene("vi2"), title: "Your own normal range", body: "Each one is shown against the range your body usually stays in."),
            .init(art: .scene("vi3"), title: "Spot a change early", body: "When a number leaves your range, it stands out here. One odd night can happen, so look for a few in a row.")
        ]
        case .tr: return [
            .init(art: .scene("tr1"), title: "See the bigger picture", body: "Your numbers over weeks and months, not only today."),
            .init(art: .scene("tr2"), title: "Look for direction", body: "Single days go up and down. What matters is where the line is heading."),
            .init(art: .scene("tr3"), title: "Your bests and lows", body: "Highlights picks out days like your best recovery, longest sleep and highest strain.")
        ]
        case .he: return [
            .init(art: .scene("he1"), title: "Everything your band measures", body: "Sleep, recovery, strain, stress and vitals, together in one place."),
            .init(art: .scene("he2"), title: "Every row opens its own page", body: "Tap one to see your numbers, your usual, and what they mean."),
            .init(art: .scene("he3"), title: "For wellness, not diagnosis", body: "Wateen isn't a medical device. If something feels wrong, see a doctor.")
        ]
        }
    }

    static let getStarted = "Get started"
    static let next = "Next"
}
