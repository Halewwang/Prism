import Foundation
import PrismCore

@MainActor
protocol BrowserCataloging: AnyObject {
    func scan() async throws -> [BrowserDescriptor]
    func scanForSelector() async throws -> [BrowserDescriptor]
    func recordBrowserUse(_ id: BrowserID) async
}

extension BrowserCataloging {
    func scanForSelector() async throws -> [BrowserDescriptor] { try await scan() }
    func recordBrowserUse(_: BrowserID) async {}
}

enum BrowserCatalogError: Error, Equatable {
    case cannotOpenWebLinks
    case invalidApplication
    case preferenceStorageUnavailable
}

@MainActor
final class BrowserCatalogService: BrowserCataloging {
    private static let httpProbeURL = URL(string: "http://example.com")!
    private static let httpsProbeURL = URL(string: "https://example.com")!

    private let workspace: any WorkspaceClient
    private let configuredCustomBrowsers: [BrowserDescriptor]
    private let configuredSelectorOrder: [BrowserID]
    private let browserPreferences: (any BrowserPreferenceRepository)?
    private let prismBundleIdentifier: String
    private let profileDiscovery: ChromiumProfileDiscovery

    init(
        workspace: any WorkspaceClient = SystemWorkspaceClient(),
        customBrowsers: [BrowserDescriptor] = [],
        savedSelectorOrder: [BrowserID] = [],
        browserPreferences: (any BrowserPreferenceRepository)? = nil,
        prismBundleIdentifier: String = Bundle.main.bundleIdentifier ?? "com.prism.app",
        profileDiscovery: ChromiumProfileDiscovery = ChromiumProfileDiscovery()
    ) {
        self.workspace = workspace
        configuredCustomBrowsers = customBrowsers
        configuredSelectorOrder = savedSelectorOrder
        self.browserPreferences = browserPreferences
        self.prismBundleIdentifier = prismBundleIdentifier.lowercased()
        self.profileDiscovery = profileDiscovery
    }

    func scan() async throws -> [BrowserDescriptor] {
        let customBrowsers = try browserPreferences?.customBrowsers() ?? configuredCustomBrowsers
        let savedSelectorOrder = try browserPreferences?.orderedBrowserIDs() ?? configuredSelectorOrder
        let alternateNames = try browserPreferences?.browserAlternateNames() ?? [:]
        let systemCandidateURLs = workspace.applicationURLs(toOpen: Self.httpProbeURL)
            + workspace.applicationURLs(toOpen: Self.httpsProbeURL)
        let prismID = prismBundleIdentifier
        let discovery = profileDiscovery

        let discovered = await Task.detached(priority: .userInitiated) {
            Self.discoverBrowsersOffMainActor(
                systemCandidateURLs: systemCandidateURLs,
                customBrowsers: customBrowsers,
                alternateNames: alternateNames,
                prismBundleIdentifier: prismID,
                profileDiscovery: discovery
            )
        }.value

        return ordered(discovered, savedSelectorOrder: savedSelectorOrder)
    }

    func scanForSelector() async throws -> [BrowserDescriptor] {
        let installed = try await scan()
        let hidden = Set(try browserPreferences?.hiddenBrowserIDs() ?? [])
        let recentIDs = try recentIDsForSelector(installedIDs: installed.map(\.id))
        let visible = installed.filter { !hidden.contains($0.id) }
        guard !recentIDs.isEmpty else { return visible }
        return applyingMostRecentOrder(to: visible, recentIDs: recentIDs)
    }

    func recordBrowserUse(_ id: BrowserID) async {
        guard let browserPreferences else { return }
        do {
            let recent = try browserPreferences.recentBrowserIDs()
            try browserPreferences.saveRecentBrowserIDs(BrowserMostRecentOrder.remembering(id, recentIDs: recent))
        } catch {
            return
        }
    }

