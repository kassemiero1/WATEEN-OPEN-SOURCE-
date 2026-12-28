import SwiftUI

// MARK: - Metric explainers
//
// Every metric gets the same three layers: one line, what changed for you
// (worked out on the phone from your own numbers), and the science with an
// evidence grade and sources. Text is original; sources are listed by
// author, year and journal so they can be looked up.

enum Evidence: String {
    case established = "Established"
    case good = "Good evidence"
    case emerging = "Emerging"
    case hypothesis = "Hypothesis"

    var note: String {
        switch self {
        case .established: "Consistent findings across many studies or official guidelines."
        case .good: "Several solid studies agree, with some open questions."
        case .emerging: "Early or mixed studies. Treat it as likely, not certain."
        case .hypothesis: "A reasonable idea that hasn't been properly tested yet."
        }
    }

    var dots: Int {
        switch self {
        case .established: 4
        case .good: 3
        case .emerging: 2
        case .hypothesis: 1
        }
    }
}

enum MetricID: String, CaseIterable, Identifiable {
    case recovery, hrv, restingHR, sleep, sleepScore, sleepNeed, strain, strainTarget, zones, respiratoryRate, skinTemp, vitals
    case stress, breathing, calories, steps, vo2max, longevity, caffeine, patterns, journal, ramadan, cycle, labs, limits
    case sleepStages, naps, sleepGoal, alarm, activities, nutrition, hydration, coach, achievements
    var id: Self { self }
}

struct MetricInfo {
    let title: String
    let line: String
    let science: String
    let method: String
    let evidence: Evidence
    let sources: [String]

