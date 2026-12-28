import Charts
import SwiftUI
import WateenCore

/// Swift Charts writes its own axis labels in the phone's digits and calendar (Hijri on
/// a Saudi iPhone). These write them in the app's own, like the rest of the page.
@AxisContentBuilder
func numberAxis(_ values: AxisMarkValues = .automatic) -> some AxisContent {
    AxisMarks(values: values) { v in
        AxisGridLine()
        AxisValueLabel {
            if let n = v.as(Double.self) ?? v.as(Int.self).map(Double.init) { Text(verbatim: String(format: "%g", n).displayDigits) }
        }
    }
}

/// Dates along the bottom: day and month, or month and year when the chart covers many months.
@AxisContentBuilder
func dateAxis(_ first: Date?, _ last: Date?) -> some AxisContent {
    let long = (last ?? .now).timeIntervalSince(first ?? .now) > 300 * 86_400
    AxisMarks(values: .automatic(desiredCount: 4)) { v in
        AxisGridLine()
        AxisValueLabel {
            if let d = v.as(Date.self) { Text(Fmt.format(d, long ? .dateTime.month(.abbreviated).year() : .dateTime.day().month(.abbreviated))) }
        }
    }
}

/// Strain bars (0-21) with recovery dots for the last 7 days.
struct WeekStrainChart: View {
    let week: [DaySummary]

    var body: some View {
        Chart {
            ForEach(week, id: \.day) { d in
                if let s = d.strain {
                    BarMark(x: .value("Day", d.day, unit: .day), y: .value("Strain", s))
                        .foregroundStyle(CategoryGradient.diagonal(CategoryGradient.activity))
                        .cornerRadius(5)
                        .opacity(d.source == nil ? 1 : 0.55)
                }
                if let r = d.recovery {
                    PointMark(x: .value("Day", d.day, unit: .day), y: .value("Recovery", Double(r) / 100 * 21))
                        .foregroundStyle(Palette.recovery)
                        .symbolSize(60)
                }
            }
        }
        .chartYScale(domain: 0...21)
        .chartXAxis { AxisMarks(values: .stride(by: .day)) { _ in AxisValueLabel(format: .dateTime.weekday(.narrow)) } }
        .chartYAxis { AxisMarks(position: .leading, values: [0, 7, 14, 21]) }
        .accessibilityRepresentation { Text(tr("Strain and recovery for the last 7 days")) }
    }
}

/// HRV per night over 30 days with the baseline band (mean ± 1 SD).
struct HRVMonthChart: View {
    let nights: [SleepNight]
    let baseline: Baseline
    @State private var scrub: Date?

    var body: some View {
        let points = nights.compactMap { n in n.rmssd.map { (day: n.outOfBed, ms: $0, imported: n.isImported) } }
        let picked = nearest(points, to: scrub) { $0.day }
        Chart {
            if let b = baseline.lnRMSSD, let first = points.first?.day, let last = points.last?.day {
                RectangleMark(xStart: .value("From", first), xEnd: .value("To", last),
                              yStart: .value("Low", exp(b.mean - b.sd)), yEnd: .value("High", exp(b.mean + b.sd)))
                    .foregroundStyle(Palette.hrv.opacity(0.12))
            }
            ForEach(points, id: \.day) { p in
                LineMark(x: .value("Night", p.day), y: .value("HRV", p.ms))
                    .foregroundStyle(Palette.hrv)
                    .interpolationMethod(.catmullRom)
                PointMark(x: .value("Night", p.day), y: .value("HRV", p.ms))
                    .foregroundStyle(p.imported ? Palette.textTertiary : Palette.hrv)
                    .symbolSize(18)
            }
            if let p = picked {
                ScrubMark(x: p.day, y: p.ms, color: Palette.hrv, value: Fmt.ms(p.ms),
                          detail: Fmt.format(p.day, .dateTime.weekday(.abbreviated).day().month(.abbreviated)))
            }
        }
        .chartScrub($scrub)
        .chartYAxis { numberAxis() }
        .chartXAxis { AxisMarks(values: .stride(by: .day, count: 7)) { v in AxisValueLabel { if let d = v.as(Date.self) { Text(Fmt.format(d, .dateTime.day().month(.abbreviated))) } } } }
        .accessibilityRepresentation {
            Text(tr("HRV for the last 30 nights") + (points.last.map { "، " + tr("Last night %@", Fmt.ms($0.ms)) } ?? ""))
        }
    }
}