    func saveCustomBrowser(at applicationURL: URL) throws -> BrowserDescriptor {
        guard let browserPreferences else {
            throw BrowserCatalogError.preferenceStorageUnavailable
        }
        guard let candidate = Self.browserDescriptor(
            at: applicationURL,
            origin: .custom,
            prismBundleIdentifier: prismBundleIdentifier
        ) else {
            throw BrowserCatalogError.invalidApplication
        }

        let resolvedCandidateURL = Self.resolvedApplicationURL(applicationURL)
        let httpApplications = Set(
            workspace.applicationURLs(toOpen: Self.httpProbeURL).map(Self.resolvedApplicationURL)
        )
        let httpsApplications = Set(
            workspace.applicationURLs(toOpen: Self.httpsProbeURL).map(Self.resolvedApplicationURL)
        )
        guard httpApplications.contains(resolvedCandidateURL), httpsApplications.contains(resolvedCandidateURL) else {
            throw BrowserCatalogError.cannotOpenWebLinks
        }

        let existingBrowsers = try browserPreferences.customBrowsers()
        let selectorOrder = existingBrowsers.first(where: { $0.id == candidate.id })?.selectorOrder
            ?? (existingBrowsers.map(\.selectorOrder).max().map { $0 + 1 } ?? 0)
        let saved = BrowserDescriptor(
            id: candidate.id,
            bundleIdentifier: candidate.bundleIdentifier,
            displayName: candidate.displayName,
            applicationURL: candidate.applicationURL,
            securityScopedBookmark: candidate.securityScopedBookmark,
            origin: .custom,
            availability: .available,
            selectorOrder: selectorOrder
        )
        try browserPreferences.upsertCustomBrowser(saved)
        return saved
    }

    private nonisolated static func discoverBrowsersOffMainActor(
        systemCandidateURLs: [URL],
        customBrowsers: [BrowserDescriptor],
        alternateNames: [BrowserID: String],
        prismBundleIdentifier: String,
        profileDiscovery: ChromiumProfileDiscovery
    ) -> [BrowserDescriptor] {
        var byBundleIdentifier: [String: BrowserDescriptor] = [:]
        var identifiersInDiscoveryOrder: [String] = []

        for applicationURL in uniqueApplicationURLs(systemCandidateURLs) {
            add(
                browserDescriptor(
                    at: applicationURL,
                    origin: .system,
                    prismBundleIdentifier: prismBundleIdentifier
                ),
                to: &byBundleIdentifier,
                discoveryOrder: &identifiersInDiscoveryOrder
            )
        }

        for customBrowser in customBrowsers {
            add(
                browserDescriptor(
                    at: customBrowser.applicationURL,
                    origin: .custom,
                    bookmark: customBrowser.securityScopedBookmark,
                    prismBundleIdentifier: prismBundleIdentifier
                ),
                to: &byBundleIdentifier,
                discoveryOrder: &identifiersInDiscoveryOrder
            )
        }

        return identifiersInDiscoveryOrder.compactMap { byBundleIdentifier[$0] }.flatMap { browser in
            [browser] + profileDiscovery.profiles(for: browser.bundleIdentifier).map { profile in
                BrowserDescriptor(
                    id: profile.browserID(bundleIdentifier: browser.bundleIdentifier),
                    bundleIdentifier: browser.bundleIdentifier,
                    displayName: "\(browser.originalDisplayName) · \(profile.displayName)",
                    applicationURL: browser.applicationURL,
                    securityScopedBookmark: browser.securityScopedBookmark,
                    origin: browser.origin,
                    availability: .available,
                    selectorOrder: 0,
                    profile: profile
                )
            }
        }.map { browser in
            browser.withAlternateName(alternateNames[browser.id])
        }
    }

    private nonisolated static func add(
        _ browser: BrowserDescriptor?,
        to browsers: inout [String: BrowserDescriptor],
        discoveryOrder: inout [String]
    ) {
        guard let browser, browsers[browser.bundleIdentifier] == nil else { return }
        browsers[browser.bundleIdentifier] = browser
        discoveryOrder.append(browser.bundleIdentifier)
    }

