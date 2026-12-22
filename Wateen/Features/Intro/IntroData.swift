import SwiftUI

// MARK: - Feature intros. Wateen's own words over Wateen's own artwork
// (Tools/intro-art). Shown once per feature; the info button replays them.

struct IntroCard: Hashable {
    let image: String
    var tag: String? = nil
    let title: String
    var body: String? = nil
}

enum IntroSet: String, CaseIterable, Identifiable {
    case sp, jr, st, sm, co, cm, hc, sv, lb, nu, ra, ix
    var id: String { rawValue }
    var seenKey: String { "intro2.seen." + rawValue }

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
        }
    }

    var cards: [IntroCard] {
        switch self {
        case .sp: return [
            .init(image: "art-sp1", tag: "New", title: "Create an alarm schedule with Sleep Planner"),
            .init(image: "art-sp2", tag: "Organize", title: "Make different schedules for different days"),
            .init(image: "art-sp4", tag: "Plan", title: "Set your wake time from your sleep goal"),
            .init(image: "art-sp5", tag: "Wake up", title: "Double-tap your band to turn the alarm off"),
            .init(image: "art-sp8", title: "Improve your sleep consistency and performance", body: "An alarm schedule helps Sleep Planner learn your routine, so bedtime tips and consistency get better.")
        ]
        case .jr: return [
            .init(image: "art-j1", title: "Welcome to your Daily Journal"),
            .init(image: "art-j2", title: "Track your habits to see how they affect you"),
            .init(image: "art-j5", title: "See patterns appear as you track your habits over time."),
            .init(image: "art-j6", title: "Let's add your first journal entry", body: "Log it as it happens, or look back the next day. Whatever works for you.")
        ]
        case .st: return [
            .init(image: "art-st1", title: "Welcome to Strength Trainer", body: "Log every set as you lift and see your strength grow, workout by workout."),
            .init(image: "art-st2", title: "Strain stays heart-based", body: "Wateen's Strain comes from your heart rate on the band. Logging sets doesn't change it, so Strain means the same thing every day."),
            .init(image: "art-st3", title: "Track every set", body: "Weight, reps and a rest timer between sets. Wateen fills in last time's weights so you know what to beat."),
            .init(image: "art-st4", title: "Visualize your training journey", body: "Weekly volume, personal records and every workout you finish, kept on this iPhone."),
            .init(image: "art-st5", title: "Let's start lifting!", body: "Open Strength Trainer while you train so every set is logged.")
        ]
        case .sm: return [
            .init(image: "art-sm1", title: "Welcome to Stress Monitor", body: "See how your body responds to stress, and use breathing to take back control of body and mind."),
            .init(image: "art-sm2", title: "Your stress score", body: "It shows how stressed your body is right now. Stress isn't always bad: low stress helps you relax, and high stress can lift your performance."),
            .init(image: "art-sm3", title: "Watch your stress", body: "Follow how body and mind connect, and spot what sets your stress off."),
            .init(image: "art-sm4", title: "Try breathing exercises", body: "Breathing can raise or lower your stress. Practice often to handle stress better."),
            .init(image: "art-sm5", title: "Daily stress summary", body: "Every evening Wateen sums up your day's stress, so you see what affects you and can act with breathing."),
            .init(image: "art-sm6", title: "Let's go!", body: "Now you know the basics. Let's explore Stress Monitor.")
        ]
        case .co: return [
            .init(image: "art-co1", title: "Hey! I'm here to make sense of your data and guide you toward your goals. I remember what you share, so my advice keeps getting better."),
            .init(image: "art-co1", title: "Tap the + button to send a photo or start a new chat."),
            .init(image: "art-co1", title: "There are two ways to talk to me, and you can switch anytime. Type, just like a normal chat…"),
            .init(image: "art-co1", title: "…or speak out loud and I'll turn it into text."),
            .init(image: "art-co1", title: "I learn from our chats. You'll find them all in History, at the top.")
        ]
        case .cm: return [
            .init(image: "art-cm1", title: "Your life changes. Your coaching should too.", body: "Wateen now learns your goals, routine and health, so check-ins and advice fit you when it matters."),
            .init(image: "art-cm2", title: "Tell Wateen what's going on.", body: "Add updates about your goals, routine or health anytime. The more Wateen knows, the better it guides you."),
            .init(image: "art-cm3", title: "You're always in control.", body: "See what Wateen knows about you and change it anytime. Fix what's wrong, and your coaching follows.")
        ]
        case .hc: return [
            .init(image: "art-hc1", title: "Feel in tune with your body", body: "Get guidance that follows your cycle and hormonal changes, so you work with your body, not against it."),
            .init(image: "art-hc2", title: "You control your data", body: "Your health data is private. You can see or delete it anytime."),
            .init(image: "art-hc3", title: "Your cycle tells a story", body: "See how your symptoms, cycle and body data connect, and feel in control of your hormonal health."),
            .init(image: "art-hc4", title: "A deeper connection to your body starts today", body: "Track your cycle, log symptoms and spot patterns. Wateen is with you every step.")
        ]
        case .sv: return [
            .init(image: "art-sv1", title: "Recovery: how ready you are", body: "Each morning Wateen scores how ready your body is, from 0 to 100%, in green, yellow or red."),
            .init(image: "art-sv2", title: "Strain: how hard you worked", body: "Strain measures how hard your heart worked on a 0 to 21 scale, for your whole day and each activity."),
            .init(image: "art-sv3", title: "Balance the two", body: "On green days your body can take more Strain. On red days, go easier. It is always your choice."),
            .init(image: "art-sv4", title: "Your daily Strain target", body: "Each day Wateen suggests a Strain range that fits your Recovery, so effort and rest stay balanced.")
        ]
        case .lb: return [
            .init(image: "art-lb1", title: "Welcome to Lab", body: "Lab is where Wateen tests itself: its scores, your band data, and how they compare to Whoop."),
            .init(image: "art-lb2", title: "Scores bake-off", body: "Wateen runs many scoring versions on your nights and keeps the one closest to Whoop on nights it hasn't seen."),
            .init(image: "art-lb3", title: "Wateen vs Whoop", body: "See last night's sleep, HRV and heart rate from both apps, side by side."),
            .init(image: "art-lb4", title: "Your data, yours to keep", body: "Look at raw band data, import your Whoop export, or back up everything to a file.")
        ]
        case .nu: return [
            .init(image: "art-nu1", title: "Welcome to Nutrition", body: "Log what you eat and see how food affects your sleep and recovery."),
            .init(image: "art-nu2", title: "Snap or scan", body: "Take a photo of your meal or scan a barcode. Wateen knows Saudi foods and brands."),
            .init(image: "art-nu3", title: "Your daily targets", body: "Calories and protein set from your goal: lose, keep or gain."),
            .init(image: "art-nu4", title: "Food meets recovery", body: "Over time, see which meals help or hurt your sleep and recovery.")
        ]
        case .ra: return [
            .init(image: "art-ra1", title: "Ramadan mode", body: "Wateen adjusts to fasting days, late meals and short nights."),
            .init(image: "art-ra2", title: "Your times, your plan", body: "Set your suhoor and iftar times. Wateen plans your sleep and meals around them."),
            .init(image: "art-ra3", title: "Fair scores while fasting", body: "Sleep and recovery tips account for fasting, so a short night isn't treated like a bad one.")
        ]
        case .ix: return [
            .init(image: "art-im1", title: "Bring your Whoop history", body: "Import your Whoop data export so Wateen starts with your past, not from zero."),
            .init(image: "art-im2", title: "Ask Whoop for your file", body: "In the Whoop app, open App settings, then Data export. Whoop emails you a file."),
            .init(image: "art-im3", title: "Pick the file", body: "Save the file from the email, then pick it here. Your data stays on your phone.")
        ]
        }
    }

    static let getStarted = "Get started"
    static let next = "Next"
}
