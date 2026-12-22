import Foundation

/// One CSV with everything on the scoreboard, so the person can share it for a
/// closer look. "version" rows are each version's scores; "night" rows are every
/// value next to Whoop's. No serials, tokens or raw beats are included.
public enum ScoresExport {
    public static func csv(boards: [MetricBoard], inUse: [BakeoffMetric: String], timeZone: TimeZone = .current) -> String {
        let iso = ISO8601DateFormatter()
        iso.timeZone = timeZone
        iso.formatOptions = [.withInternetDateTime]
        func esc(_ s: String) -> String {
            s.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" }) ? "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : s
        }
        func num(_ d: Double?) -> String { d.map { String(format: "%.4g", $0) } ?? "" }
        var lines = ["kind,metric,day,label,held_out,version_id,version_name,value,whoop,train_miss,train_se,bias,test_miss,train_nights,test_nights,complexity,in_use,calibration"]
        for b in boards {
            for v in b.ranked {
                let cal = b.calibration[v.info.id].map { $0.map { String(format: "%.4g", $0) }.joined(separator: " ") } ?? ""
                lines.append(["version", b.metric.rawValue, "", "", "", esc(v.info.id), esc(v.info.name), "", "",
                              num(v.miss), num(v.missSE), num(v.bias), num(v.testMiss), "\(v.pairs)", "\(v.testPairs)",
                              "\(v.complexity)", inUse[b.metric] == v.info.id ? "1" : "0", cal].joined(separator: ","))
            }
            let test = Holdout.testDays(b.nights)
            for n in b.nights.sorted(by: { $0.day < $1.day }) {
                for (id, x) in n.values.sorted(by: { $0.key < $1.key }) {
                    lines.append(["night", b.metric.rawValue, iso.string(from: n.day), esc(n.label ?? ""), test.contains(n.day) ? "1" : "0",
                                  esc(id), "", num(x), num(n.reference), "", "", "", "", "", "", "", "", ""].joined(separator: ","))
                }
                if n.values.isEmpty, let r = n.reference {
                    lines.append(["night", b.metric.rawValue, iso.string(from: n.day), esc(n.label ?? ""), "0",
                                  "", "", "", num(r), "", "", "", "", "", "", "", "", ""].joined(separator: ","))
                }
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }
}
