import Darwin
import Foundation
import PrismCore
import SwiftData

enum PrismSchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)

    static var models: [any PersistentModel.Type] {
        [
            RuleRecord.self,
            HistoryRecord.self,
            CustomBrowserRecord.self,
            BrowserOrderRecord.self,
            SettingsRecord.self
        ]
    }
}

enum PrismMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [PrismSchemaV1.self]
    }

    static var stages: [MigrationStage] {
        []
    }
}

struct ModelContainerResult {
    let container: ModelContainer
    let warning: PersistenceWarning?
}

@MainActor
enum ModelContainerFactory {
    static func make(inMemory: Bool) throws -> ModelContainerResult {
        try make(inMemory: inMemory, storeURL: nil, simulatedOpenFailures: 0)
    }

    static func makeForTesting(
        inMemory: Bool,
        storeURL: URL
    ) throws -> ModelContainerResult {
        try make(
            inMemory: inMemory,
            storeURL: storeURL,
            simulatedOpenFailures: 0
        )
    }

    static func makeForTesting(
        inMemory: Bool,
        storeURL: URL,
        simulatedOpenFailures: Int
    ) throws -> ModelContainerResult {
        try make(
            inMemory: inMemory,
            storeURL: storeURL,
            simulatedOpenFailures: simulatedOpenFailures
        )
    }

    private static func make(
        inMemory: Bool,
        storeURL: URL?,
        simulatedOpenFailures: Int
    ) throws -> ModelContainerResult {
        let resolvedStoreURL = inMemory ? nil : try storeURL ?? persistentStoreURL()
        var remainingSimulatedOpenFailures = simulatedOpenFailures
        let openContainer = {
            if remainingSimulatedOpenFailures > 0 {
                remainingSimulatedOpenFailures -= 1
                throw ModelContainerFactoryError.simulatedOpenFailure
            }
            return try newContainer(inMemory: inMemory, storeURL: resolvedStoreURL)
        }

        do {
            return ModelContainerResult(
                container: try openContainer(),
                warning: nil
            )
        } catch {
            guard !inMemory,
                  let resolvedStoreURL,
                  shouldRecoverByBackingUpStore(after: error, storeURL: resolvedStoreURL)
            else {
                throw error
            }

            let backupDirectory = try backupStoreArtifacts(at: resolvedStoreURL)
            let container = try openContainer()
            try seedSafeSettings(in: container)
            return ModelContainerResult(
                container: container,
                warning: .corruptStoreRecovered(backupLocation: backupDirectory.path)
            )
        }
    }

    private static func newContainer(inMemory: Bool, storeURL: URL?) throws -> ModelContainer {
        let schema = Schema(versionedSchema: PrismSchemaV1.self)
        let configuration: ModelConfiguration
        if inMemory {
            configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        } else if let storeURL {
            configuration = ModelConfiguration("PrismNative", schema: schema, url: storeURL)
        } else {
            throw ModelContainerFactoryError.missingStoreURL
        }
        return try ModelContainer(
            for: schema,
            migrationPlan: PrismMigrationPlan.self,
            configurations: [configuration]
        )
    }

    private static func seedSafeSettings(in container: ModelContainer) throws {
        var settings = AppSettings.defaults
        settings.automaticRulesEnabled = false
        settings.unmatchedBehavior = .alwaysAsk
        settings.schemaVersion = 1
        let context = ModelContext(container)
        context.insert(SettingsRecord(settings: settings))
        try context.save()
    }

    private static func persistentStoreURL() throws -> URL {
        let directory = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let prismDirectory = directory.appending(path: "Prism")
        try FileManager.default.createDirectory(at: prismDirectory, withIntermediateDirectories: true)
        return prismDirectory.appending(path: "PrismNative.store")
    }

    private static let maxRetainedBackups = 5

    private static func shouldRecoverByBackingUpStore(after error: Error, storeURL: URL) -> Bool {
        if let factoryError = error as? ModelContainerFactoryError {
            return factoryError == .simulatedOpenFailure
        }
        if isExplicitNonCorruptionError(error) {
            return false
        }
        if isExplicitCorruptionError(error) {
            return true
        }
        return hasCorruptOnDiskStoreHeader(at: storeURL)
    }

