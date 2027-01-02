import Foundation

/// A tour that is talked over with Buddy before it is planned. It stays on this phone;
/// the server answers one sentence at a time and keeps nothing.
nonisolated struct BuddyTalk: Codable, Identifiable, Equatable, Sendable {
    struct Line: Codable, Identifiable, Equatable, Sendable {
        enum Speaker: String, Codable, Sendable { case person, buddy }
        let id: UUID
        let from: Speaker
        let text: String
        /// Buddy's question at the end, set apart from what comes before.
        var question: String?
        /// The AI turned this down. It stays to be read but is never sent again.
        private(set) var wasDeclined: Bool?

        init(id: UUID = UUID(), from: Speaker, text: String, question: String? = nil) {
            self.id = id
            self.from = from
            self.text = text
            self.question = question
        }

        var all: String { [text, question ?? ""].filter { !$0.isEmpty }.joined(separator: " ") }
        var isSent: Bool { wasDeclined != true }
        mutating func leaveOut() { wasDeclined = true }
    }

    let id: UUID
    /// The trip this is about, once there is one.
    var outing: UUID?
    var lines: [Line] = []
    var plan = TalkPlan()
    /// Short answers to the last question.
    var answers: [String] = []
    /// Enough is known to plan.
    var isReady = false
    var updatedAt: Date

    /// The server reads no more than this.
    static let lineLimit = 60
    static let personLimit = 600
    static let buddyLimit = 900

    init(id: UUID = UUID(), outing: UUID? = nil, plan: TalkPlan = TalkPlan(), now: Date = .now) {
        self.id = id
        self.outing = outing
        self.plan = plan
        updatedAt = now
    }

    /// The server counts in UTF-16 and takes no angle brackets.
    static func clean(_ text: String, limit: Int) -> String {
        let words = text.map { $0 == "<" || $0 == ">" ? " " : $0 }.split { $0.isWhitespace || $0.unicodeScalars.allSatisfy { $0.properties.generalCategory == .control } }
        var text = words.map { String($0) }.joined(separator: " ")
        while text.utf16.count > limit { text.removeLast() }
        return text
    }

    var hasBegun: Bool { lines.contains { $0.from == .person } }

    /// The last words were turned down, and `answer` says so. If the same had just happened
    /// before, the reason lies further back and only the plan goes on.
    mutating func leaveOutLastWords(_ answer: String) {
        let isAgain = lines.dropLast().last?.isSent == false
        for index in lines.indices where isAgain || index == lines.count - 1 { lines[index].leaveOut() }
        var line = Line(from: .buddy, text: answer)
        line.leaveOut()
        add(line)
    }

    mutating func add(_ line: Line, now: Date = .now) {
        lines.append(line)
        if lines.count > Self.lineLimit { lines.removeFirst(lines.count - Self.lineLimit) }
        updatedAt = now
    }
}

/// What both have agreed on so far. Empty, 0 or `open` means nobody has decided.
nonisolated struct TalkPlan: Codable, Equatable, Sendable {
    /// Roughly where the region lies. Only used to look up real places there.
    struct Center: Codable, Equatable, Sendable {
        let latitude: Double
        let longitude: Double
        let kilometers: Double
    }
    enum Shape: String, Codable, Sendable { case open, loop, oneWay = "one_way", severalDays = "several_days" }
    enum Effort: String, Codable, Sendable { case open, easy, moderate, hard }
    enum Lodging: String, Codable, Sendable { case open, hotel, hostel, hut, campsite }
    enum Wish: String, Codable, Sendable { case forest, water, viewpoint, quiet, food }
    enum Activity: String, Codable, Sendable { case hiking, trailRunning, biking }

    var title = ""
    var area = ""
    var center: Center?
    var start = ""
    var finish = ""
    var shape = Shape.open
    var activity = Activity.hiking
    var days = 0
    /// Per day on a tour over several days.
    var kilometers = 0.0
    var effort = Effort.open
    var people = 0
    var lodging = Lodging.open
    var wishes: [Wish] = []
    var places: [String] = []
    var note = ""
    /// yyyy-MM-dd
    var date = ""

    var hasPlace: Bool { !area.isEmpty || !start.isEmpty }
    var firstDay: OutingDay? {
        let parts = date.split(separator: "-").compactMap { Int($0) }
        return parts.count == 3 ? OutingDay(year: parts[0], month: parts[1], day: parts[2]) : nil
    }

    static func date(_ day: OutingDay) -> String { String(format: "%04d-%02d-%02d", day.year, day.month, day.day) }
}