    static func of(_ id: MetricID) -> MetricInfo {
        switch id {
        case .recovery:
            MetricInfo(
                title: "Recovery",
                line: "How ready your body looks today, from 1 to 99, compared with your own normal.",
                science: "When you are well rested, the calming (parasympathetic) side of the nervous system is more active at night: heart rate variability tends to be higher and resting heart rate lower than usual. Hard training, poor sleep, alcohol, illness and stress usually push them the other way. Comparing these with your own recent nights, rather than with other people, is how most research on HRV-guided training works.",
                method: "Wateen compares last night's HRV (as ln RMSSD) and resting heart rate with your last 30 nights, adds how much of your sleep need you got, and turns the result into 1-99. About 60 is a normal day for you. It needs 3 nights to start. It's an estimate, not a diagnosis.",
                evidence: .good,
                sources: ["Plews DJ et al. Sports Medicine, 2013", "Kiviniemi AM et al. European Journal of Applied Physiology, 2007", "Shaffer F, Ginsberg JP. Frontiers in Public Health, 2017"])
        case .hrv:
            MetricInfo(
                title: "Heart rate variability (HRV)",
                line: "The small changes in time between heartbeats. Higher than your usual is generally a good sign.",
                science: "Your heart doesn't beat like a metronome. Breathing and the nervous system speed it up and slow it down a little all the time. RMSSD measures these beat-to-beat changes and mostly reflects the calming branch of the nervous system. HRV differs a lot between people and falls with age, so only your own trend is meaningful. One low night is common; several low nights in a row are more telling.",
                method: "Wateen measures RMSSD from the band's beat-to-beat intervals during light and deep sleep, after removing obvious errors, and shows it in milliseconds.",
                evidence: .established,
                sources: ["Task Force of the ESC and NASPE. Circulation, 1996", "Shaffer F, Ginsberg JP. Frontiers in Public Health, 2017"])
        case .restingHR:
            MetricInfo(
                title: "Resting heart rate",
                line: "Your lowest steady heart rate during sleep. Lower than your usual often means better recovery.",
                science: "Resting heart rate falls as fitness improves and rises with poor sleep, dehydration, alcohol, heat, illness and stress. A jump of several beats above your normal, especially with lower HRV, is a common early sign that your body is dealing with something.",
                method: "Wateen takes the lowest 5-minute average heart rate while you are asleep.",
                evidence: .established,
                sources: ["Shaffer F, Ginsberg JP. Frontiers in Public Health, 2017"])
        case .sleep:
            MetricInfo(
                title: "Sleep and sleep stages",
                line: "How long you slept and how the night was split between light, deep and REM sleep.",
                science: "Adults are advised to sleep at least 7 hours a night. Deep sleep comes mostly early in the night and REM sleep mostly late. A wrist band can't read brain waves, so stages are estimated from heart rate, HRV and movement. Studies find wrist devices are good at telling sleep from wake, and much less precise for individual stages.",
                method: "Wateen finds your longest still period with low heart rate, then labels each 30 seconds as awake, light, deep or REM from your heart rate, HRV and movement compared with the rest of that night. Patchy nights are marked rather than scored.",
                evidence: .good,
                sources: ["Watson NF et al. Sleep, 2015", "de Zambotti M et al. Medicine and Science in Sports and Exercise, 2019", "Fonseca P et al. Sleep, 2018"])
        case .sleepNeed:
            MetricInfo(
                title: "Sleep need and sleep debt",
                line: "How much sleep tonight would cover your usual need, a hard day and any recent shortfall.",
                science: "Losing sleep adds up: in controlled studies, several nights of short sleep steadily worsened attention, even when people felt they had adapted. One long night only partly repays it. Regular sleep and wake times matter too.",
                method: "Your baseline need (set in Settings, or Whoop's own when you import a Whoop export), plus extra after a harder day, plus the sleep debt carried from recent nights, minus the minutes you slept in naps that day, as Whoop does.",
                evidence: .good,
                sources: ["Van Dongen HPA et al. Sleep, 2003", "Watson NF et al. Sleep, 2015", "Phillips AJK et al. Scientific Reports, 2017"])
        case .strain:
            MetricInfo(
                title: "Strain",
                line: "How hard your heart worked today, on a 0-21 scale that gets harder to climb near the top.",
                science: "Training load can be estimated from how long your heart rate stays high and how high it goes, compared with your resting and maximum heart rate. This idea (TRIMP) has been used in sports science for decades. Hard days help fitness only when recovery keeps up.",
                method: "Wateen adds up every minute since you fell asleep that your heart rate is well above your usual resting heart rate of the last 30 nights. Harder minutes count for more, and the total becomes 0-21. It's an estimate from heart rate only, so strength training and short sprints may count less than they feel.",
                evidence: .good,
                sources: ["Banister EW. Physiological Testing of the High-Performance Athlete, 1991", "Borg GA. Medicine and Science in Sports and Exercise, 1982"])
        case .zones:
            MetricInfo(
                title: "Heart-rate zones",
                line: "Five bands of effort, from easy (zone 1) to all-out (zone 5).",
                science: "Zones based on heart-rate reserve (max minus resting) fit each person better than zones based on max heart rate alone, because they take your resting heart rate into account. Formulas for max heart rate can be off by 10 beats or more for an individual, so your own measured max is better.",
                method: "Wateen uses the Karvonen method: zone 1 starts at 50 % of your reserve, then 60, 70, 80 and 90 %. Max heart rate is yours if you set it, otherwise the highest the band has seen if that is above the age formula (208 - 0.7 × age).",
                evidence: .established,
                sources: ["Karvonen MJ et al. Annales Medicinae Experimentalis et Biologiae Fenniae, 1957", "Tanaka H et al. Journal of the American College of Cardiology, 2001"])
        case .respiratoryRate:
            MetricInfo(
                title: "Breathing rate",
                line: "Breaths per minute while you sleep. It is usually very steady for each person.",
                science: "Sleeping breathing rate changes little from night to night, so a clear rise above your normal can be an early sign of illness. It can be estimated from the way breathing speeds up and slows down the heart.",
                method: "Wateen estimates it from the breathing rhythm in your heartbeats. The band doesn't measure breathing directly, so treat it as an estimate.",
                evidence: .emerging,
                sources: ["Charlton PH et al. IEEE Reviews in Biomedical Engineering, 2018"])
        case .skinTemp:
            MetricInfo(
                title: "Skin temperature",
                line: "How much warmer or cooler your wrist was than your usual during sleep.",
                science: "Skin temperature at night follows your body clock, your room and, for women, the menstrual cycle (it rises after ovulation). A clear rise can also come with illness. Because the room matters, only bigger changes are worth noticing.",
                method: "Wateen compares the middle value of last night with your recent nights and shows the difference in degrees.",
                evidence: .emerging,
                sources: ["Maijala A et al. BMC Women's Health, 2019"])
        case .calories:
            MetricInfo(
                title: "Calories burned",
                line: "Energy your body used today: resting burn plus the extra from activity.",
                science: "Resting energy can be estimated from height, weight, age and sex. Activity energy can be estimated from heart rate once it is clearly above resting. Both are estimates: the error for one person can be 10-20 % or more.",
                method: "Resting burn uses the Harris-Benedict equation spread over the day, from when you fell asleep. Active burn starts at about a third of your heart-rate reserve and climbs steeply with effort, worked out from fitness for your age and sex. If you imported WHOOP's data, Wateen scales this to match WHOOP's calories on your own workouts. Without the band, Wateen shows Apple Health's numbers.",
                evidence: .good,
                sources: ["Harris JA, Benedict FG. Proceedings of the National Academy of Sciences, 1918", "Swain DP, Leutholtz BC. Medicine & Science in Sports & Exercise, 1997"])
        case .steps:
            MetricInfo(
                title: "Steps and distance",
                line: "How much you moved on foot today.",
                science: "More daily steps are linked to a lower risk of early death, with benefits growing up to about 8,000-10,000 steps a day for most adults. This is an association from large studies, not proof that steps alone cause it.",
                method: "Steps come from the band when it reports them, otherwise from Apple Health. Distance comes from Apple Health.",
                evidence: .good,
                sources: ["Paluch AE et al. The Lancet Public Health, 2022"])
        case .caffeine:
            MetricInfo(
                title: "Caffeine in your body",
                line: "An estimate of how much caffeine is still active, and when it will be low enough for sleep.",
                science: "Caffeine's half-life is about 5 hours on average but ranges roughly from 2 to 10 hours between people. In a controlled study, 400 mg taken even 6 hours before bed still disturbed sleep.",
                method: "Each drink counts in full when you log it, then halves every half-life (5 hours unless you change it in Settings).",
                evidence: .good,
                sources: ["Nehlig A. Pharmacological Reviews, 2018", "Drake C et al. Journal of Clinical Sleep Medicine, 2013"])
        case .sleepScore:
            MetricInfo(
                title: "Sleep score",
                line: "One number for last night, built from three parts you can see: hours, regular timing and efficiency.",
                science: "Getting enough sleep matters most, but timing matters too: large studies link irregular sleep and wake times with worse health, even at the same total sleep. Efficiency (time asleep out of time in bed) shows how broken the night was.",
                method: "Hours = asleep compared with your need. Regular timing = how much of the day you were asleep or awake at the same times as on the 4 days before, naps included. Efficiency = asleep ÷ in bed. Hours count most: the score climbs quickly until you've slept about three quarters of your need, then levels off, as Whoop's does. Regular timing and efficiency add a little. 85+ is good, 70-84 fair, under 70 low.",
                evidence: .good,
                sources: ["Phillips AJK et al. Scientific Reports, 2017", "Windred DP et al. Sleep, 2024", "Watson NF et al. Sleep, 2015"])
        case .strainTarget:
            MetricInfo(
                title: "Strain target",
                line: "A suggested range for today's strain, based on how recovered you are.",
                science: "Studies where athletes trained hard on days their HRV was normal or high, and easier when it was low, found similar or better fitness gains than fixed plans. Going above the range now and then is normal training; staying above it day after day without recovering is where problems start.",
                method: "The middle of the range rises with recovery, from about 6 at 0 % to about 18 at 100 %, give or take 1.5. It's a guide, not a rule. The planner estimates a workout's strain by running its heart rate and length through the same strain formula.",
                evidence: .emerging,
                sources: ["Kiviniemi AM et al. European Journal of Applied Physiology, 2007", "Plews DJ et al. Sports Medicine, 2013"])
        case .vitals:
            MetricInfo(
                title: "Vitals and normal ranges",
                line: "Your resting heart rate, HRV, breathing rate and skin temperature, each against your own normal range.",
                science: "Each person has their own stable range for these night-time numbers. When several move out of range together, for example resting heart rate and breathing rate up and HRV down, it often comes before feeling ill. One number out of range on its own is usually noise.",
                method: "Your range is the average of your last 30 good nights, give or take two standard deviations. It needs 7 nights. Values outside it are flagged. Blood oxygen appears only if it came from a Whoop export, because the band doesn't share it with Wateen.",
                evidence: .emerging,
                sources: ["Shaffer F, Ginsberg JP. Frontiers in Public Health, 2017", "Charlton PH et al. IEEE Reviews in Biomedical Engineering, 2018"])
        case .stress:
            MetricInfo(
                title: "Stress",
                line: "How strongly your body is reacting right now, from 0 (calm) to 3 (high), while you are still.",
                science: "When you are stressed, the body's alarm system raises heart rate and lowers HRV. A meta-analysis found HRV falls under stress across many studies. But the same signals also rise with excitement, caffeine, heat or standing up, so the score shows your body's reaction, not your feelings.",
                method: "Every 5 minutes while you are still, Wateen compares your heart rate with your resting heart rate and your HRV with your sleeping HRV. More heart rate and less HRV means a higher score: 0-0.9 low, 1-1.9 medium, 2-3 high. While you move it shows 'active' instead. It needs 3 nights of baseline and is an estimate.",
                evidence: .emerging,
                sources: ["Kim HG et al. Psychiatry Investigation, 2018", "Shaffer F, Ginsberg JP. Frontiers in Public Health, 2017"])
        case .breathing:
            MetricInfo(
                title: "Guided breathing",
                line: "Short breathing sessions to calm down or to wake up.",
                science: "Slow breathing, around 6 breaths a minute with longer exhales, raises HRV and calms the nervous system in many studies. In a randomised study, 5 minutes a day of cyclic sighing (two inhales, one long exhale) improved mood and lowered breathing rate more than mindfulness meditation. Fast breathing with breath holds is energising but can cause dizziness: never do it in water, while driving or standing.",
                method: "Each session paces you with a moving circle and phone vibrations. If the band is connected, your heart rate before and after is shown.",
                evidence: .good,
                sources: ["Zaccaro A et al. Frontiers in Human Neuroscience, 2018", "Balban MY et al. Cell Reports Medicine, 2023"])
        case .vo2max:
            MetricInfo(
                title: "VO2 max (estimate)",
                line: "How much oxygen your body can use at full effort: a key measure of fitness.",
                science: "Higher cardiorespiratory fitness is strongly linked with longer life, more than many other risk factors: each extra 3.5 mL/kg/min goes with about 13% lower risk of early death. The accurate test needs a lab and a mask. Estimates without a test are usually within about 5 to 6 mL/kg/min, but can be further off for one person.",
                method: "Wateen starts with the HUNT study formula (Nes 2011): age, sex, BMI, sleeping heart rate and how active you are, read from your band's heart-rate zones instead of a questionnaire. It needs 7 nights. Once the band sees a heart rate close to your max, it blends in the Uth method (15.3 × max heart rate ÷ resting heart rate). A lab test or WHOOP's VO2 max can be added to correct it, and the range shrinks.",
                evidence: .good,
                sources: ["Nes BM et al. Medicine & Science in Sports & Exercise, 2011", "Uth N et al. European Journal of Applied Physiology, 2004", "Kodama S et al. JAMA, 2009", "Kaminsky LA et al. Mayo Clinic Proceedings, 2015"])
        case .longevity:
            MetricInfo(
                title: "Wateen Age (estimate)",
                line: "How old your habits make your body look, compared with your real age, and how fast that's changing.",
                science: "Sleep of 7 hours or more, regular sleep times, moderate and hard activity, strength training, daily steps, fitness and a lower resting heart rate are each linked with lower risk of early death in large studies. Risk rises about 10% for every year of age, so a change in risk can be shown as years. These are associations: they show what to aim for, not a precise prediction for you.",
                method: "Each habit's last-6-month average is compared with a guideline target and turned into years using the risk numbers from its study (years = 10 × ln of the risk ratio). Habits that go together are counted with an overlap correction. The result has a ± range. Pace of Aging compares your last 30 days with the 6 months: 1.0× means one year per year. It needs 21 days of data; Pace of Aging needs 60.",
                evidence: .emerging,
                sources: ["WHOOP Healthspan white paper, 2025", "Lee DH et al. Circulation, 2022", "Paluch AE et al. The Lancet Public Health, 2022", "Windred DP et al. Sleep, 2024", "Cappuccio FP et al. Sleep, 2010", "Momma H et al. British Journal of Sports Medicine, 2022", "Zhang D et al. CMAJ, 2016", "Kodama S et al. JAMA, 2009"])
        case .journal:
            MetricInfo(
                title: "Daily journal",
                line: "Quick yes-or-no answers about your day, so Wateen can look for links with your sleep and recovery.",
                science: "Many habits are known to affect sleep and heart rate in studies (late caffeine, alcohol, late heavy meals, screens in bed). But people react differently, so the useful question is how they affect you. That needs honest daily logs over a few weeks.",
                method: "Answer once a day, the same evening or the next morning. After about 2 weeks, Lab > Patterns compares nights after a yes with nights after a no, and marks how likely the difference is to be chance.",
                evidence: .good,
                sources: ["Drake C et al. Journal of Clinical Sleep Medicine, 2013", "Pietilä J et al. JMIR Mental Health, 2018", "Chang AM et al. PNAS, 2015"])
        case .ramadan:
            MetricInfo(
                title: "Ramadan and sleep",
                line: "How fasting and the changed daily rhythm usually affect sleep.",
                science: "A meta-analysis found that during Ramadan total sleep often gets shorter and bedtime later, mostly because of late meals, suhoor and social habits rather than fasting itself. Splitting sleep and protecting a regular core sleep helps.",
                method: "In Ramadan mode Wateen plans around your suhoor and iftar times and counts naps toward your sleep.",
                evidence: .good,
                sources: ["Faris MAE et al. Sleep and Breathing, 2020"])
        case .cycle:
            MetricInfo(
                title: "Menstrual cycle",
                line: "Your cycle's phases and how they can change your numbers.",
                science: "In the second half of the cycle (luteal phase) HRV tends to be a little lower and resting heart rate and skin temperature a little higher. This is normal, not poor recovery. Cycle length varies between people and from month to month.",
                method: "Wateen estimates phases from the period starts you log and your average cycle length: menstrual, follicular, ovulation window, then luteal. Recovery compares luteal nights with luteal nights. Predictions are estimates and must not be used as contraception.",
                evidence: .good,
                sources: ["Schmalenberger KM et al. Journal of Clinical Medicine, 2019", "Maijala A et al. BMC Women's Health, 2019"])
        case .labs:
            MetricInfo(
                title: "Lab results",
                line: "Your blood test results kept in one place, with each value against the lab's own range.",
                science: "A lab's reference range shows where most healthy people fall for that test and method. Being slightly outside it isn't always a problem, and being inside it isn't always ideal. Trends across several tests tell more than one result.",
                method: "You add a photo or PDF of your results. Your AI reads the values and the lab's ranges; check them before saving. Wateen never invents ranges and doesn't give medical advice.",
                evidence: .established,
                sources: ["Clinical and Laboratory Standards Institute. EP28-A3c, 2010"])
        case .limits:
            MetricInfo(
                title: "What a wrist band can't do",
                line: "Where Wateen's numbers are strong, and where they are only estimates.",
                science: "Wrist bands measure heart rate and beat-to-beat timing well when still and snug, and movement well. They estimate sleep stages, calories, stress, breathing rate and fitness from those signals, with real errors. They don't diagnose illness. Fast movement, a loose fit and dark or tattooed skin can lower signal quality.",
                method: "Every number in Wateen is labelled: measured, estimate, pattern (likely related, not proven) or AI (written by your AI). Patchy nights are marked rather than scored.",
                evidence: .established,
                sources: ["de Zambotti M et al. Medicine and Science in Sports and Exercise, 2019"])
        case .sleepStages:
            MetricInfo(
                title: "Sleep stages",
                line: "Light, deep and REM sleep, and the short wakings in between, through the night.",
                science: "A night cycles through light, deep and REM sleep about every 90 minutes. Deep sleep comes mostly early in the night and REM mostly late, so cutting a night short cuts REM most. The reference method (a sleep lab, with brain waves) is needed to score stages exactly; wrist bands estimate them from movement and heart rate, and agree with the lab on about 6 or 7 epochs in 10.",
                method: "Wateen splits the night into 30-second pieces and estimates the stage of each from movement, heart rate and HRV. Total sleep and wake times are its strongest numbers; the split between stages is an estimate.",
                evidence: .good,
                sources: ["Berry RB et al. AASM Manual for the Scoring of Sleep and Associated Events, 2017", "Chinoy ED et al. Sleep, 2021", "de Zambotti M et al. Medicine and Science in Sports and Exercise, 2019"])
        case .naps:
            MetricInfo(
                title: "Naps and sleep debt",
                line: "Daytime sleep, and the sleep you've missed over recent nights.",
                science: "Missing sleep adds up: several short nights in a row lower attention and reaction time step by step, often more than people notice. A short nap of 10 to 30 minutes can lift alertness for a few hours. Longer naps reach deep sleep and can leave you groggy for a while and make it harder to fall asleep at night.",
                method: "Wateen finds naps when the band sees a stretch of sleep during the day and counts them toward today's sleep need. Sleep debt is the sleep need you didn't get over the last few nights, with recent nights counting more.",
                evidence: .good,
                sources: ["Van Dongen HPA et al. Sleep, 2003", "Dutheil F et al. International Journal of Environmental Research and Public Health, 2021"])
        case .sleepGoal:
            MetricInfo(
                title: "Sleep goal and wake times",
                line: "How much of your sleep need you want to get, and when you need to be up.",
                science: "Expert panels recommend 7 hours or more a night for adults, and more for some people, after illness or during hard training. Going to bed and waking at similar times each day helps the body clock, which links with better sleep and mood.",
                method: "Your goal sets the share of your sleep need Wateen plans for: Peak (all of it), Perform (85 %) or Get by (70 %). From your wake time that day, it works back to a bedtime.",
                evidence: .established,
                sources: ["Watson NF et al. Sleep, 2015", "Hirshkowitz M et al. Sleep Health, 2015"])
        case .alarm:
            MetricInfo(
                title: "Band alarm",
                line: "A quiet vibration on your wrist to wake you, without waking others.",
                science: "Waking from deep sleep often brings sleep inertia: grogginess that can last a while. Waking from lighter sleep tends to feel easier. Alarms that pick a lighter moment in a window are popular, but strong studies of them are still few.",
                method: "Set a time, and optionally a window before it. The band vibrates at the time, or earlier inside the window if it sees you moving into lighter sleep. The phone alarm stays as a backup.",
                evidence: .emerging,
                sources: ["Tassi P, Muzet A. Sleep Medicine Reviews, 2000", "Hilditch CJ, McHill AW. Nature and Science of Sleep, 2019"])
        case .activities:
            MetricInfo(
                title: "Activities and workouts",
                line: "Workouts you record or that Wateen spots, with their strain, heart rate, zones and calories.",
                science: "Heart rate rises with effort, so the time spent at each heart rate is a good guide to how hard a session was for you. Calories from heart rate are estimates: they are closest for steady cardio and can be well off for strength work. Guidelines advise at least 150 minutes of moderate or 75 of vigorous activity a week, plus strength training twice a week.",
                method: "Start a workout to record live heart rate and, outdoors, your route from the iPhone's GPS. Wateen also finds activities on its own: 10 minutes or more of moderate effort, or lighter effort while you're moving, through short rests. Strain is worked out from heart rate (TRIMP); calories from your heart-rate reserve.",
                evidence: .good,
                sources: ["Swain DP, Leutholtz BC. Medicine & Science in Sports & Exercise, 1997", "Bull FC et al. British Journal of Sports Medicine, 2020"])
        case .nutrition:
            MetricInfo(
                title: "Calories and protein",
                line: "What you eat against goals worked out from your body and your day.",
                science: "Daily energy needs are your resting needs plus what you burn moving. Resting needs can be estimated from weight, height, age and sex. For people who train, eating about 1.6 g of protein per kg of body weight a day, spread over meals, supports muscle gain; more brings little extra benefit.",
                method: "Your calorie goal starts from the Mifflin-St Jeor formula and the calories the band estimates you burned. Food you log by photo, barcode or search counts toward it. Photo estimates come from your AI and can be off; check them.",
                evidence: .established,
                sources: ["Mifflin MD et al. American Journal of Clinical Nutrition, 1990", "Morton RW et al. British Journal of Sports Medicine, 2018", "Jäger R et al. Journal of the International Society of Sports Nutrition, 2017"])
        case .hydration:
            MetricInfo(
                title: "Water",
                line: "How much you drink against a daily goal.",
                science: "European guidance suggests about 2 litres of water a day for women and 2.5 for men from all drinks and food, more in heat and when you sweat. Losing more than about 2 % of body weight as sweat can lower performance. Thirst and pale urine are good everyday guides.",
                method: "You set the goal and log drinks. Wateen doesn't measure hydration; the number is what you logged.",
                evidence: .good,
                sources: ["EFSA Panel on Dietetic Products, Nutrition and Allergies. EFSA Journal, 2010", "Sawka MN et al. Medicine and Science in Sports and Exercise, 2007"])
        case .coach:
            MetricInfo(
                title: "Coach",
                line: "An AI that explains your own numbers and helps you plan, using your own AI account.",
                science: "Large language models can answer many health questions well, but they can also be wrong with confidence. They work best when given the actual data and asked to explain it, not to diagnose.",
                method: "Coach sends your AI a summary of the numbers Wateen worked out on your iPhone, what it remembers about your goals, and your question. Every claim is tagged measured, estimate, pattern or AI. Your key and memory stay on this iPhone. Coach doesn't give medical advice.",
                evidence: .emerging,
                sources: ["Singhal K et al. Nature, 2023"])
        case .achievements:
            MetricInfo(
                title: "Streaks and achievements",
                line: "Small rewards for wearing the band, logging and keeping good habits.",
                science: "Habits form by repeating a behaviour in the same setting; in one study it took a median of about 66 days for a new habit to feel automatic, and missing a single day didn't undo it. Visible progress and small rewards help some people keep going.",
                method: "Wateen counts days in a row with the band on or something logged, and unlocks badges and levels as you go. A missed day breaks a streak but never removes badges you earned.",
                evidence: .good,
                sources: ["Lally P et al. European Journal of Social Psychology, 2010"])
        case .patterns:
            MetricInfo(
                title: "Patterns",
                line: "Things in your log that tend to go with better or worse nights. Likely related, not proven.",
                science: "When two things happen together, it doesn't show that one causes the other: other habits, the day of the week or chance can explain it. The best way to test it for yourself is a short experiment where you change one thing and keep the rest the same.",
                method: "Wateen compares nights with and without each habit and checks how often a difference that big would happen by chance (a permutation test). More dots mean less likely to be chance. Experiments compare two weeks before and during a change.",
                evidence: .established,
                sources: ["Lillie EO et al. Personalized Medicine, 2011"])
        }
    }
}

