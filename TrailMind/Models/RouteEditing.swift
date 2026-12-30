import Foundation

enum RouteEditing {
    /// Single-day hikes and runs from the hiking provider can be changed in place.
    static func isOffered(for route: TrailRoute) -> Bool {
        route.isVerifiedRoutedResult && route.activity != .biking && route.hikingDayCount == nil && route.routeType != .multiDay
            && route.path.count > 1
    }
}
