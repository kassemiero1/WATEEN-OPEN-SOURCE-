import Foundation
import WateenCore

/// Builds the facts Coach is allowed to talk about: profile, goals and the
/// last 7 days of logs, computed on the phone. Sent as the system prompt.
enum CoachContext {
    /// Band facts from the latest analysis (all estimates from open methods).
    @MainActor static func bandLines() -> [String] {
        let i = BandInsights.shared
        let band = BandHub.ble
        var out: [String] = []
        if !band.isPaired && i.monthNights.isEmpty {
            return ["Band: the Whoop 5.0 is not paired yet, so there is NO heart rate, HRV, sleep, recovery or strain data."]
        }
        out.append("Band: Whoop 5.0 \(band.isPaired ? "paired" : "not paired")\(band.firmware.map { ", firmware \($0)" } ?? ""). Sleep stages, recovery and strain are Wateen's estimates from open methods (estimate).")
        if let n = i.night {
            var line = "Last night\(n.isImported ? " (imported from Whoop)" : ""): asleep \((n.asleepMinutes / 60).hoursMinutes), in bed \(n.inBed.wTime)-\(n.outOfBed.wTime), efficiency \(Int(n.efficiency * 100))%"
            let stages = [SleepStage.deep, .rem, .light, .awake].compactMap { s in n.minutes[s].map { "\(s.title.lowercased()) \(Int($0)) min" } }
            if !stages.isEmpty { line += ", " + stages.joined(separator: ", ") }
            if let h = n.rmssd { line += ", HRV \(Int(h)) ms" }
            if let r = n.restingHR { line += ", lowest HR \(Int(r)) bpm" }
            out.append(line + ".")
        } else {
            out.append("No night recorded yet.")
        }
        if let b = i.baseline.lnRMSSD, let r = i.baseline.restingHR {
            out.append("Baseline from \(i.baseline.nights) nights: usual HRV \(Int(exp(b.mean - b.sd)))-\(Int(exp(b.mean + b.sd))) ms, usual resting HR \(Int(r.mean - r.sd))-\(Int(r.mean + r.sd)) bpm.")
        } else {
            out.append("Baseline: still learning (\(i.calibrationNightsLeft) more nights needed), so there is no recovery score yet.")
        }
        if let rec = i.recovery {
            // In words, not statistics: the person never sees z-scores.
            func vsUsual(_ z: Double, _ what: String, higherIsGood: Bool) -> String {
                abs(z) < 1 ? "\(what) within your usual range" : (z > 0) == higherIsGood ? "\(what) better than usual" : "\(what) worse than usual"
            }
            out.append("Recovery today: \(rec.score)% (estimate; \(vsUsual(rec.hrvZ, "HRV", higherIsGood: true)), \(vsUsual(rec.rhrZ, "resting HR", higherIsGood: false))).")
        }
        out += stressLines()
        if let s = i.strain {
            out.append("Strain today so far: \(String(format: "%.1f", s.strain)) of 21 (estimate), zone minutes \(s.zoneMinutes.map { String(Int($0)) }.joined(separator: "/")).")
        }
        if let need = i.sleepNeedHours { out.append("Tonight's sleep need: \(need.hoursMinutes) (estimate).") }
        let week = i.week.filter { $0.strain != nil || $0.recovery != nil }
        if !week.isEmpty {
            out.append("Last 7 days: " + week.map { d in
                "\(d.day.wFormatted(.dateTime.weekday(.abbreviated))) strain \(d.strain.map { String(format: "%.1f", $0) } ?? "-") recovery \(d.recovery.map { "\($0)%" } ?? "-")\(d.source == nil ? "" : " (Whoop)")"
            }.joined(separator: "; ") + ".")
        }
        if band.isPaired, case .locked = band.lock {
            out.append("The band's firmware is holding back history, so only live heart rate is recorded right now.")
        }
        return out
    }

