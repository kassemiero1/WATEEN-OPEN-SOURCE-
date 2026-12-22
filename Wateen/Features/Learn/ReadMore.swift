import Foundation

/// Articles from independent health organisations for each feature. Linked, never
/// copied: they open on the publisher's site, in English.
enum ReadMore {
    struct Item: Hashable {
        let title: String
        let publisher: String
        let address: String
        let art: String
        var url: URL { URL(string: address)! }
    }

    private static let cc = "Cleveland Clinic", sf = "Sleep Foundation", nih = "US National Institutes of Health"

    static let hrv = Item(title: "Heart rate variability: what it is", publisher: cc, address: "https://my.clevelandclinic.org/health/symptoms/21773-heart-rate-variability-hrv", art: "art-st2")
    static let heartRate = Item(title: "Heart rate: normal rates and what to know", publisher: cc, address: "https://my.clevelandclinic.org/health/diagnostics/heart-rate", art: "art-sm1")
    static let heartRecovery = Item(title: "Heart rate recovery and how to work it out", publisher: cc, address: "https://my.clevelandclinic.org/health/articles/23490-heart-rate-recovery", art: "art-sv2")
    static let vitals = Item(title: "Vital signs: how to check them at home", publisher: cc, address: "https://my.clevelandclinic.org/health/articles/10881-vital-signs", art: "art-sm1")
    static let vitalNorms = Item(title: "Vital signs and their normal ranges", publisher: "MedlinePlus", address: "https://medlineplus.gov/ency/article/002341.htm", art: "art-lb3")
    static let temperature = Item(title: "Body temperature: what counts as normal", publisher: "MedlinePlus", address: "https://medlineplus.gov/ency/article/001982.htm", art: "art-sp8")
    static let activeRecovery = Item(title: "Active recovery: workouts to try on easy days", publisher: cc, address: "https://health.clevelandclinic.org/active-recovery", art: "art-sv1")
    static let overtraining = Item(title: "Overtraining: signs, causes and what helps", publisher: cc, address: "https://my.clevelandclinic.org/health/diseases/overtraining-syndrome", art: "art-sv3")
    static let afterWorkout = Item(title: "How to recover after a hard workout", publisher: cc, address: "https://health.clevelandclinic.org/strenuous-workouts-try-these-6-best-recovery-tips", art: "art-sv1")
    static let targetHR = Item(title: "Target heart rates by age", publisher: "American Heart Association", address: "https://www.heart.org/en/healthy-living/exercise-and-physical-activity/fitness-basics/target-heart-rates", art: "art-sm2")
    static let zones = Item(title: "What to know about heart rate zones", publisher: cc, address: "https://health.clevelandclinic.org/exercise-heart-rate-zones-explained", art: "art-sv2")
    static let zone2 = Item(title: "What is zone 2 cardio?", publisher: cc, address: "https://health.clevelandclinic.org/zone-2-cardio", art: "art-sv4")
    static let reserve = Item(title: "Heart rate reserve and what it means", publisher: cc, address: "https://my.clevelandclinic.org/health/articles/24649-heart-rate-reserve", art: "art-sm3")
    static let vo2 = Item(title: "VO₂ max: how to measure and improve it", publisher: cc, address: "https://health.clevelandclinic.org/what-is-vo2-max-and-how-to-calculate-it", art: "art-lb2")
    static let movement = Item(title: "The benefits of moving, and how many steps help", publisher: "US CDC", address: "https://www.cdc.gov/physical-activity-basics/benefits/index.html", art: "art-cm1")
    static let strength = Item(title: "How strength training builds healthier bodies", publisher: nih, address: "https://www.nia.nih.gov/news/how-can-strength-training-build-healthier-bodies-we-age", art: "art-st1")
    static let aging = Item(title: "What do we know about healthy aging?", publisher: nih, address: "https://www.nia.nih.gov/health/healthy-aging/what-do-we-know-about-healthy-aging", art: "art-hc4")
    static let bmr = Item(title: "Basal metabolic rate: the calories you burn at rest", publisher: cc, address: "https://my.clevelandclinic.org/health/body/basal-metabolic-rate-bmr", art: "art-nu3")
    static let plate = Item(title: "The Healthy Eating Plate", publisher: "Harvard", address: "https://nutritionsource.hsph.harvard.edu/healthy-eating-plate/", art: "art-nu1")
    static let foodJournal = Item(title: "Food journaling: benefits and tips", publisher: cc, address: "https://health.clevelandclinic.org/how-to-keep-a-food-journal", art: "art-j1")
    static let water = Item(title: "Water: how much should you drink every day?", publisher: "Mayo Clinic", address: "https://www.mayoclinic.org/healthy-lifestyle/nutrition-and-healthy-eating/in-depth/water/art-20044256", art: "art-sm6")
    static let howMuchSleep = Item(title: "How much sleep is enough?", publisher: nih, address: "https://www.nhlbi.nih.gov/health/sleep-deprivation/how-much-sleep", art: "art-sp1")
    static let sleepHabits = Item(title: "Healthy sleep habits", publisher: nih, address: "https://www.nhlbi.nih.gov/health/sleep-deprivation/healthy-sleep-habits", art: "art-sp2")
    static let sleepHealth = Item(title: "How sleep affects your health", publisher: nih, address: "https://www.nhlbi.nih.gov/health/sleep-deprivation/health-effects", art: "art-sp4")
    static let stages = Item(title: "Stages of sleep: what happens in a sleep cycle", publisher: sf, address: "https://www.sleepfoundation.org/stages-of-sleep", art: "art-sp8")
    static let deepSleep = Item(title: "How much deep sleep do you need?", publisher: sf, address: "https://www.sleepfoundation.org/stages-of-sleep/deep-sleep", art: "art-sp1")
    static let sleepDebt = Item(title: "Sleep debt: the hidden cost of too little rest", publisher: sf, address: "https://www.sleepfoundation.org/how-sleep-works/sleep-debt-and-catch-up-sleep", art: "art-sp2")
    static let naps = Item(title: "Napping: benefits and tips", publisher: sf, address: "https://www.sleepfoundation.org/napping", art: "art-sp4")
    static let sleepDiary = Item(title: "How to track your sleep and spot patterns", publisher: sf, address: "https://www.sleepfoundation.org/sleep-diary", art: "art-j5")
    static let stress = Item(title: "Stress: symptoms, management and prevention", publisher: cc, address: "https://my.clevelandclinic.org/health/diseases/11874-stress", art: "art-sm3")
    static let relieveStress = Item(title: "20 ways to relieve stress", publisher: cc, address: "https://health.clevelandclinic.org/how-to-relieve-stress", art: "art-sm6")
    static let fightOrFlight = Item(title: "What happens in the fight-or-flight response", publisher: cc, address: "https://health.clevelandclinic.org/what-happens-to-your-body-during-the-fight-or-flight-response", art: "art-sm1")
    static let relax = Item(title: "Meditation, relaxation and their benefits", publisher: cc, address: "https://my.clevelandclinic.org/health/treatments/6409-stress-management-and-emotional-health", art: "art-sm4")
    static let cycle = Item(title: "The menstrual cycle and its phases", publisher: cc, address: "https://my.clevelandclinic.org/health/articles/10132-menstrual-cycle", art: "art-hc1")
    static let luteal = Item(title: "The luteal phase: symptoms and length", publisher: cc, address: "https://my.clevelandclinic.org/health/articles/24417-luteal-phase", art: "art-hc3")
    static let ramadan = Item(title: "Stay healthy during Ramadan", publisher: "World Health Organization", address: "https://www.emro.who.int/noncommunicable-diseases/campaigns/stay-healthy-during-ramadan.html", art: "art-ra1")

