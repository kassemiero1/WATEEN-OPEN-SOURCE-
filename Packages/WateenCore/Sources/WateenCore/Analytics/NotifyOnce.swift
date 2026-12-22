import Foundation

/// When a notification about something the band measured may go out again.
/// Measurements are refined as data keeps arriving (a night's end, a workout's
/// start move by seconds every refresh), so an exact time can't be the key:
/// that sent the same notification over and over.
public enum NotifyOnce {
    /// One per stretch of time (a nap, a workout). A stretch is new only if it
    /// starts after the last one notified ended; otherwise it is the same one
    /// and only its end moves on. Times are seconds since 1970; 0 means none yet.
    public static func stretch(start: Double, end: Double, lastEnd: Double) -> (send: Bool, lastEnd: Double) {
        if start > lastEnd { return (true, end) }
        return (false, max(lastEnd, end))
    }

    /// One per day: `day` is the start of the day the thing belongs to,
    /// `last` the start of the last day notified (or any time on it).
    public static func daily(day: Double, last: Double) -> Bool { day > last }
}
