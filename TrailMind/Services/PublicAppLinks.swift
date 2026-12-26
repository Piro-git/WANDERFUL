import Foundation

enum PublicAppLinkKind: String, CaseIterable, Sendable {
    /// The German privacy policy, the authoritative version.
    case privacyPolicy = "WANDERFUL_PRIVACY_POLICY_URL"
    /// The English translation of the privacy policy.
    case englishPrivacyPolicy = "WANDERFUL_PRIVACY_POLICY_EN_URL"
    case support = "WANDERFUL_SUPPORT_URL"
    case termsOfUse = "WANDERFUL_TERMS_OF_USE_URL"
}

enum PublicAppLinkConfiguration: Equatable, Sendable {
    case unavailable
    case invalid
    case configured(URL)

    var url: URL? {
        guard case let .configured(url) = self else { return nil }
        return url
    }
}

struct WanderfulPublicLinks: Equatable, Sendable {
    let privacyPolicy: PublicAppLinkConfiguration
    let englishPrivacyPolicy: PublicAppLinkConfiguration
    let support: PublicAppLinkConfiguration
    let termsOfUse: PublicAppLinkConfiguration

    static var current: WanderfulPublicLinks {
        resolve(infoDictionary: Bundle.main.infoDictionary ?? [:])
    }

    static func resolve(infoDictionary: [String: Any]) -> WanderfulPublicLinks {
        WanderfulPublicLinks(
            privacyPolicy: configuration(
                value: infoDictionary[PublicAppLinkKind.privacyPolicy.rawValue]
            ),
            englishPrivacyPolicy: configuration(
                value: infoDictionary[PublicAppLinkKind.englishPrivacyPolicy.rawValue]
            ),
            support: configuration(
                value: infoDictionary[PublicAppLinkKind.support.rawValue]
            ),
            termsOfUse: configuration(
                value: infoDictionary[PublicAppLinkKind.termsOfUse.rawValue]
            )
        )
    }

    /// The privacy policy in the interface language: German opens the German
    /// policy and English the English one. When only one version is configured,
    /// that one is used so the policy stays reachable.
    func privacyPolicyURL(for language: AppLanguage) -> URL? {
        switch language {
        case .german: privacyPolicy.url ?? englishPrivacyPolicy.url
        case .english: englishPrivacyPolicy.url ?? privacyPolicy.url
        }
    }

    /// Only the bilingual Wanderful support page has a German section.
    func supportURL(for language: AppLanguage) -> URL? {
        guard language == .german,
              let url = support.url,
              url.absoluteString == "https://getwanderful.app/support"
        else { return support.url }
        return URL(string: "#de", relativeTo: url)?.absoluteURL ?? url
    }

    nonisolated static func configuration(value: Any?) -> PublicAppLinkConfiguration {
        guard let value else { return .unavailable }
        guard let rawValue = value as? String else { return .invalid }
        guard !rawValue.isEmpty else { return .unavailable }
        guard rawValue == rawValue.trimmingCharacters(in: .whitespacesAndNewlines) else {
            return .invalid
        }
        guard rawValue.utf8.count <= 2_048 else { return .invalid }
        guard !rawValue.contains("$(") else { return .invalid }
        guard let components = URLComponents(string: rawValue),
              components.scheme == "https",
              components.user == nil,
              components.password == nil,
              components.port == nil,
              components.query == nil,
              components.fragment == nil,
              let host = components.host,
              isValidPublicHost(host),
              let url = components.url,
              url.absoluteString == rawValue
        else {
            return .invalid
        }
        return .configured(url)
    }

    nonisolated private static func isValidPublicHost(_ host: String) -> Bool {
        guard host == host.lowercased(),
              host.utf8.count <= 253,
              host.contains("."),
              !host.contains(":"),
              !host.hasPrefix("."),
              !host.hasSuffix("."),
              !host.contains("..")
        else {
            return false
        }

        let placeholderMarkers = [
            "placeholder", "yourdomain", "your-domain", "change-me", "changeme"
        ]
        guard !placeholderMarkers.contains(where: host.contains) else { return false }

        let deniedHosts = ["example.com", "example.net", "example.org"]
        guard !deniedHosts.contains(host),
              !deniedHosts.contains(where: { host.hasSuffix(".\($0)") }),
              !host.hasSuffix(".localhost"),
              !host.hasSuffix(".local"),
              !host.hasSuffix(".internal"),
              !host.hasSuffix(".invalid"),
              !host.hasSuffix(".test")
        else {
            return false
        }

        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2 else { return false }
        guard labels.allSatisfy({ label in
            guard !label.isEmpty,
                  label.count <= 63,
                  label.first != "-",
                  label.last != "-"
            else {
                return false
            }
            return label.utf8.allSatisfy { byte in
                (byte >= 48 && byte <= 57)
                    || (byte >= 97 && byte <= 122)
                    || byte == 45
            }
        }) else {
            return false
        }

        // A digits-and-dots host is an IP literal, not a reviewed public domain.
        guard !host.allSatisfy({ $0.isNumber || $0 == "." }) else { return false }
        return true
    }
}