    private static func isExplicitNonCorruptionError(_ error: Error) -> Bool {
        let nsError = error as NSError
        if nsError.domain == NSCocoaErrorDomain {
            let nonCorruptionCodes: Set<Int> = [
                NSFileReadNoPermissionError,
                NSFileWriteNoPermissionError,
                NSFileWriteOutOfSpaceError,
                NSFileWriteVolumeReadOnlyError,
                134_091, // NSPersistentStoreIncompatibleVersionHashError
                134_092, // NSPersistentStoreTimeoutError
                134_100, // NSPersistentStoreIncompatibleSchemaError
                134_110, // NSMigrationError
                134_130, // NSMigrationMissingSourceModelError
                134_140, // NSMigrationMissingMappingModelError
            ]
            if nonCorruptionCodes.contains(nsError.code) {
                return true
            }
        }
        if nsError.domain == NSPOSIXErrorDomain {
            let nonCorruptionPOSIX: Set<Int> = [
                Int(EACCES),
                Int(EPERM),
                Int(ENOSPC),
                Int(EROFS),
                Int(EMFILE),
                Int(ENFILE),
                Int(EBUSY),
                Int(EAGAIN),
                Int(EIO),
            ]
            if nonCorruptionPOSIX.contains(nsError.code) {
                return true
            }
        }
        if nsError.domain == "NSSQLiteErrorDomain" {
            // SQLITE_BUSY (5), SQLITE_LOCKED (6), SQLITE_NOMEM (7), SQLITE_READONLY (8), SQLITE_IOERR (10), SQLITE_FULL (13)
            let nonCorruptionSQLite: Set<Int> = [5, 6, 7, 8, 10, 13]
            if nonCorruptionSQLite.contains(nsError.code) {
                return true
            }
        }
        if let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? Error,
           isExplicitNonCorruptionError(underlying) {
            return true
        }
        return false
    }

    private static func isExplicitCorruptionError(_ error: Error) -> Bool {
        let nsError = error as NSError
        if nsError.domain == "NSSQLiteErrorDomain" {
            // SQLITE_CORRUPT (11), SQLITE_NOTADB (26)
            if nsError.code == 11 || nsError.code == 26 {
                return true
            }
        }
        if nsError.domain == NSCocoaErrorDomain {
            // NSPropertyListReadCorruptError (259), NSPersistentStoreInvalidTypeError (134080)
            if nsError.code == 259 || nsError.code == 134_080 {
                return true
            }
        }
        if let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? Error,
           isExplicitCorruptionError(underlying) {
            return true
        }
        return false
    }

    /// Detects obvious on-disk corruption (a directory where the store file should be,
    /// or a non-empty file lacking the standard 16-byte SQLite header) without wiping
    /// healthy SQLite stores on transient busy/lock/migration errors.
    private static func hasCorruptOnDiskStoreHeader(at storeURL: URL) -> Bool {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: storeURL.path, isDirectory: &isDirectory) else {
            return false
        }
        if isDirectory.boolValue {
            return true
        }
        guard let handle = try? FileHandle(forReadingFrom: storeURL) else {
            return false
        }
        defer { try? handle.close() }
        guard let header = try? handle.read(upToCount: 16), !header.isEmpty else {
            return false
        }
        let sqliteMagic = Data("SQLite format 3\0".utf8)
        return header != sqliteMagic
    }

    private static func backupStoreArtifacts(at storeURL: URL) throws -> URL {
        let backupRoot = storeURL.deletingLastPathComponent()
            .appending(path: "CorruptDataBackup")
        let backupDirectory = backupRoot.appending(path: uniqueBackupFolderName())
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: backupDirectory, withIntermediateDirectories: true)

        let artifacts = [
            storeURL,
            URL(fileURLWithPath: storeURL.path + "-shm"),
            URL(fileURLWithPath: storeURL.path + "-wal")
        ]
        for artifact in artifacts where fileManager.fileExists(atPath: artifact.path) {
            try fileManager.moveItem(at: artifact, to: backupDirectory.appending(path: artifact.lastPathComponent))
        }
        pruneOldBackups(in: backupRoot, keepingMostRecent: maxRetainedBackups)
        return backupDirectory
    }

    private static func pruneOldBackups(in backupRoot: URL, keepingMostRecent limit: Int) {
        guard limit > 0,
              let entries = try? FileManager.default.contentsOfDirectory(
                  at: backupRoot,
                  includingPropertiesForKeys: nil,
                  options: [.skipsHiddenFiles]
              )
        else { return }
        let sorted = entries.sorted { $0.lastPathComponent > $1.lastPathComponent }
        for stale in sorted.dropFirst(limit) {
            try? FileManager.default.removeItem(at: stale)
        }
    }

    private static func uniqueBackupFolderName() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let suffix = String(UUID().uuidString.prefix(8))
        return "\(formatter.string(from: Date()))-\(suffix)"
    }
}

private enum ModelContainerFactoryError: Error {
    case missingStoreURL
    case simulatedOpenFailure
}
