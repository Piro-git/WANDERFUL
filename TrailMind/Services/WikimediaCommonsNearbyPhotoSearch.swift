import Foundation

/// Commons photos geotagged close to a planned route. Unlike
/// `WikimediaCommonsPhotoResolver`, these photos are not linked to a named stop,
/// so they are only ever presented as "near the route". They must still pass the
/// same licence, author and media-URL checks, and must lie close to the geometry.
actor WikimediaCommonsNearbyPhotoSearch {
    static let shared = WikimediaCommonsNearbyPhotoSearch()

    nonisolated struct Probe: Hashable, Sendable {
        let coordinate: DynamicResearchCoordinate
        let radiusMeters: Int
    }

    nonisolated struct Candidate: Hashable, Sendable {
        let photo: CommonsRoutePhoto
        let distanceToRouteMeters: Double
        let seriesKey: String
        var appeal: Int = 0
        /// Where the photo was taken; photos taken at nearly the same spot show the same subject.
        var location: DynamicResearchCoordinate?
    }

    /// Short routes get four probes; longer ones up to six, so a summit at the far end is not missed.
    nonisolated static let minimumProbes = 4
    nonisolated static let maximumProbes = 6
    nonisolated static let maximumConcurrentProbes = 2
    nonisolated static let probeRadiusMeters = 600
    nonisolated static let minimumProbeSpacingMeters = 500.0
    nonisolated static let maximumDistanceToRouteMeters = 250.0
    nonisolated static let minimumWidth = 1_200
    nonisolated static let minimumHeight = 700
    nonisolated static let landscapeAspectRange = 1.2...2.4
    /// Two photos taken this close together almost always show the same subject.
    nonisolated static let minimumPhotoSpacingMeters = 40.0
    /// Commons community reviews; recognised photos lead the gallery.
    nonisolated static let recognitionCategories = [
        "Category:Quality images", "Category:Valued images sorted by promotion date",
        "Category:Featured pictures on Wikimedia Commons"
    ]

    /// Exact-identity photos keep the narrower list shared with the backend contract.
    /// Free 2.x Creative Commons licences are common for older Flickr imports.
    nonisolated static let acceptedLicences = WikimediaCommonsPhotoResolver.acceptedLicences.merging([
        "CC BY 2.0": "https://creativecommons.org/licenses/by/2.0/",
        "CC BY-SA 2.0": "https://creativecommons.org/licenses/by-sa/2.0/",
        "CC BY 2.5": "https://creativecommons.org/licenses/by/2.5/",
        "CC BY-SA 2.5": "https://creativecommons.org/licenses/by-sa/2.5/"
    ]) { current, _ in current }

    /// Maps, signs, documents and indoor shots are not useful route previews. German nouns
    /// compound ("Wanderkarte", "Infotafel", "Ortsschild"), so those endings match inside words.
    nonisolated private static let excludedTitlePattern =
        "\\b(map|maps|logo|coat of arms|sign|signs|signpost|plaque|diagram|aerial|orthophoto|interior|" +
        "portrait|porträt|selfie|grab|grave|screenshot|document|dokument)\\b|" +
        "(karte|plan|wappen|schild|tafel|wegweiser|luftbild|innenansicht|innenraum)\\b|\\b(innen|inside)\\b"

    private let session: URLSession
    private let allowsOnlinePhotos: @Sendable () -> Bool
    private let capacity: Int
    /// Commons reports short overloads ("too busy"); a probe retries after each delay before giving up.
    private let retryDelays: [Duration]
    private var cache: [[Probe]: [CommonsRoutePhoto]] = [:]
    private var insertionOrder: [[Probe]] = []

    init(
        session: URLSession = .shared,
        capacity: Int = 24,
        retryDelays: [Duration] = [.seconds(1), .milliseconds(2_500)],
        allowsOnlinePhotos: @escaping @Sendable () -> Bool = { OnlinePlanningConsent.isGranted() }
    ) {
        self.session = session
        self.allowsOnlinePhotos = allowsOnlinePhotos
        self.capacity = max(1, capacity)
        self.retryDelays = retryDelays
    }

    /// Returns up to `limit` distinct photos, best first. Failures yield fewer photos, never an error.
    func photos(
        along path: [GeoPoint],
        anchors: [DynamicResearchCoordinate],
        limit: Int = 6
    ) async -> [CommonsRoutePhoto] {
        let probes = Self.probes(path: path, anchors: anchors)
        guard !probes.isEmpty, limit > 0 else { return [] }
        if let cached = cache[probes] { return Array(cached.prefix(limit)) }
        guard allowsOnlinePhotos() else { return [] }

        // At most `maximumConcurrentProbes` run at once: Commons answers bursts of geosearch
        // requests with "too busy". Results keep probe order so selection stays deterministic.
        let results = await withTaskGroup(of: (Int, [Candidate]?).self) { group in
            var pending = probes.enumerated().makeIterator()
            func addNext() {
                guard let (index, probe) = pending.next() else { return }
                group.addTask {
                    guard let data = try? await self.data(for: probe) else { return (index, nil) }
                    return (index, Self.candidates(from: data, path: path, probe: probe))
                }
            }
            for _ in 0..<Self.maximumConcurrentProbes { addNext() }
            var results: [Int: [Candidate]] = [:]
            for await (index, candidates) in group {
                results[index] = candidates
                addNext()
            }
            return results
        }
        guard !Task.isCancelled else { return [] }
        let perProbe = probes.indices.map { results[$0] ?? [] }
        let completed = probes.indices.allSatisfy { results[$0] != nil }
        let selected = Self.select(perProbe, limit: max(limit, 6))
        if completed { store(selected, for: probes) }
        return Array(selected.prefix(limit))
    }

    func cachedCount() -> Int { cache.count }

    // MARK: - Pure helpers

    /// Highlights on the route come first, then the middle, the quarters, the finish, the start
    /// and the eighths. Coordinates are rounded to about 100 m before leaving the device.
    nonisolated static func probes(path: [GeoPoint], anchors: [DynamicResearchCoordinate]) -> [Probe] {
        var points = anchors.filter(\.isValid)
        let validPath = path.filter {
            $0.latitude.isFinite && $0.longitude.isFinite && abs($0.latitude) <= 90 && abs($0.longitude) <= 180
        }
        var limit = minimumProbes
        if validPath.count >= 2 {
            points += [0.5, 0.25, 0.75, 1.0, 0.0, 0.125, 0.375, 0.625, 0.875].compactMap {
                pointAlong(validPath, fraction: $0)
            }
            limit = probeLimit(forLengthMeters: length(of: validPath))
        }
        var probes: [Probe] = []
        for point in points where probes.count < limit {
            let rounded = DynamicResearchCoordinate(
                latitude: (point.latitude * 1_000).rounded() / 1_000,
                longitude: (point.longitude * 1_000).rounded() / 1_000
            )
            guard probes.allSatisfy({
                distanceMeters($0.coordinate, rounded) >= minimumProbeSpacingMeters
            }) else { continue }
            probes.append(Probe(coordinate: rounded, radiusMeters: probeRadiusMeters))
        }
        return probes
    }

    /// One extra probe per 3 km beyond the first 3 km, within `minimumProbes...maximumProbes`.
    nonisolated static func probeLimit(forLengthMeters length: Double) -> Int {
        guard length.isFinite, length > 0 else { return minimumProbes }
        return min(maximumProbes, max(minimumProbes, Int(length / 3_000) + 3))
    }

    /// Parses one Commons geosearch response into eligible photos close to the route.
    nonisolated static func candidates(from data: Data, path: [GeoPoint], probe: Probe) -> [Candidate] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let pages = (root["query"] as? [String: Any])?["pages"] as? [[String: Any]] else { return [] }
        let candidates = pages.compactMap { candidate(from: $0, path: path, probe: probe) }
        return candidates.sorted {
            ($0.appeal, -$0.distanceToRouteMeters) > ($1.appeal, -$1.distanceToRouteMeters)
        }
    }

    /// Takes the best photo of each probe in turn, with at most one photo per series
    /// and per spot, so the same subject is not shown twice under different file names.
    /// The chosen photos are then ordered by appeal, so the card opens on a view rather than
    /// on whatever lies at the route's midpoint; equal appeal keeps the spread along the route.
    nonisolated static func select(_ perProbe: [[Candidate]], limit: Int) -> [CommonsRoutePhoto] {
        var queues = perProbe
        var usedSeries = Set<String>(), usedSources = Set<URL>()
        var usedLocations: [DynamicResearchCoordinate] = []
        var selected: [Candidate] = []
        while selected.count < limit, queues.contains(where: { !$0.isEmpty }) {
            for index in queues.indices where selected.count < limit {
                while let next = queues[index].first {
                    queues[index].removeFirst()
                    guard !usedSeries.contains(next.seriesKey), !usedSources.contains(next.photo.sourceURL) else { continue }
                    if let location = next.location, usedLocations.contains(where: {
                        distanceMeters($0, location) < minimumPhotoSpacingMeters
                    }) { continue }
                    usedSeries.insert(next.seriesKey)
                    usedSources.insert(next.photo.sourceURL)
                    if let location = next.location { usedLocations.append(location) }
                    selected.append(next)
                    break
                }
            }
        }
        return selected.enumerated()
            .sorted { ($0.element.appeal, -$0.offset) > ($1.element.appeal, -$1.offset) }
            .map(\.element.photo)
    }

    /// Photographers upload numbered series ("Ilsetal 2022-04-08 14", "… 15"); keep one per series.
    nonisolated static func seriesKey(forTitle title: String) -> String {
        var name = title.hasPrefix("File:") ? String(title.dropFirst(5)) : title
        if let dot = name.lastIndex(of: "."), name.distance(from: dot, to: name.endIndex) <= 5 {
            name = String(name[..<dot])
        }
        name = name.replacingOccurrences(
            of: "\\((crop|cropped|edit|edited|retouched)\\)", with: "",
            options: [.regularExpression, .caseInsensitive]
        )
        name = name.replacingOccurrences(of: "[\\s\\-–—_.,()0-9]+$", with: "", options: .regularExpression)
        return name.lowercased()
    }

    nonisolated private static func candidate(
        from page: [String: Any], path: [GeoPoint], probe: Probe
    ) -> Candidate? {
        guard let title = page["title"] as? String, title.hasPrefix("File:"), page["missing"] == nil,
              title.range(of: excludedTitlePattern, options: [.regularExpression, .caseInsensitive]) == nil else { return nil }
        let fileName = String(title.dropFirst(5))
        guard WikimediaCommonsPhotoResolver.isSafeFileName(fileName),
              let coordinates = page["coordinates"] as? [[String: Any]],
              let primary = coordinates.first(where: { $0["primary"] != nil }) ?? coordinates.first,
              (primary["globe"] as? String ?? "earth") == "earth",
              let latitude = primary["lat"] as? Double, let longitude = primary["lon"] as? Double else { return nil }
        let location = DynamicResearchCoordinate(latitude: latitude, longitude: longitude)
        guard location.isValid, !isOffTopic(title: title) else { return nil }
        let distance = path.count >= 2
            ? RouteStays.distanceToPath(location, path: path)
            : distanceMeters(location, probe.coordinate)
        guard distance <= (path.count >= 2 ? maximumDistanceToRouteMeters : Double(probe.radiusMeters)) else { return nil }

        guard let infos = page["imageinfo"] as? [[String: Any]], infos.count == 1, let info = infos.first,
              ["image/jpeg", "image/webp"].contains(info["mime"] as? String ?? ""),
              ["image/jpeg", "image/webp"].contains((info["thumbmime"] ?? info["mime"]) as? String ?? ""),
              let width = info["width"] as? Int, let height = info["height"] as? Int,
              width >= minimumWidth, height >= minimumHeight,
              landscapeAspectRange.contains(Double(width) / Double(height)),
              let thumbURL = URL(string: (info["thumburl"] as? String) ?? ""),
              let sourceURL = URL(string: (info["descriptionurl"] as? String) ?? ""),
              let metadata = info["extmetadata"] as? [String: Any] else { return nil }

        let licence = WikimediaCommonsPhotoResolver.metadataValue(metadata, "LicenseShortName")
        let attribution = WikimediaCommonsPhotoResolver.metadataValue(metadata, "Attribution")
        let author = WikimediaCommonsPhotoResolver.cleanCredit(
            attribution.isEmpty ? WikimediaCommonsPhotoResolver.metadataValue(metadata, "Artist") : attribution
        )
        let rawLicenceURL = WikimediaCommonsPhotoResolver.metadataValue(metadata, "LicenseUrl")
        guard !licence.isEmpty, !author.isEmpty, author.count <= 500,
              let licenceURL = URL(string: WikimediaCommonsPhotoResolver.normalizedLicenceURL(rawLicenceURL)),
              acceptedLicences[licence] == licenceURL.absoluteString,
              WikimediaCommonsPhotoResolver.isTrustedMediaURL(thumbURL),
              WikimediaCommonsPhotoResolver.isCommonsFileURL(sourceURL),
              sourceURL.lastPathComponent.replacingOccurrences(of: "_", with: " ")
                == title.replacingOccurrences(of: "_", with: " "),
              WikimediaCommonsPhotoResolver.mediaURL(thumbURL, matches: fileName) else { return nil }

        let photo = CommonsRoutePhoto(
            stopID: "nearby", wikidataID: nil, imageURL: thumbURL, sourceURL: sourceURL,
            licence: licence, licenceURL: licenceURL, author: author, retrievedAt: .now, originalMedia: .raster
        )
        return Candidate(photo: photo, distanceToRouteMeters: distance, seriesKey: seriesKey(forTitle: title),
                         appeal: appeal(forTitle: title) + (isRecognised(page) ? 2 : 0), location: location)
    }

    /// The request only asks for the recognition categories, so any returned category counts.
    nonisolated static func isRecognised(_ page: [String: Any]) -> Bool {
        guard let categories = page["categories"] as? [[String: Any]] else { return false }
        return categories.contains { recognitionCategories.contains($0["title"] as? String ?? "") }
    }

    /// Besides Commons recognition, titles are the only content signal available. Views and natural
    /// highlights lead the gallery; addresses and buildings (common for monument-register uploads) trail it.
    /// "Tal" counts only as a word of its own: valley names ("Ilsetal") say where, not what, a photo shows.
    nonisolated static func appeal(forTitle title: String) -> Int {
        let scenic = "\\b(view|views|from|panorama|vista|overlook|lookout|summit|peak|waterfall|falls|lake|cliff|cliffs|" +
            "gorge|valley|sunset|sunrise|tal)\\b|(blick|aussicht|gipfel|wasserfall|fälle|klippe|klippen|felsen|see|schlucht|" +
            "panorama|sonnenuntergang|sonnenaufgang)\\b"
        let mundane = ",\\s*\\d+[a-z]?\\b|\\b\\d+[a-z]?\\s*,|(straße|strasse|str\\.|weg|gasse|platz)\\s*\\d|" +
            "\\b\\p{L}+ \\d{1,3}[a-z]? (in|bei)\\b|" +
            "\\b(house|building|street|road|parking|denkmal|baudenkmal)\\b|(haus|gebäude|parkplatz)\\b"
        var score = 0
        if title.range(of: scenic, options: [.regularExpression, .caseInsensitive]) != nil { score += 1 }
        if title.range(of: mundane, options: [.regularExpression, .caseInsensitive]) != nil { score -= 1 }
        return score
    }

    /// Photos that have nothing to do with being outdoors are left out entirely rather than ranked last:
    /// company and industrial sites, infrastructure, church interiors and object details, signboards.
    /// Cemeteries and places of remembrance are left out as well: they are no decoration for a day out.
    /// Like `appeal`, this can only read the file title.
    nonisolated static func isOffTopic(title: String) -> Bool {
        let offTopic = "\\b(gmbh|ag|kg|ltd|inc)\\b|" +
            "industrie|industrial|gewerbe|fabrik|factory|warehouse|\\p{L}halle\\b|" +
            "kraftwerk|umspannwerk|elektrizitätswerk|klärwerk|kläranlage|walzwerk|stahlwerk|deponie|" +
            "tankstelle|supermarkt|baumarkt|baustelle|parkhaus|bahnsteig|" +
            "\\b(power station|substation|sewage|landfill|gas station|petrol station|supermarket|" +
            "construction site|platforms?|interior|crypt|nave)\\b|" +
            "friedhof|friedhöfe|gräber|gedenkst|mahnmal|konzentrationslager|\\bkz\\b|" +
            "\\b(cemetery|cemeteries|graveyard|graves|concentration camp)\\b|" +
            "innenansicht|innenraum|altar|kapitell|kruzifix|krypta|epitaph|grabplatte|kirchenschiff|" +
            "orgel\\b|kanzel\\b|taufstein|apotheke|tafel\\b"
        return title.range(of: offTopic, options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// The API reports overload ("cirrussearch-too-busy-error") with HTTP 200 and an `error` object.
    nonisolated static func isErrorResponse(_ data: Data) -> Bool {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return true }
        return root["error"] != nil
    }

    nonisolated private static func length(of path: [GeoPoint]) -> Double {
        zip(path, path.dropFirst()).reduce(0) { total, pair in
            total + distanceMeters(
                DynamicResearchCoordinate(latitude: pair.0.latitude, longitude: pair.0.longitude),
                DynamicResearchCoordinate(latitude: pair.1.latitude, longitude: pair.1.longitude)
            )
        }
    }

    nonisolated private static func pointAlong(_ path: [GeoPoint], fraction: Double) -> DynamicResearchCoordinate? {
        let coordinates = path.map { DynamicResearchCoordinate(latitude: $0.latitude, longitude: $0.longitude) }
        var lengths: [Double] = [0]
        for index in coordinates.indices.dropFirst() {
            lengths.append(lengths[index - 1] + distanceMeters(coordinates[index - 1], coordinates[index]))
        }
        guard let total = lengths.last, total > 0 else { return coordinates.first }
        let target = total * min(max(fraction, 0), 1)
        let index = lengths.firstIndex { $0 >= target } ?? coordinates.count - 1
        return coordinates[index]
    }

    nonisolated static func distanceMeters(_ a: DynamicResearchCoordinate, _ b: DynamicResearchCoordinate) -> Double {
        let rad = Double.pi / 180
        let x = pow(sin((b.latitude - a.latitude) * rad / 2), 2)
            + cos(a.latitude * rad) * cos(b.latitude * rad) * pow(sin((b.longitude - a.longitude) * rad / 2), 2)
        return 6_371_000 * 2 * atan2(sqrt(max(0, x)), sqrt(max(0, 1 - x)))
    }

    // MARK: - Network

    private func data(for probe: Probe) async throws -> Data {
        var components = URLComponents(string: "https://commons.wikimedia.org/w/api.php")!
        components.queryItems = [
            .init(name: "action", value: "query"), .init(name: "format", value: "json"),
            .init(name: "formatversion", value: "2"), .init(name: "generator", value: "geosearch"),
            .init(name: "ggscoord", value: "\(probe.coordinate.latitude)|\(probe.coordinate.longitude)"),
            .init(name: "ggsradius", value: String(probe.radiusMeters)), .init(name: "ggslimit", value: "30"),
            .init(name: "ggsnamespace", value: "6"), .init(name: "prop", value: "imageinfo|coordinates|categories"),
            .init(name: "clcategories", value: Self.recognitionCategories.joined(separator: "|")),
            .init(name: "cllimit", value: "max"),
            .init(name: "colimit", value: "max"), .init(name: "coprimary", value: "primary"),
            .init(name: "iiprop", value: "url|mime|size|extmetadata"), .init(name: "iiurlwidth", value: "960"),
            .init(name: "iiextmetadatafilter", value: "Artist|Attribution|LicenseShortName|LicenseUrl")
        ]
        guard let url = components.url else { throw WikimediaCommonsPhotoFailure.malformedResponse }
        var request = URLRequest(url: url)
        // Photos enhance a route card but must never hold up the route itself.
        request.timeoutInterval = 7
        var delays = retryDelays[...]
        while true {
            switch await attempt(request) {
            case .success(let data): return data
            case .permanentFailure: throw WikimediaCommonsPhotoFailure.unavailable
            case .retryableFailure:
                guard let delay = delays.popFirst() else { throw WikimediaCommonsPhotoFailure.unavailable }
                try await Task.sleep(for: delay)
            }
        }
    }

    private enum Attempt {
        case success(Data)
        case retryableFailure
        case permanentFailure
    }

    /// Overload errors, 5xx/429 responses and transport failures are worth one more try; 4xx are not.
    private func attempt(_ request: URLRequest) async -> Attempt {
        // A saved route can be opened with permission off, or permission can
        // change while a probe waits for a retry. Each query carries a point.
        guard !Task.isCancelled, allowsOnlinePhotos() else { return .permanentFailure }
        guard let (data, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse else {
            return Task.isCancelled ? .permanentFailure : .retryableFailure
        }
        guard http.statusCode == 200 else {
            return http.statusCode == 429 || http.statusCode >= 500 ? .retryableFailure : .permanentFailure
        }
        guard data.count <= 2_000_000 else { return .permanentFailure }
        return Self.isErrorResponse(data) ? .retryableFailure : .success(data)
    }

    private func store(_ photos: [CommonsRoutePhoto], for probes: [Probe]) {
        cache[probes] = photos
        insertionOrder.removeAll { $0 == probes }
        insertionOrder.append(probes)
        while insertionOrder.count > capacity { cache.removeValue(forKey: insertionOrder.removeFirst()) }
    }
}
