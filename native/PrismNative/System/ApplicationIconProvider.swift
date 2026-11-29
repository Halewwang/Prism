import AppKit
import Foundation
import PrismCore

@MainActor
protocol ApplicationIconProviding: AnyObject {
    func icon(for applicationURL: URL) -> NSImage
    func icon(bundleIdentifier: String) -> NSImage?
}

extension ApplicationIconProviding {
    func icon(for browserID: BrowserID) -> NSImage? {
        icon(bundleIdentifier: browserID.rawValue.components(separatedBy: "::profile::")[0])
    }
}

@MainActor
final class ApplicationIconProvider: ApplicationIconProviding {
    private let workspace: any WorkspaceClient
    private let applicationURL: (String) -> URL?
    private let loadInstalledApplications: @Sendable () -> [InstalledApplication]
    private var installedApplications: [InstalledApplication]?
    private var indexedInstalledHosts: [String: URL?]?
    private var preloadTask: Task<Void, Never>?
    private var icons: [URL: NSImage] = [:]
    private var applicationURLs: [String: URL] = [:]
    private var missingBundleIdentifiers: Set<String> = []
    private static let maxCachedMissingBundleIDs = 512

    init(
        workspace: any WorkspaceClient = SystemWorkspaceClient(),
        applicationURL: @escaping (String) -> URL? = { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) },
        installedApplications: @escaping @Sendable () -> [InstalledApplication] = InstalledApplicationCatalog.load
    ) {
        self.workspace = workspace
        self.applicationURL = applicationURL
        loadInstalledApplications = installedApplications
    }

    func preloadInstalledApplications() {
        guard installedApplications == nil, preloadTask == nil else { return }
        let loader = loadInstalledApplications
        preloadTask = Task { @MainActor [weak self] in
            let loaded = await Task.detached(priority: .utility) {
                let apps = loader()
                return (apps, Self.buildHostIndex(from: apps))
            }.value
            guard let self else { return }
            if self.installedApplications == nil {
                self.installedApplications = loaded.0
                self.indexedInstalledHosts = loaded.1
            }
            self.preloadTask = nil
        }
    }

    func icon(for applicationURL: URL) -> NSImage {
        if let image = icons[applicationURL] { return image }
        let image = workspace.icon(for: applicationURL)
        icons[applicationURL] = image
        return image
    }

    func icon(bundleIdentifier: String) -> NSImage? {
        guard !missingBundleIdentifiers.contains(bundleIdentifier) else { return nil }
        guard let url = applicationURLs[bundleIdentifier] ?? applicationURL(bundleIdentifier)
            ?? installedApplicationURL(matching: bundleIdentifier)
        else {
            if missingBundleIdentifiers.count >= Self.maxCachedMissingBundleIDs {
                missingBundleIdentifiers.removeAll(keepingCapacity: true)
            }
            missingBundleIdentifiers.insert(bundleIdentifier)
            return nil
        }
        applicationURLs[bundleIdentifier] = url
        return icon(for: url)
    }

    private func installedApplicationURL(matching bundleIdentifier: String) -> URL? {
        if indexedInstalledHosts == nil {
            let applications = installedApplications ?? loadInstalledApplications()
            installedApplications = applications
            indexedInstalledHosts = Self.buildHostIndex(from: applications)
        }
        guard let canonical = SourceBundleIdentity.canonical(bundleIdentifier),
              let entry = indexedInstalledHosts?[canonical]
        else {
            return nil
        }
        return entry
    }

    private nonisolated static func buildHostIndex(from applications: [InstalledApplication]) -> [String: URL?] {
        var index: [String: URL?] = [:]
        var ambiguous: Set<String> = []
        for app in applications where !SourceBundleIdentity.isHelper(app.bundleIdentifier) {
            guard let canonical = SourceBundleIdentity.canonical(app.bundleIdentifier) else { continue }
            if ambiguous.contains(canonical) { continue }
            if index[canonical] != nil {
                index[canonical] = .some(nil)
                ambiguous.insert(canonical)
            } else {
                index[canonical] = app.applicationURL
            }
        }
        return index
    }
}
