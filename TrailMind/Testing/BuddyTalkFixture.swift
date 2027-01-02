#if DEBUG && targetEnvironment(simulator)
import Foundation
import SwiftUI

/// Answers a talk without a network, for UI tests and for looking at screens.
/// Never part of a device build.
struct BuddyTalkFixture: BuddyTalkServing {
    var delay: Duration = .milliseconds(300)

    func answer(_ question: BuddyTalkQuestion) async throws -> BuddyTalkAnswer {
        try await Task.sleep(for: delay)
        let german = question.language == .german
        func text(_ english: String, _ german_: String) -> String { german ? german_ : english }
        var plan = question.plan
        func answer(_ say: String, _ ask: String = "", _ answers: [String] = [], ready: Bool = false, _ action: BuddyTalkAnswer.Action = .talk, change: String? = nil) -> BuddyTalkAnswer {
            BuddyTalkAnswer(say: say, ask: ask, answers: answers, ready: ready, action: action, change: change, route: nil, plan: plan)
        }
        switch question.event {
        case .built?:
            return answer(text("Here it is. The days look even to me.", "Da ist sie. Die Tage sind schön gleichmäßig."), text("Does it suit you?", "Passt sie euch?"),
                          [text("We’ll take it", "Die nehmen wir"), text("Make it shorter", "Mach sie kürzer")], ready: true)
        case .changed?:
            return answer(text("Now it is shorter.", "Jetzt ist sie kürzer."), text("Better?", "Besser so?"), [text("We’ll take it", "Die nehmen wir")], ready: true)
        case nil: break
        }
        let words = question.lines.last?.text.lowercased() ?? ""
        if !question.routes.isEmpty {
            if words.contains("nehmen") || words.contains("take it") { return answer(text("Have fun out there!", "Viel Spaß da draußen!"), ready: true, .take) }
            if words.contains("kürzer") || words.contains("shorter") { return answer(text("On it.", "Mach ich."), ready: true, .change, change: text("Shorter", "Kürzer")) }
        }
        switch question.lines.count(where: { $0.from == .person }) {
        case 1:
            plan.title = plan.title.isEmpty ? text("Harz with friends", "Harz zu viert") : plan.title
            plan.area = plan.area.isEmpty ? "Harz" : plan.area
            let isOneDay = words.contains("ein tag") || words.contains("one day")
            plan.days = isOneDay ? 1 : max(plan.days, 3)
            plan.shape = isOneDay ? .loop : .severalDays
            plan.people = 4
            return answer(text("The Harz suits you. I would go over the Brocken and sleep down in the valleys.", "Der Harz passt gut zu euch. Ich würde über den Brocken gehen und unten in den Orten schlafen."),
                          text("How long may a day be?", "Wie lang darf ein Tag sein?"), [text("Easy-going", "Lieber gemütlich"), text("Medium", "Mittel"), text("A long one is fine", "Ruhig lang")])
        case 2:
            plan.effort = .easy
            plan.places = ["Brocken"]
            return answer(text("Then short days.", "Dann eher kurze Tage."), text("Where would you like to sleep?", "Wo wollt ihr schlafen?"), [text("Hotel or inn", "Hotel oder Gasthof"), text("Campsite", "Campingplatz")])
        default:
            plan.lodging = .hotel
            if plan.days == 1 { return answer(text("Then it’s an easy day in the Harz.", "Dann wird es ein gemütlicher Tag im Harz."), ready: true) }
            return answer(text("Then it’s three easy days in the Harz, over the Brocken, with nights in a hotel.", "Dann werden es drei gemütliche Tage im Harz, über den Brocken, mit Nächten im Hotel."), ready: true)
        }
    }
}

/// The talk in its stages, for looking at it.
struct BuddyTalkReview: View {
    let screen: String
    @Environment(AppLanguageController.self) private var languageController
    @State private var talk = BuddyTalkModel(store: MemoryBuddyTalkStore(), isAllowed: { true })
    @State private var isReady = false

    static let screens: Set<String> = ["talk-start", "talk-question", "talk-ready", "talk-tours", "talk-trouble"]

    var body: some View {
        Group {
            if isReady { BuddyTalkView(talk: talk, outing: nil, language: languageController.language, onShowMap: { _ in }, onClose: {}) } else { Color.clear }
        }
        .task {
            let german = languageController.language == .german
            talk.language = languageController.language
            talk.client = screen == "talk-trouble" ? nil : BuddyTalkFixture(delay: .zero)
            talk.editClient = RouteEditFixture(delay: .zero)
            talk.open(nil)
            isReady = true
            let words = german ? ["Im Mai zu viert in den Harz, drei Tage. Zwei von uns sind nicht so fit.", "Lieber gemütlich", "Entscheide du"]
                : ["Four of us want to spend three days in the Harz in May. Two are not that fit.", "Easy-going", "You decide"]
            let count = switch screen { case "talk-start": 0; case "talk-question", "talk-trouble": 1; default: 3 }
            for sentence in words.prefix(count) {
                talk.say(sentence)
                await settle()
            }
            guard screen == "talk-tours" else { return }
            talk.built([ReviewRoutes.oneWay(days: 3), ReviewRoutes.routes.first].compactMap(\.self))
        }
    }

    private func settle() async { while talk.isBusy { try? await Task.sleep(for: .milliseconds(20)) } }
}
#endif