/// The (i) button that opens a metric's explainer.
struct InfoButton: View {
    let id: MetricID
    var personal: String? = nil
    @State private var open = false

    var body: some View {
        Button { open = true } label: {
            Image(systemName: "info.circle")
                .font(.w(.body))
                .foregroundStyle(.wText2)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tr("About %@", tr(MetricInfo.of(id).title)))
        .sheet(isPresented: $open) {
            MetricInfoSheet(id: id, personal: personal)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }
}

/// A feature's explainer: title, lead, how it works, how Wateen measures it,
/// articles from elsewhere, sources.
struct MetricInfoSheet: View {
    let id: MetricID
    var personal: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let info = MetricInfo.of(id)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(tr("%@ 101", tr(info.title))).trackedCaps(11, color: Palette.textSecondary).padding(.top, 4)
                    Text(tr("What is %@?", tr(info.title))).font(.w(28, .semibold)).foregroundStyle(.wText)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(tr(info.line)).font(.w(15)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)

                    if let personal {
                        WCard {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("For you today").trackedCaps(11, color: Palette.ai)
                                Text(personal).font(.w(15)).foregroundStyle(.wText)
                            }
                        }
                    }

                    heading(id == .recovery ? "How is Recovery measured?" : "How it works")
                    if id == .recovery {
                        RecoveryScaleGauge().frame(width: 270, height: 270).frame(maxWidth: .infinity)
                        Text("Recovery is reported on a 0–100% scale:").font(.w(16)).foregroundStyle(.wText2)
                        scaleBand(Palette.recoveryHigh, "Green", "67–100%", "Your body is well recovered and ready to perform. A good day for a hard session.")
                        scaleBand(Palette.recoveryMid, "Yellow", "34–66%", "Your body is holding steady. Moderate effort is fine.")
                        scaleBand(Palette.recoveryLow, "Red", "0–33%", "Your body is working hard to recover. Favour rest and easy movement.")
                    }
                    paragraph(info.science)
                    EvidenceRow(evidence: info.evidence)