    private nonisolated static func browserDescriptor(
        at applicationURL: URL,
        origin: BrowserOrigin,
        bookmark: Data? = nil,
        prismBundleIdentifier: String
    ) -> BrowserDescriptor? {
        guard applicationURL.isFileURL else { return nil }

        let resolvedURL = resolvedApplicationURL(applicationURL)
        var isDirectory: ObjCBool = false
        let fileManager = FileManager.default
        guard resolvedURL.isFileURL,
              resolvedURL.pathExtension == "app",
              fileManager.fileExists(atPath: resolvedURL.path, isDirectory: &isDirectory),
              isDirectory.boolValue,
              fileManager.isReadableFile(atPath: resolvedURL.path),
              let bundle = Bundle(url: resolvedURL),
              fileManager.isReadableFile(atPath: resolvedURL.appending(path: "Contents/Info.plist").path),
              let bundleIdentifier = bundle.bundleIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines),
              !bundleIdentifier.isEmpty else {
            return nil
        }

        // QA builds register web handlers under other identities in Prism's namespace.
        let normalizedIdentifier = bundleIdentifier.lowercased()
        guard normalizedIdentifier != prismBundleIdentifier,
              normalizedIdentifier != "com.prism",
              !normalizedIdentifier.hasPrefix("com.prism.") else {
            return nil
        }

        let displayName = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
            ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
            ?? resolvedURL.deletingPathExtension().lastPathComponent
        return BrowserDescriptor(
            id: BrowserID(rawValue: bundleIdentifier),
            bundleIdentifier: bundleIdentifier,
            displayName: displayName,
            applicationURL: resolvedURL,
            securityScopedBookmark: bookmark,
            origin: origin,
            availability: .available,
            selectorOrder: 0
        )
    }

    private nonisolated static func uniqueApplicationURLs(_ applicationURLs: [URL]) -> [URL] {
        var seen: Set<URL> = []
        return applicationURLs.filter { seen.insert(resolvedApplicationURL($0)).inserted }
    }

    private nonisolated static func resolvedApplicationURL(_ url: URL) -> URL {
        guard url.isFileURL else { return url }
        return url.resolvingSymlinksInPath().standardizedFileURL
    }

    private func recentIDsForSelector(installedIDs: [BrowserID]) throws -> [BrowserID] {
        guard let browserPreferences else { return [] }
        let stored = try browserPreferences.recentBrowserIDs()
        let pruned = BrowserMostRecentOrder.pruned(recentIDs: stored, installedIDs: installedIDs)
        if pruned != stored {
            do {
                try browserPreferences.saveRecentBrowserIDs(pruned)
            } catch {
                // The selector still omits browsers that are no longer installed.
            }
        }
        return pruned
    }

    private func applyingMostRecentOrder(
        to browsers: [BrowserDescriptor],
        recentIDs: [BrowserID]
    ) -> [BrowserDescriptor] {
        let orderedIDs = BrowserMostRecentOrder.orderedIDs(existing: browsers.map(\.id), recentIDs: recentIDs)
        var byID: [BrowserID: BrowserDescriptor] = [:]
        for browser in browsers where byID[browser.id] == nil {
            byID[browser.id] = browser
        }
        return orderedIDs.enumerated().compactMap { index, id in
            byID[id]?.withSelectorOrder(index)
        }
    }

    private func ordered(
        _ browsers: [BrowserDescriptor],
        savedSelectorOrder: [BrowserID]
    ) -> [BrowserDescriptor] {
        var positions: [BrowserID: Int] = [:]
        for id in savedSelectorOrder where positions[id] == nil {
            positions[id] = positions.count
        }
        let defaultPosition = positions.count
        let sorted = browsers.enumerated().sorted { lhs, rhs in
            let lhsPosition = positions[lhs.element.id] ?? (defaultPosition + lhs.offset)
            let rhsPosition = positions[rhs.element.id] ?? (defaultPosition + rhs.offset)
            if lhsPosition != rhsPosition {
                return lhsPosition < rhsPosition
            }
            return lhs.offset < rhs.offset
        }
        return sorted.enumerated().map { index, element in
            element.element.withSelectorOrder(index)
        }
    }
}
