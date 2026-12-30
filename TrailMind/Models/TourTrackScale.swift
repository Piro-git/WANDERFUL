import Foundation

/// One day as a bar: from early morning to evening, with room to move the tour both ways.
nonisolated struct TourTrackScale: Equatable {
    /// Longer tours don't fit on one day's bar.
    static let longestHours = 14.0
    static let stepHours = 0.25

    let midnight: Date
    /// Hours after midnight at both ends of the bar.
    let lower: Double
    let upper: Double
    let earliest: Double
    let duration: Double
    private let calendar: Calendar

    /// Built from the settled start, so the bar keeps its scale while the tour is being moved.
    init(start: Date, durationHours: Double, now: Date = .now, calendar: Calendar = .current) {
        self.calendar = calendar
        duration = durationHours
        midnight = calendar.startOfDay(for: start)
        let first = start.timeIntervalSince(midnight) / 3_600
        lower = min(7, max(0, first.rounded(.down) - 1))
        upper = max(19, (first + durationHours).rounded(.up) + 1)
        let soonest = (now.timeIntervalSince(midnight) / 3_600 / Self.stepHours).rounded(.up) * Self.stepHours
        earliest = min(max(lower, soonest), first)
    }

    static func fits(durationHours: Double) -> Bool { durationHours > 0 && durationHours <= longestHours }

    private var latest: Double { max(earliest, min(((upper - duration) / Self.stepHours).rounded(.down) * Self.stepHours, 24 - Self.stepHours)) }

    func fraction(_ date: Date) -> Double { fraction(hours: date.timeIntervalSince(midnight) / 3_600) }
    func fraction(hours: Double) -> Double { min(max((hours - lower) / (upper - lower), 0), 1) }

    /// The start that belongs to a place on the bar, in steps of a quarter of an hour.
    func start(at fraction: Double) -> Date { start(hours: lower + fraction * (upper - lower)) }

    func start(moving date: Date, by fraction: Double) -> Date {
        start(hours: date.timeIntervalSince(midnight) / 3_600 + fraction * (upper - lower))
    }

    private func start(hours: Double) -> Date {
        let snapped = (hours / Self.stepHours).rounded() * Self.stepHours
        return midnight.addingTimeInterval(min(max(snapped, earliest), latest) * 3_600)
    }

    struct Label: Equatable, Identifiable {
        /// Hours after midnight.
        let id: Int
        let hour: Int
    }

    /// Every second hour, or every third on a long bar. The hour is the one on the clock, also when the clocks change.
    var labels: [Label] {
        let step = upper - lower > 14 ? 3 : 2
        let first = Int(lower) + (Int(lower) % step == 0 ? step : step - Int(lower) % step)
        return stride(from: first, to: Int(upper.rounded(.up)), by: step).map { offset in
            Label(id: offset, hour: calendar.component(.hour, from: midnight.addingTimeInterval(Double(offset) * 3_600)))
        }
    }
}
