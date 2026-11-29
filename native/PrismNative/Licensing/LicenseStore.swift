import Foundation
import PrismCore

struct StoredLicenseRecord: Codable, Equatable, Sendable {
    var ticket: SignedLicenseTicket?
    var activationCode: String?
    var lastObservedTimestamp: Int64
    var trialPreviouslyEnded: Bool

    init(
        ticket: SignedLicenseTicket?,
        activationCode: String? = nil,
        lastObservedTimestamp: Int64,
        trialPreviouslyEnded: Bool = false
    ) {
        self.ticket = ticket
        self.activationCode = activationCode
        self.lastObservedTimestamp = lastObservedTimestamp
        self.trialPreviouslyEnded = trialPreviouslyEnded
    }
}

protocol LicenseStoring: Sendable {
    func load() -> StoredLicenseRecord?
    func save(_ record: StoredLicenseRecord) throws
    func clear() throws
}

/// Stores signed license credentials in ~/Library/Application Support/Prism/license.json
/// with owner-only permissions (0600), isolated from SwiftData AppSettings so
/// "Reset All Settings" never removes a user's Pro activation or trial state,
/// and compatible with ad-hoc signed public-test builds without Keychain ACL prompts.
final class FileLicenseStore: LicenseStoring, @unchecked Sendable {
    private let fileURL: URL
    private let lock = NSLock()

    init(fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory())
            self.fileURL = appSupport
                .appending(path: "Prism", directoryHint: .isDirectory)
                .appending(path: "license.json")
        }
    }

    func load() -> StoredLicenseRecord? {
        lock.withLock {
            guard let data = try? Data(contentsOf: fileURL) else { return nil }
            return try? JSONDecoder().decode(StoredLicenseRecord.self, from: data)
        }
    }

    func save(_ record: StoredLicenseRecord) throws {
        try lock.withLock {
            let fileManager = FileManager.default
            let directory = fileURL.deletingLastPathComponent()
            try fileManager.createDirectory(
                at: directory,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(record)
            // Create the temporary file directly with 0600 permissions before atomic swap
            // so the file is never readable by other local users during a write-then-chmod window.
            let temporary = directory.appending(path: ".license-\(UUID().uuidString).tmp")
            guard fileManager.createFile(
                atPath: temporary.path,
                contents: data,
                attributes: [.posixPermissions: 0o600]
            ) else {
                throw CocoaError(.fileWriteUnknown)
            }
            do {
                if fileManager.fileExists(atPath: fileURL.path) {
                    _ = try fileManager.replaceItemAt(fileURL, withItemAt: temporary)
                } else {
                    try fileManager.moveItem(at: temporary, to: fileURL)
                }
            } catch {
                try? fileManager.removeItem(at: temporary)
                throw error
            }
        }
    }

    func clear() throws {
        try lock.withLock {
            guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
            try FileManager.default.removeItem(at: fileURL)
        }
    }
}

final class InMemoryLicenseStore: LicenseStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var record: StoredLicenseRecord?

    init(record: StoredLicenseRecord? = nil) {
        self.record = record
    }

    func load() -> StoredLicenseRecord? {
        lock.withLock { record }
    }

    func save(_ record: StoredLicenseRecord) throws {
        lock.withLock { self.record = record }
    }

    func clear() throws {
        lock.withLock { record = nil }
    }
}
