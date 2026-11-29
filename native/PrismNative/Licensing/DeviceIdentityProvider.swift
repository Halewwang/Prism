import CryptoKit
import Darwin
import Foundation
import IOKit

protocol DeviceIdentityProviding: Sendable {
    func deviceHash() -> String
    func deviceName() -> String
}

struct SystemDeviceIdentityProvider: DeviceIdentityProviding {
    private static let salt = "prism-device-v1:"
    private let fallbackStorageURL: URL

    init(fallbackStorageURL: URL? = nil) {
        if let fallbackStorageURL {
            self.fallbackStorageURL = fallbackStorageURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory())
            self.fallbackStorageURL = appSupport
                .appending(path: "Prism", directoryHint: .isDirectory)
                .appending(path: "device-id")
        }
    }

    func deviceHash() -> String {
        let rawUUID = Self.readIOPlatformUUID() ?? loadOrCreateFallbackUUID()
        return Self.hash(rawUUID: rawUUID)
    }

    func deviceName() -> String {
        // Use the non-PII hardware model identifier via instant local sysctl instead of
        // `Host.current().localizedName` (which blocks the main thread on DNS and exposes user hostnames).
        var size = 0
        guard sysctlbyname("hw.model", nil, &size, nil, 0) == 0, size > 1 else {
            return "Mac"
        }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname("hw.model", &buffer, &size, nil, 0) == 0 else {
            return "Mac"
        }
        let utf8Bytes = buffer.prefix { $0 != 0 }.map(UInt8.init(bitPattern:))
        let model = String(decoding: utf8Bytes, as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return model.isEmpty ? "Mac" : model
    }

    static func hash(rawUUID: String) -> String {
        let input = Data((salt + rawUUID.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()).utf8)
        let digest = SHA256.hash(data: input)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private static func readIOPlatformUUID() -> String? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        guard let cfValue = IORegistryEntryCreateCFProperty(
            service,
            kIOPlatformUUIDKey as CFString,
            kCFAllocatorDefault,
            0
        )?.takeRetainedValue() else {
            return nil
        }
        guard let uuid = cfValue as? String, !uuid.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        return uuid
    }

    private func loadOrCreateFallbackUUID() -> String {
        if let existing = try? String(contentsOf: fallbackStorageURL, encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !existing.isEmpty
        {
            return existing
        }
        let created = UUID().uuidString
        let fileManager = FileManager.default
        let directory = fallbackStorageURL.deletingLastPathComponent()
        try? fileManager.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        let temporary = directory.appending(path: ".device-id-\(UUID().uuidString).tmp")
        if fileManager.createFile(
            atPath: temporary.path,
            contents: Data(created.utf8),
            attributes: [.posixPermissions: 0o600]
        ) {
            if fileManager.fileExists(atPath: fallbackStorageURL.path) {
                _ = try? fileManager.replaceItemAt(fallbackStorageURL, withItemAt: temporary)
            } else {
                try? fileManager.moveItem(at: temporary, to: fallbackStorageURL)
            }
        }
        return created
    }
}

struct FixedDeviceIdentityProvider: DeviceIdentityProviding {
    let hashValue: String
    let nameValue: String

    init(hash: String = String(repeating: "a", count: 64), name: String = "Test Mac") {
        hashValue = hash
        nameValue = name
    }

    func deviceHash() -> String { hashValue }
    func deviceName() -> String { nameValue }
}
