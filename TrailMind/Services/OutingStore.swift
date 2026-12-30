import Foundation

/// Outings on this device. Names and meeting places are private, so the file is
/// protected like the saved routes and stays out of backups.
nonisolated protocol OutingStoring: Sendable {
    func load() throws -> [Outing]
    func save(_ outings: [Outing]) throws
}

nonisolated enum OutingStoreError: Error, Equatable { case unreadable, newerVersion }

nonisolated struct FileOutingStore: OutingStoring {
    static let version = 1
    private struct Header: Decodable { let version: Int }
    private struct Contents: Codable { var version = FileOutingStore.version; let outings: [Outing] }

    let directory: URL

    static var application: FileOutingStore {
        FileOutingStore(directory: .applicationSupportDirectory.appending(path: "Outings", directoryHint: .isDirectory))
    }

    private var file: URL { directory.appending(path: "outings.json") }

    func load() throws -> [Outing] {
        guard FileManager.default.fileExists(atPath: file.path) else { return [] }
        let decoder = JSONDecoder()
        guard let data = try? Data(contentsOf: file), let header = try? decoder.decode(Header.self, from: data) else { throw OutingStoreError.unreadable }
        guard header.version <= Self.version else { throw OutingStoreError.newerVersion }
        guard let contents = try? decoder.decode(Contents.self, from: data) else { throw OutingStoreError.unreadable }
        return contents.outings
    }

    func save(_ outings: [Outing]) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
        var folder = directory, values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        try JSONEncoder().encode(Contents(outings: outings)).write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}

/// Keeps outings in memory only, for tests and previews.
nonisolated final class MemoryOutingStore: OutingStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var outings: [Outing]
    init(_ outings: [Outing] = []) { self.outings = outings }
    func load() -> [Outing] { lock.withLock { outings } }
    func save(_ outings: [Outing]) { lock.withLock { self.outings = outings } }
}