extension TalkPlan {
    /// What a trip already says.
    init(outing: Outing, today: OutingDay = OutingDay(.now)) {
        self.init()
        title = BuddyTalk.clean(outing.title, limit: 60)
        area = BuddyTalk.clean(outing.area ?? PlanWords.place(inTitle: outing.title) ?? "", limit: 80)
        days = outing.dayCount
        shape = outing.dayCount > 1 ? .severalDays : .open
        people = outing.isTogether ? outing.members.count + 1 : 0
        if let day = outing.firstDay, day >= today { date = Self.date(day) }
    }

    struct Fact: Identifiable, Equatable {
        let symbol: String
        let text: String
        var id: String { symbol + text }
    }

    /// The agreed points in a few words each, in the order people think of them.
    func facts(_ language: AppLanguage) -> [Fact] {
        let german = language == .german
        func text(_ english: String, _ german_: String) -> String { german ? german_ : english }
        var facts: [Fact] = []
        func add(_ symbol: String, _ text: String) { if !text.isEmpty { facts.append(Fact(symbol: symbol, text: text)) } }
        if !area.isEmpty { add("mappin", area) }
        if !start.isEmpty { add("flag", text("from \(start)", "ab \(start)")) }
        if !finish.isEmpty { add("flag.checkered", text("to \(finish)", "bis \(finish)")) }
        if days > 0 { add("calendar", days == 1 ? text("1 day", "1 Tag") : text("\(days) days", "\(days) Tage")) }
        else if shape == .loop { add("arrow.triangle.capsulepath", text("loop", "Runde")) }
        if let day = firstDay?.date() { add("calendar.badge.clock", day.formatted(.dateTime.day().month(.abbreviated).locale(language.locale))) }
        if people > 1 { add("person.2", text("\(people) people", "zu \(Self.german(people))")) }
        if kilometers > 0 {
            let length = text("about \(Int(kilometers.rounded())) km", "etwa \(Int(kilometers.rounded())) km")
            add("ruler", days > 1 ? length + text(" a day", " am Tag") : length)
        }
        switch activity {
        case .hiking: break
        case .trailRunning: add("figure.run", text("trail run", "Trailrun"))
        case .biking: add("bicycle", text("by bike", "mit dem Rad"))
        }
        switch effort {
        case .open: break
        case .easy: add("leaf", text("easy-going", "gemütlich"))
        case .moderate: add("leaf", text("moderate", "mittel"))
        case .hard: add("bolt", text("challenging", "sportlich"))
        }
        switch lodging {
        case .open: break
        case .hotel: add("bed.double", text("hotel or inn", "Hotel oder Gasthof"))
        case .hostel: add("bed.double", text("hostel", "Jugendherberge"))
        case .hut: add("house", text("mountain hut", "Hütte"))
        case .campsite: add("tent", text("campsite", "Campingplatz"))
        }
        for place in places { add("star", place) }
        for wish in wishes { add(Self.symbol(wish), Self.word(wish, german: german)) }
        add("text.quote", note)
        return facts
    }

    private static func german(_ people: Int) -> String {
        ["zweit", "dritt", "viert", "fünft", "sechst", "siebt", "acht"][safe: people - 2] ?? "\(people)."
    }

    private static func symbol(_ wish: Wish) -> String {
        switch wish {
        case .forest: "tree"
        case .water: "drop"
        case .viewpoint: "binoculars"
        case .quiet: "moon.zzz"
        case .food: "fork.knife"
        }
    }