                    heading("How Wateen measures it")
                    paragraph(info.method)

                    Text("Read more").trackedCaps(12, color: Palette.textSecondary).padding(.top, 18)
                    ReadMoreList(items: ReadMore.of(id))
                    Text("Sources").trackedCaps(12, color: Palette.textSecondary).padding(.top, 14)
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(info.sources, id: \.self) { SourceLink(citation: $0) }
                    }
                    .padding(14)
                    .background(WCardFill(), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                    Text("Wateen is not a medical device. Talk to a doctor about anything that worries you.")
                        .font(.w(.caption)).foregroundStyle(.wText3).padding(.top, 8)
                }
                .padding(.horizontal, 18).padding(.bottom, 30)
            }
            .whoopPage()
            .navigationTitle(tr(info.title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel(tr("Close"))
                }
            }
        }
    }

    private func heading(_ t: String) -> some View {
        Text(tr(t)).font(.w(24, .semibold)).foregroundStyle(.wText).padding(.top, 20)
            .accessibilityAddTraits(.isHeader)
    }

    private func paragraph(_ t: String) -> some View {
        Text(tr(t)).font(.w(15)).lineSpacing(3).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
    }

    private func scaleBand(_ c: Color, _ name: String, _ range: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Capsule().fill(c).frame(width: 4)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(tr(name)).font(.w(15, .bold)).foregroundStyle(c)
                    Text(range.displayDigits).font(.w(13, .semibold)).foregroundStyle(.wText2)
                }
                Text(tr(text)).font(.w(14)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 8)
    }
}