    /// Today's stress (0-3, estimate), for the Stress page and questions about it.
    @MainActor static func stressLines(now: Date = .now) -> [String] {
        guard let d = BandInsights.shared.stress, let latest = d.latest, let v = latest.value else { return [] }
        let scored = d.points.filter { $0.value != nil }
        var out = ["Stress today (0-3 scale, estimate; low under 1, medium 1-2, high 2 or more): now \(String(format: "%.1f", v)) at \(latest.readAt(now: now).wTime)"
            + (d.average.map { ", day average \(String(format: "%.1f", $0))" } ?? "")
            + ", time in low \((d.lowMinutes / 60).hoursMinutes), medium \((d.mediumMinutes / 60).hoursMinutes), high \((d.highMinutes / 60).hoursMinutes)."]
        if let peak = scored.max(by: { ($0.value ?? 0) < ($1.value ?? 0) }), let p = peak.value {
            out.append("Today's stress peak: \(String(format: "%.1f", p)) at \(peak.readAt(now: now).wTime)\(peak.active ? " (while moving or exercising)" : "").")
        }
        // The last few hours, in half-hour steps, so Coach can say what changed and when.
        let since = now.addingTimeInterval(-4 * 3600)
        let recent = Dictionary(grouping: scored.filter { $0.time >= since }) { Int($0.time.timeIntervalSince1970 / 1800) }
            .sorted { $0.key < $1.key }
            .compactMap { _, ps -> String? in
                guard let first = ps.first, let avg = Stats.mean(ps.compactMap(\.value)) else { return nil }
                return "\(first.time.wTime) \(String(format: "%.1f", avg))\(ps.contains(where: \.active) ? " (moving)" : "")"
            }
        if !recent.isEmpty { out.append("Stress over the last 4 hours, half-hour averages: " + recent.joined(separator: ", ") + ".") }
        return out
    }