    private static func word(_ wish: Wish, german: Bool) -> String {
        switch wish {
        case .forest: german ? "Wald" : "woods"
        case .water: german ? "Wasser" : "water"
        case .viewpoint: german ? "Aussicht" : "views"
        case .quiet: german ? "Ruhe" : "quiet"
        case .food: german ? "Einkehr" : "food stop"
        }
    }
}

extension PlanDraft {
    /// The agreed plan as an ordinary wish, so a talked-over tour is planned like any other.
    init(_ plan: TalkPlan, profile: HikingPreferenceProfileV1?, language: AppLanguage, now: Date = .now) {
        self.init(profile: profile)
        let german = language == .german
        func text(_ english: String, _ german_: String) -> String { german ? german_ : english }
        selectActivity(ActivityType(plan.activity))
        switch plan.shape {
        case .severalDays: shape = .multiDay
        case .oneWay: shape = .pointToPoint
        case .loop, .open: shape = plan.days > 1 ? .multiDay : plan.finish.isEmpty || plan.finish == plan.start ? .loop : .pointToPoint
        }
        setDays(max(plan.days, PlanDraft.dayRange.lowerBound))
        start = .place
        startPlace = plan.start.isEmpty ? plan.area : plan.start
        startsAtPlace = !plan.start.isEmpty
        if shape != .loop, plan.finish != plan.start { destination = plan.finish }
        if let date = plan.firstDay?.date(minutes: OutingTour.defaultStartMinutes), date > now { plannedStart = date }
        if plan.kilometers > 0, shape != .multiDay {
            measure = .distance
            setDistance(Int(plan.kilometers.rounded()))
        } else if plan.effort == .hard, shape != .multiDay {
            measure = .distance
            setDistance(distanceKm * 3 / 2)
        }
        for wish in plan.wishes {
            switch wish {
            case .forest: toggleWish(.forest)
            case .water: toggleWish(.water)
            case .viewpoint: toggleWish(.viewpoint)
            case .quiet: toggleWish(.quiet)
            case .food: wantsFood = true
            }
        }
        var own: [String] = []
        if !plan.places.isEmpty { own.append(text("via ", "über ") + plan.places.formatted(.list(type: .and).locale(language.locale))) }
        if shape == .multiDay, plan.kilometers > 0 {
            own.append(text("about \(Int(plan.kilometers.rounded())) km a day", "etwa \(Int(plan.kilometers.rounded())) km am Tag"))
        }
        switch plan.effort {
        case .easy: own.append(text("easy-going", "gemütlich"))
        case .hard: own.append(text("challenging", "sportlich"))
        case .moderate, .open: break
        }
        switch plan.lodging {
        case .hotel: own.append(text("nights in a hotel", "Übernachtung im Hotel"))
        case .hostel: own.append(text("nights in a hostel", "Übernachtung in der Jugendherberge"))
        case .hut: own.append(text("nights in a mountain hut", "Übernachtung in der Hütte"))
        case .campsite: own.append(text("nights on a campsite", "Übernachtung auf dem Campingplatz"))
        case .open: break
        }
        if !plan.note.isEmpty { own.append(plan.note) }
        // The most important wishes come first; what no longer fits is left out whole.
        extraWish = own.reduce(into: "") { words, next in
            let longer = words.isEmpty ? next : words + ", " + next
            if longer.count <= PlanDraft.maximumWishLength { words = longer }
        }
        // Without a destination before it, this becomes a sentence of its own.
        if shape == .loop || destination.isEmpty { extraWish = extraWish.prefix(1).uppercased() + extraWish.dropFirst() }
    }
}

private extension ActivityType {
    init(_ activity: TalkPlan.Activity) {
        self = switch activity { case .hiking: .hiking; case .trailRunning: .trailRunning; case .biking: .biking }
    }
}

private nonisolated extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
