import XCTest

enum AppTabButton: String {
    case plan, saved, profile

    /// The words a person sees, in both languages.
    var titles: [String] {
        switch self {
        case .plan: ["Plan", "Planen"]
        case .saved: ["Trips", "Ausflüge"]
        case .profile: ["Profile", "Profil"]
        }
    }
}

extension XCTestCase {
    /// The system tab bar shows its titles at once, but takes over the tabs'
    /// identifiers only after its first change. So look for the visible title.
    @MainActor
    func tabButton(_ tab: AppTabButton, in app: XCUIApplication) -> XCUIElement {
        app.tabBars.buttons.matching(NSPredicate(format: "label IN %@", tab.titles)).firstMatch
    }
}