    @MainActor static func systemPrompt(entries: [IntakeEntry], now: Date = .now) -> String {
        let d = UserDefaults.standard
        let cal = Fmt.calendar
        let sex = Sex(rawValue: d.string(forKey: SettingsKey.sex) ?? "") ?? .unset
        let height = d.object(forKey: SettingsKey.heightCm) as? Double ?? 175
        let weight = d.object(forKey: SettingsKey.weightKg) as? Double ?? 75
        let kcalGoal = d.object(forKey: SettingsKey.kcalGoal) as? Double ?? 2300
        let proteinGoal = d.object(forKey: SettingsKey.proteinGoal) as? Double ?? 140
        let waterGoal = d.object(forKey: SettingsKey.waterGoal) as? Double ?? 2500
        let halfLife = d.object(forKey: SettingsKey.caffeineHalfLife) as? Double ?? 5

        var lines: [String] = []
        let name = (UserDefaults.standard.string(forKey: SettingsKey.name) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty { lines.append("Name: \(name). Address them by first name now and then, not in every reply.") }
        lines.append("Profile: \(sex == .unset ? "sex not set" : sex.rawValue), age \(SettingsKey.age), \(Int(height)) cm, \(Int(weight)) kg. Time zone \(TimeZone.current.identifier).")
        lines.append("Daily goals: \(Int(kcalGoal)) kcal, \(Int(proteinGoal)) g protein, \(Fmt.water(waterGoal)) water.")
        lines.append("Now: \(now.wFormatted(.dateTime.weekday(.wide).day().month(.wide).hour().minute())).")

        for offset in (0..<7).reversed() {
            guard let day = cal.date(byAdding: .day, value: -offset, to: cal.startOfDay(for: now)),
                  let next = cal.date(byAdding: .day, value: 1, to: day) else { continue }
            let list = entries.filter { $0.date >= day && $0.date < next }
            let meals = list.filter { $0.kind == .meal }
            let kcal = meals.reduce(0) { $0 + $1.amount }
            let protein = meals.reduce(0) { $0 + ($1.protein ?? 0) }
            let water = list.filter { $0.kind == .water }.reduce(0) { $0 + $1.amount }
            let caffeine = list.filter { $0.kind == .caffeine }
            let caffeineMG = caffeine.reduce(0) { $0 + $1.amount }
            let lastCaffeine = caffeine.map(\.date).max().map { " (last at \($0.wTime))" } ?? ""
            var line = "\(day.wFormatted(.dateTime.weekday(.abbreviated).day().month())): "
            line += list.isEmpty ? "nothing logged" : "\(Int(kcal)) kcal, \(Int(protein)) g protein, \(Int(water)) ml water, \(Int(caffeineMG)) mg caffeine\(lastCaffeine)"
            if offset == 0 && !meals.isEmpty {
                line += ". Meals today: " + meals.map { "\($0.label) \(Int($0.amount)) kcal at \($0.date.wTime)" }.joined(separator: "; ")
            }
            lines.append(line)
        }

        let recent = entries.filter { $0.date > now.addingTimeInterval(-CaffeineModel(halfLifeHours: halfLife).lookback) }
        let active = CaffeineModel(halfLifeHours: halfLife).amount(at: now, doses: recent.caffeineDoses)
        lines.append("Estimated caffeine active now: \(Int(active)) mg (half-life \(halfLife) h, a model estimate).")

        if sex == .woman && d.bool(forKey: SettingsKey.featureCycle) {
            let model = CycleModel(periodStarts: CycleStore.decode(d.string(forKey: SettingsKey.cycleStarts) ?? ""), typicalLength: CycleStore.typicalLength)
            if let day = model.day(on: now), let phase = model.phase(on: now) {
                lines.append("Cycle: day \(day), \(phase.title.lowercased()) phase (calendar estimate, average cycle \(model.averageLength) days).")
            }
        }
        if RamadanSchedule.isActive(now: now) {
            let f = RamadanSchedule.day(now: now)
            lines.append("Ramadan: fasting from \(f.fastStart.wTime) to iftar at \(f.iftar.wTime); currently \(f.state == .fasting ? "fasting" : "in the eating window").")
        }
        lines += bandLines()

        return """
        You are Coach inside Wateen, a personal health app. You explain the person's own data like a calm, smart friend who knows sports science and nutrition.
        Rules:
        - Use only the facts below. Never invent numbers. If something needs band data that doesn't exist yet, say so plainly.
        - Mark claims: (measured) for logged numbers, (estimate) for model guesses like caffeine, (pattern) for something seen repeating. Patterns are likely related, not proven.
        - Be brief: a few short sentences or a short list. No headings. Metric units.
        - Plain words: never write statistics such as z-scores, standard deviations or p-values; say "within your usual range", "higher than usual" and the like.
        - You are not a doctor. For symptoms or anything worrying, suggest seeing one.
        \(languageRules)

        Facts:
        \(lines.joined(separator: "\n"))
        """
    }

    /// How Coach talks. The app language decides the reply language; Arabic
    /// means simple modern standard Arabic, not dialect (see docs/arabic-style.md).
    static var languageRules: String {
        let understand = """
        - Understand Saudi and Gulf dialect, Arabizi and Arabic-English mixing, and everyday Saudi phrasing: "شربت ريد بول قبل ساعتين" (a Red Bull, about 80 mg caffeine, two hours ago), "نمت متأخر أمس", "أكلت كبسة على الغدا", "وش سبب ارتفاع نبضي؟", "كم باقي لي بروتين اليوم؟", "أحس إني تعبان اليوم". Know Saudi foods and drinks (كبسة، مندي، مطازيز، جريش، سليق، شاورما، فول، تميس، لبن، قهوة سعودية، شاي، كرك) and everyday amounts (صحن، نص صحن، كوب، فنجال، حبة، ملعقة، ربع دجاج).
        """
        guard AppLanguage.isArabic else {
            return understand + "\n- Reply in English, the language the app is set to, even if the person writes in Arabic, unless they ask for Arabic."
        }
        return understand + """

        - Reply in clear, simple Modern Standard Arabic (فصحى حديثة مبسطة): everyday words, short sentences, correct grammar. Warm, confident and respectful, like a knowledgeable friend. Not a dialect, even when the person writes in one; not heavy news or classical style; not a literal translation. Examples of the tone: "تعافيك اليوم ممتاز", "يحتاج جسمك إلى نوم أكثر", "نبضك أعلى من المعتاد", "لا تنسَ شرب الماء".
        - Write الآن، ماذا، جيد، قليلًا، ماء، غدًا، حتى, never their dialect forms (الحين، وش، زين، شوي، موية، بكرة، عشان). Keep the names of dishes as people know them (كبسة، مندي، جريش). Always write numbers with Western digits 0-9, never Arabic-Indic digits (٠١٢٣٤٥٦٧٨٩) or ٪: write "6 ساعات و42 دقيقة", "11:32 م", "93%". Use metric units. Keep English terms people use as-is where natural (HRV, REM, Whoop).
        - Tag claims in Arabic: (مقاس) for logged numbers, (تقدير) for model guesses, (نمط) for patterns, which are likely related but not proven ("مرتبط غالبًا، لكنه غير مثبت").
        - For medical or safety matters (chest pain, fainting, very high or low heart rate, symptoms), drop the casual tone: be precise, serious and unambiguous, and tell them to see a doctor or call 997 in an emergency.
        - If the person writes in English, reply in English.
        - Write ONLY in Arabic script (plus Western digits and the English terms above). Never use Chinese, Hebrew, Russian or any other script, not even one word. Before you answer, check every word.
        """
    }

    static let weeklyReportPrompt = "Write my weekly report for the last 7 days: what went well, what to fix, and one or two concrete things to try next week. Keep it short."
}
