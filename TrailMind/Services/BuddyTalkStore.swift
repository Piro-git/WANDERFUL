import Foundation

/// Conversations on this device. They say who goes where and when, so the file is
/// protected like the outings and stays out of backups.
nonisolated protocol BuddyTalkStoring: Sendable {
    func load() throws -> [BuddyTalk]
    func save(_ talks: [BuddyTalk]) throws
}

nonisolated struct FileBuddyTalkStore: BuddyTalkStoring {
    private struct Contents: Codable { var version = 1; let talks: [BuddyTalk] }

    let directory: URL

    static var application: FileBuddyTalkStore {
        FileBuddyTalkStore(directory: .applicationSupportDirectory.appending(path: "Talks", directoryHint: .isDirectory))
    }

    private var file: URL { directory.appending(path: "talks.json") }

    func load() throws -> [BuddyTalk] {
        guard FileManager.default.fileExists(atPath: file.path) else { return [] }
        return try JSONDecoder().decode(Contents.self, from: Data(contentsOf: file)).talks
    }

    func save(_ talks: [BuddyTalk]) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
        var folder = directory, values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        try JSONEncoder().encode(Contents(talks: talks)).write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}

/// Keeps conversations in memory only, for tests and previews.
nonisolated final class MemoryBuddyTalkStore: BuddyTalkStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var talks: [BuddyTalk]
    init(_ talks: [BuddyTalk] = []) { self.talks = talks }
    func load() -> [BuddyTalk] { lock.withLock { talks } }
    func save(_ talks: [BuddyTalk]) { lock.withLock { self.talks = talks } }
}
