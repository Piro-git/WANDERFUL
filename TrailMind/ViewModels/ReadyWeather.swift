import Foundation
import Observation

/// Loads the forecast of the day once and keeps it while the tour is moved within that day.
@Observable
final class ReadyWeather {
    nonisolated deinit {} // Avoid the iOS 26.0–26.2 isolated deinit crash (swiftlang/swift#88036).

    enum Phase {
        case idle, loading
        case ready(RouteDayWeather)
        case unavailable(RouteWeather.State)
        case failed
    }

    private(set) var phase: Phase = .idle

    /// A new request is only needed for another day, another route or after a retry.
    struct Request: Equatable {
        let route: UUID
        let day: OutingDay
        let attempt: Int
    }

    var day: RouteDayWeather? { if case let .ready(day) = phase { day } else { nil } }

    /// Asks Apple Weather and asks again when the forecast expires. Runs until it is cancelled.
    func follow(route: TrailRoute, start: Date?, client: any RouteWeatherProviding) async {
        guard let start else { phase = .idle; return }
        phase = .loading
        while !Task.isCancelled {
            do {
                switch try await client.day(route: route, start: start) {
                case let .available(day):
                    guard !Task.isCancelled else { return }
                    phase = .ready(day)
                    guard let expiry = day.expiresAt else { return }
                    try await Task.sleep(for: .seconds(max(60, expiry.timeIntervalSinceNow)))
                case let .unavailable(state):
                    guard !Task.isCancelled else { return }
                    phase = .unavailable(state)
                    return
                }
            } catch {
                guard !Task.isCancelled, !(error is CancellationError) else { return }
                phase = .failed
                return
            }
        }
    }
}
