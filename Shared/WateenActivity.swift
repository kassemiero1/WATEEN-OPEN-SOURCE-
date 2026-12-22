import ActivityKit
import Foundation

/// Live Activity shared by the app (starts it) and the widget extension (draws it).
struct WateenActivityAttributes: ActivityAttributes {
    enum Kind: String, Codable, Hashable { case fasting, caffeine }

    struct ContentState: Codable, Hashable {
        var title: String
        var detail: String
        var start: Date
        var end: Date
    }

    var kind: Kind
}
