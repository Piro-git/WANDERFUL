import Foundation
import SwiftUI

/// Buddy's side of a conversation about a tour.
protocol BuddyTalkServing: Sendable {
    func answer(_ question: BuddyTalkQuestion) async throws -> BuddyTalkAnswer
}

extension EnvironmentValues {
    @Entry var buddyTalkClient: (any BuddyTalkServing)?
}

/// Everything Buddy gets to read. A route goes along as a few measured numbers, never as a line.
struct BuddyTalkQuestion: Sendable, Equatable {
    /// What happened when nobody typed anything.
    enum Event: String, Sendable { case built, changed }

    struct Route: Encodable, Sendable, Equatable {
        struct Day: Encodable, Sendable, Equatable {
            let kilometers: Double
            let end: String
        }
        let name: String
        let kilometers: Double
        let ascentMeters: Int
        let hours: Double
        let days: [Day]
        let stops: [String]
    }

    var lines: [BuddyTalk.Line]
    var plan: TalkPlan
    var routes: [Route] = []
    /// The picked route, counted from 1.
    var chosen = 1
    var event: Event?
    /// The numbers of the changed route as they were.
    var before: Route?
    var language: AppLanguage
    var today = OutingDay(.now)
}

struct BuddyTalkAnswer: Decodable, Sendable, Equatable {
    enum Action: String, Decodable, Sendable { case talk, build, change, take }

    let say: String
    let ask: String
    let answers: [String]
    let ready: Bool
    let action: Action
    var change: String?
    /// Counted from 1, in the order the routes were sent.
    var route: Int?
    let plan: TalkPlan
    /// A filter turned the last words down; `say` is the honest answer to that.
    var declined: Bool?
}

/// Talking is used up for today or switched off on the server. Planning goes on.
struct BuddyIsResting: Error {}

extension BuddyTalkQuestion.Route {
    init(_ route: TrailRoute, number: Int, language: AppLanguage) {
        func short(_ value: Double) -> Double { (value * 10).rounded() / 10 }
        let stages = HikingStage.of(route)
        name = "Tour \(number)"
        kilometers = short(route.distanceKilometers)
        ascentMeters = max(0, route.elevationGainMeters)
        hours = max(0.1, short(route.durationHours))
        days = stages.prefix(14).enumerated().map { index, stage in
            let end = index == stages.count - 1 ? RouteLocalizedCopy.shortPlace(route.waypoints.last?.name) : RouteLocalizedCopy.shortPlace(stage.town?.name)
            return Day(kilometers: short(stage.kilometers), end: String((end ?? "").prefix(100)))
        }
        stops = route.dynamicResearchStops.prefix(8).map { String($0.name.prefix(120)) }
    }
}

struct BackendBuddyTalkClient: BuddyTalkServing {
    let post: PlanningPost

    /// The same server and session rules as planning. Nil where planning online is not set up.
    static let standard: BackendBuddyTalkClient? = BackendRouteEditClient.standard.map {
        BackendBuddyTalkClient(post: PlanningPost(baseURL: $0.baseURL, session: $0.session, authorizer: $0.authorizer))
    }

    func answer(_ question: BuddyTalkQuestion) async throws -> BuddyTalkAnswer {
        guard OnlinePlanningConsent.isGranted() else { throw CancellationError() }
        let data = try await post.send(Self.requestBody(question), to: "api/plan-talk", cost: 3, timeout: 50)
        do { return try JSONDecoder().decode(BuddyTalkAnswer.self, from: data) }
        catch { throw OutdoorAdventurePlanningClientFailure.invalidResponse }
    }

    static func requestBody(_ question: BuddyTalkQuestion) throws -> Data {
        struct Message: Encodable { let from: String; let text: String }
        struct Body: Encodable {
            let schemaVersion = 1
            let locale: String
            let today: String
            let messages: [Message]
            let plan: TalkPlan
            let routes: [BuddyTalkQuestion.Route]?
            let chosen: Int?
            let event: String?
            let before: BuddyTalkQuestion.Route?
        }
        let messages = question.lines.filter(\.isSent).suffix(BuddyTalk.lineLimit).map {
            Message(from: $0.from.rawValue, text: BuddyTalk.clean($0.all, limit: $0.from == .person ? BuddyTalk.personLimit : BuddyTalk.buddyLimit))
        }
        return try JSONEncoder().encode(Body(
            locale: question.language == .german ? "de" : "en", today: TalkPlan.date(question.today), messages: messages, plan: question.plan,
            routes: question.routes.isEmpty ? nil : question.routes, chosen: question.routes.isEmpty ? nil : question.chosen, event: question.event?.rawValue,
            before: question.event == .changed ? question.before : nil))
    }
}
