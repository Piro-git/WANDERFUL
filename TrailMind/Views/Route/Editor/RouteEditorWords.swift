import Foundation

/// What Buddy says while a route is being changed. Nothing here promises more than
/// the routing service measured.
struct RouteEditorWords {
    let language: AppLanguage

    func text(_ english: String, _ german: String) -> String { language == .german ? german : english }

    func label(_ command: RouteEditCommand) -> String {
        switch command {
        case .shorter: text("Shorter", "Kürzer")
        case .flatter: text("Flatter", "Flacher")
        case .woods: text("More woods", "Mehr Wald")
        case .reverse: text("Turn around", "Umdrehen")
        case .longer: text("Longer", "Länger")
        }
    }

    func symbol(_ command: RouteEditCommand) -> String {
        switch command {
        case .shorter: "arrow.left.and.right"
        case .flatter: "arrow.down.to.line"
        case .woods: "tree"
        case .reverse: "arrow.left.arrow.right"
        case .longer: "arrow.up.left.and.arrow.down.right"
        }
    }

    func hint(overDays: Bool) -> String {
        overDays ? text("Drag a moon to end a day somewhere else.", "Zieh einen Mond, um den Tag woanders zu beenden.")
            : text("Drag a stop, or hold the map.", "Zieh einen Stopp oder halte die Karte gedrückt.")
    }
    var searching: String { text("Looking for a good way …", "Ich such dir einen guten Weg …") }

    /// Nil when the changed line says enough.
    func remark(_ remark: RouteEditorModel.Remark, overDays: Bool = false) -> String? {
        var sentences: [String] = []
        switch remark.kind {
        case let .done(lost, gained):
            if !gained.isEmpty { sentences.append(text("\(list(gained)) \(gained.count == 1 ? "is" : "are") on the way now.", "\(list(gained)) \(gained.count == 1 ? "liegt" : "liegen") jetzt am Weg.")) }
            if !lost.isEmpty { sentences.append(text("This goes without \(list(lost)).", "Dafür ohne \(list(lost)).")) }
        case let .refused(kept, command): sentences.append(refusal(kept.refusal, detail: kept.detail, command: command, overDays: overDays))
        case .offline: sentences.append(text("I can't get online. Your route stays as it is.", "Ich komme gerade nicht ins Netz. Deine Route bleibt, wie sie ist."))
        case let .failed(failure): sentences.append(failed(failure))
        }
        if let left = remark.left { sentences.append(refusal(left.refusal, detail: left.detail, command: nil, overDays: overDays)) }
        return sentences.isEmpty ? nil : sentences.joined(separator: " ")
    }

    private func list(_ names: [String]) -> String {
        names.count < 2 ? names.first ?? "" : names.dropLast().joined(separator: ", ") + text(" and ", " und ") + (names.last ?? "")
    }

    func refusal(_ refusal: RouteEditRefusal, detail: String?, command: RouteEditCommand?, overDays: Bool = false) -> String {
        let place = detail ?? text("this place", "diesen Ort")
        switch refusal {
        case .noBetterWay:
            switch command {
            case .shorter: return text("I can't find a good shorter way here.", "Kürzer finde ich hier keinen guten Weg.")
            case .flatter: return text("I can't find a flatter way here that isn't much longer.", "Flacher finde ich hier keinen Weg, der nicht viel länger ist.")
            case .woods: return text("I can't find a way with more woods nearby.", "Mehr Wald finde ich hier in der Nähe nicht.")
            case .longer: return text("I can't find a good longer way here.", "Länger finde ich hier keinen guten Weg.")
            case .reverse, nil: return text("I can't find a better way for that.", "Dafür finde ich hier keinen besseren Weg.")
            }
        case .woodsUnknown: return text("I don't know where the woods are here right now.", "Wo hier Wald ist, weiß ich gerade nicht.")
        case .wordsUnavailable: return text("I can't read sentences right now. The buttons and the map still work.", "Sätze verstehe ich gerade nicht. Die Knöpfe und die Karte gehen trotzdem.")
        case .notUnderstood where overDays: return text("I didn't get that. Try “day 2 shorter” or “flatter”.", "Das hab ich nicht verstanden. Sag zum Beispiel „Tag 2 kürzer“ oder „flacher“.")
        case .notUnderstood: return text("I didn't get that. Try “shorter” or “without the first stop”.", "Das hab ich nicht verstanden. Sag zum Beispiel „kürzer“ oder „ohne den ersten Stopp“.")
        case .stopNotFound: return text("I can't find that stop on your route.", "Diesen Stopp finde ich nicht auf deiner Route.")
        case .placeNotFound: return text("I can't find \(place) around here.", "\(capitalized(place)) finde ich hier in der Nähe nicht.")
        case .placeUnclear: return text("There is more than one \(place) here. Hold the map where you mean.", "\(capitalized(place)) gibt es hier mehrmals. Halte die Karte an der Stelle gedrückt, die du meinst.")
        case .placeTooFar: return text("\(capitalized(place)) is too far away for this route.", "\(detail ?? "Dieser Ort") ist zu weit weg für diese Route.")
        case .alreadyThere: return text("That is already on your way.", "Das liegt schon auf deinem Weg.")
        case .tooManyPoints: return text("I can't connect any more points. Take one out first.", "Mehr Punkte kann ich nicht verbinden. Nimm erst einen weg.")
        case .noWayThere, .pointOffPaths: return text("I know no path close to that spot.", "Dort kenne ich keinen Weg in der Nähe.")
        case .noConnection: return text("I can't find a connected way there.", "Dahin finde ich keinen zusammenhängenden Weg.")
        case .dayOrder: return text("A day can only end between the days beside it.", "Ein Tag kann nur zwischen seinen Nachbartagen enden.")
        case .noOtherDayEnd: return text("I know no place nearby where that day could end instead.", "Für diesen Tag kenne ich hier kein anderes Tagesziel.")
        }
    }

    private func failed(_ failure: OutdoorAdventurePlanningClientFailure) -> String {
        switch failure {
        case .rateLimited: text("A lot is going on right now. Try again in a minute.", "Gerade ist viel los. Versuch es in einer Minute noch mal.")
        case .timedOut: text("That took too long. Try it again.", "Das hat zu lange gedauert. Versuch es noch mal.")
        default: text("That didn't work. Your route stays as it is.", "Das hat nicht geklappt. Deine Route bleibt, wie sie ist.")
        }
    }

    private func capitalized(_ words: String) -> String { words.prefix(1).uppercased() + words.dropFirst() }

    func pointName(_ point: RouteEditPoint) -> String {
        switch point.kind {
        case .start: point.name ?? text("Start", "Start")
        case .end: point.name ?? text("Finish", "Ziel")
        case .stop: point.name ?? text("Stop", "Stopp")
        case .via: text("Your point", "Dein Punkt")
        case .night: point.name ?? text("End of day \(point.endsDay ?? 1)", "Ende von Tag \(point.endsDay ?? 1)")
        }
    }

    func position(_ kilometers: Double) -> String { text("at kilometer \(number(kilometers))", "bei Kilometer \(number(kilometers))") }

    func day(_ day: Int) -> String { text("Day \(day)", "Tag \(day)") }
    func length(_ kilometers: Double) -> String { number(kilometers) + " km" }

    private func number(_ kilometers: Double) -> String { kilometers.formatted(.number.precision(.fractionLength(1)).locale(language.locale)) }

    func beside(_ meters: Double) -> String {
        let value = Int((meters / 10).rounded()) * 10
        return value < 30 ? text("right on the way", "direkt am Weg") : text("\(value) m beside the way", "\(value) m neben dem Weg")
    }
}