    static func of(_ id: MetricID) -> [Item] {
        switch id {
        case .recovery: [activeRecovery, overtraining, afterWorkout, hrv]
        case .hrv: [hrv, heartRecovery, fightOrFlight]
        case .restingHR: [heartRate, targetHR]
        case .respiratoryRate: [vitalNorms, vitals]
        case .skinTemp: [temperature, vitals]
        case .vitals, .labs, .limits: [vitals, vitalNorms, temperature]
        case .strain, .strainTarget: [zones, overtraining, targetHR]
        case .zones: [zones, zone2, reserve, targetHR]
        case .activities: [strength, movement, afterWorkout]
        case .steps: [movement, aging]
        case .calories: [bmr, plate, movement]
        case .nutrition: [plate, foodJournal, bmr]
        case .hydration: [water, plate]
        case .sleep, .sleepScore: [sleepHabits, howMuchSleep, stages, sleepHealth]
        case .sleepStages: [stages, deepSleep]
        case .naps: [naps, sleepDebt]
        case .sleepNeed, .sleepGoal, .alarm: [howMuchSleep, sleepDebt, sleepHabits]
        case .caffeine: [sleepHabits, sleepHealth]
        case .stress: [stress, fightOrFlight, relieveStress]
        case .breathing: [relax, relieveStress, fightOrFlight]
        case .longevity: [aging, strength, vo2]
        case .vo2max: [vo2, heartRecovery, zone2]
        case .journal, .patterns: [sleepDiary, foodJournal]
        case .cycle: [cycle, luteal]
        case .ramadan: [ramadan, naps, water]
        case .achievements: [sleepDiary, movement]
        case .coach: [aging, sleepHealth, movement]
        }
    }

    /// Every article once, for the full list.
    struct Topic { let title: String; let items: [Item] }
    static let topics: [Topic] = [
        Topic(title: "Sleep", items: [howMuchSleep, sleepHabits, sleepHealth, stages, deepSleep, sleepDebt, naps, sleepDiary]),
        Topic(title: "Heart", items: [hrv, heartRate, heartRecovery, vitals, vitalNorms, temperature]),
        Topic(title: "Fitness", items: [zones, zone2, reserve, targetHR, vo2, strength, movement, activeRecovery, afterWorkout, overtraining]),
        Topic(title: "Stress", items: [stress, fightOrFlight, relieveStress, relax]),
        Topic(title: "Nutrition", items: [plate, bmr, foodJournal, water, ramadan]),
        Topic(title: "Healthy living", items: [aging, cycle, luteal]),
    ]
}