/// The 0-100% recovery scale: three glowing arcs with gaps, a dashed inner
/// ring with markers, and the 100 / 66 / 33 labels.
struct RecoveryScaleGauge: View {
    var body: some View {
        Canvas { ctx, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let s = min(size.width, size.height) / 300
            func arc(_ r: CGFloat, _ a: Double, _ b: Double) -> Path {
                var p = Path()
                // Angles from 12 o'clock, clockwise.
                p.addArc(center: c, radius: r * s, startAngle: .degrees(a - 90), endAngle: .degrees(b - 90), clockwise: false)
                return p
            }
            let segs: [(Double, Double, Color)] = [(3, 117, Color(hex: 0xFF3B3B)), (123, 237, Color(hex: 0xFFD93B)), (243, 357, Color(hex: 0x4DEA3B))]
            for (a, b, col) in segs {
                ctx.stroke(arc(112, a, b), with: .color(col.opacity(0.10)), lineWidth: 22 * s)
                ctx.stroke(arc(116, a, b), with: .color(col.opacity(0.28)), lineWidth: 10 * s)
                ctx.stroke(arc(121, a, b), with: .color(col), style: StrokeStyle(lineWidth: 2.6 * s, lineCap: .round))
            }
            ctx.stroke(arc(88, 8, 118), with: .color(Color(hex: 0x8A9097)), style: StrokeStyle(lineWidth: 1.6 * s, dash: [4 * s, 4 * s]))
            ctx.stroke(arc(88, 122, 352), with: .color(Palette.textPrimary), style: StrokeStyle(lineWidth: 1.6 * s, dash: [4 * s, 4 * s]))
            for (a, white) in [(4.0, false), (356.0, true), (124.0, false), (118.0, true), (236.0, true), (242.0, false)] {
                let r = 88 * s, rad = (a - 90) * .pi / 180
                let pt = CGPoint(x: c.x + r * cos(rad), y: c.y + r * sin(rad))
                ctx.fill(Path(ellipseIn: CGRect(x: pt.x - 4.2 * s, y: pt.y - 4.2 * s, width: 8.4 * s, height: 8.4 * s)),
                         with: .color(white ? Palette.textPrimary : Color(hex: 0x5B6168)))
            }
            func label(_ t: String, _ col: Color, _ x: CGFloat, _ y: CGFloat) {
                ctx.draw(Text(t.displayDigits).font(.w(19 * s, .bold)).foregroundColor(col),
                         at: CGPoint(x: c.x + x * s, y: c.y + y * s))
            }
            label("100%", Color(hex: 0x4DEA3B), 0, -56)
            label("66%", Color(hex: 0xFFD93B), -36, 40)
            label("33%", Color(hex: 0xFF3B3B), 36, 40)
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement()
        .accessibilityLabel(tr("Recovery scale: red 0 to 33, yellow 34 to 66, green 67 to 100"))
    }
}

struct EvidenceRow: View {
    let evidence: Evidence
    var body: some View {
        HStack(alignment: .top, spacing: Spacing.xs) {
            HStack(spacing: 3) {
                ForEach(1...4, id: \.self) { i in
                    Capsule().fill(i <= evidence.dots ? Palette.ai : Palette.track).frame(width: 12, height: 5)
                }
            }
            .padding(.top, 6)
            VStack(alignment: .leading, spacing: 2) {
                Text(tr(evidence.rawValue)).font(.w(.footnote, .semibold)).foregroundStyle(.wText)
                Text(tr(evidence.note)).font(.w(.caption)).foregroundStyle(.wText2)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(tr("Evidence: %@", tr(evidence.rawValue)))
    }
}


/// A source that opens a search for the study, so it can be read.
struct SourceLink: View {
    let citation: String

    var url: URL? {
        var c = URLComponents(string: "https://scholar.google.com/scholar")
        c?.queryItems = [URLQueryItem(name: "q", value: citation)]
        return c?.url
    }

    var body: some View {
        if let url {
            Link(destination: url) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: "book.pages").font(.w(.caption)).accessibilityHidden(true)
                    Text(verbatim: citation).font(.w(.footnote)).multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.up.forward").font(.w(.caption2, .bold)).accessibilityHidden(true)
                }
                .foregroundStyle(Palette.ai)
                .environment(\.layoutDirection, .leftToRight)
            }
            .accessibilityHint(tr("Opens a search for this study"))
        }
    }
}
