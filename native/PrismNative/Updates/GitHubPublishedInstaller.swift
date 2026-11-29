import Foundation

struct GitHubPublishedInstaller: Equatable, Sendable {
    let version: String
    let notes: String
    let downloadURL: URL
    let fileName: String
    var isPrerelease = false
    var manifestURL: URL? = nil
    var signatureURL: URL? = nil
    var fileByteCount: Int64? = nil
    var tagName: String? = nil

    // GitHub's /releases/latest excludes the native public-test prereleases.
    static let releasesAPIURL = URL(string: "https://api.github.com/repos/Halewwang/Prism/releases?per_page=100")!
    static let releasesURL = URL(string: "https://github.com/Halewwang/Prism/releases")!

    var releasePageURL: URL {
        let tag = tagName ?? "v\(version)"
        return URL(string: "https://github.com/Halewwang/Prism/releases/tag/\(tag)") ?? Self.releasesURL
    }

    var formattedFileSize: String? {
        guard let fileByteCount, fileByteCount > 0 else { return nil }
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useMB, .useKB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: fileByteCount)
    }

    static func isNewer(_ candidate: String, than current: String) -> Bool? {
        guard let candidate = versionNumbers(candidate), let current = versionNumbers(current) else { return nil }
        return current.lexicographicallyPrecedes(candidate)
    }

    private static func versionNumbers(_ version: String) -> [Int]? {
        let components = version.split(separator: ".", omittingEmptySubsequences: false)
        guard components.count == 3,
              components.allSatisfy({ !$0.isEmpty && $0.utf8.allSatisfy { (48...57).contains($0) } })
        else { return nil }
        let numbers = components.compactMap { Int($0) }
        return numbers.count == 3 ? numbers : nil
    }
}

struct GitHubReleaseCacheEntry: Equatable, Sendable {
    let etag: String
    let payload: Data
}

enum GitHubPublishedInstallerLookup {
    private static let maximumAPIResponseBytes = 2 * 1024 * 1024

    static func load(
        from releasesURL: URL = GitHubPublishedInstaller.releasesAPIURL,
        session: URLSession? = nil
    ) async throws -> GitHubPublishedInstaller {
        try await loadWithCache(from: releasesURL, session: session, cached: nil).installer
    }

    static func loadWithCache(
        from releasesURL: URL = GitHubPublishedInstaller.releasesAPIURL,
        session: URLSession? = nil,
        cached: GitHubReleaseCacheEntry?
    ) async throws -> (installer: GitHubPublishedInstaller, updatedCache: GitHubReleaseCacheEntry?) {
        let ephemeralSession: URLSession?
        let activeSession: URLSession
        if let session {
            ephemeralSession = nil
            activeSession = session
        } else {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = 30
            configuration.timeoutIntervalForResource = 60
            let pinned = URLSession(
                configuration: configuration,
                delegate: GitHubAPIRedirectDelegate(),
                delegateQueue: nil
            )
            ephemeralSession = pinned
            activeSession = pinned
        }
        defer { ephemeralSession?.invalidateAndCancel() }

        var request = URLRequest(url: releasesURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Prism", forHTTPHeaderField: "User-Agent")
        if let cached, !cached.etag.isEmpty {
            request.setValue(cached.etag, forHTTPHeaderField: "If-None-Match")
        }
        let (data, response) = try await activeSession.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw GitHubPublishedInstallerError.unavailable
        }
        if http.statusCode == 304, let cached, cached.payload.count <= maximumAPIResponseBytes {
            return (try decode(cached.payload), cached)
        }
        if http.statusCode == 429 || (http.statusCode == 403 && http.value(forHTTPHeaderField: "X-RateLimit-Remaining") == "0") {
            throw GitHubPublishedInstallerError.rateLimited
        }
        guard (200..<300).contains(http.statusCode),
              data.count <= maximumAPIResponseBytes
        else {
            throw GitHubPublishedInstallerError.unavailable
        }
        let installer = try decode(data)
        let updatedCache: GitHubReleaseCacheEntry?
        if let etag = http.value(forHTTPHeaderField: "ETag"), !etag.isEmpty {
            updatedCache = GitHubReleaseCacheEntry(etag: etag, payload: data)
        } else {
            updatedCache = nil
        }
        return (installer, updatedCache)
    }

    static var defaultIncludePrereleases: Bool {
#if PRISM_PUBLIC_TEST || DEBUG
        true
#else
        false
#endif
    }

    static func decode(
        _ data: Data,
        includePrereleases: Bool = defaultIncludePrereleases
    ) throws -> GitHubPublishedInstaller {
        let releases = try JSONDecoder().decode([Release].self, from: data)
        let installers = releases.compactMap { release -> GitHubPublishedInstaller? in
            let version = release.tag_name.hasPrefix("v") ? String(release.tag_name.dropFirst()) : release.tag_name
            let isPrerelease = release.prerelease ?? false
            // 1.11.0 is the first native release. Never offer an Electron installer.
            guard !release.draft,
                  includePrereleases || !isPrerelease,
                  GitHubPublishedInstaller.isNewer("1.11.0", than: version) == false
            else { return nil }
            let names = includePrereleases
                ? ["Prism-\(version).dmg", "Prism-\(version)-universal-test.dmg"]
                : ["Prism-\(version).dmg"]
            let dmgAssets = release.assets.filter { names.contains($0.name) }
            guard dmgAssets.count == 1, let asset = dmgAssets.first,
                  let url = URL(string: asset.browser_download_url),
                  url.scheme?.lowercased() == "https", url.host?.lowercased() == "github.com",
                  url.user == nil, url.password == nil, url.port == nil,
                  url.query == nil, url.fragment == nil,
                  url.path == "/Halewwang/Prism/releases/download/\(release.tag_name)/\(asset.name)"
            else { return nil }
            return GitHubPublishedInstaller(
                version: version, notes: release.body ?? "", downloadURL: url, fileName: asset.name,
                isPrerelease: isPrerelease,
                manifestURL: trustedAssetURL("update-manifest.json", release: release),
                signatureURL: trustedAssetURL("update-manifest.sig", release: release),
                fileByteCount: asset.size,
                tagName: release.tag_name
            )
        }
        guard let newest = installers.max(by: { GitHubPublishedInstaller.isNewer($1.version, than: $0.version) == true }) else {
            throw GitHubPublishedInstallerError.noCompatibleRelease
        }
        return newest
    }

    private static func trustedAssetURL(_ name: String, release: Release) -> URL? {
        let assets = release.assets.filter { $0.name == name }
        guard assets.count == 1, let asset = assets.first,
              let url = URL(string: asset.browser_download_url),
              url.scheme?.lowercased() == "https", url.host?.lowercased() == "github.com",
              url.user == nil, url.password == nil, url.port == nil,
              url.query == nil, url.fragment == nil,
              url.path == "/Halewwang/Prism/releases/download/\(release.tag_name)/\(name)"
        else { return nil }
        return url
    }

    private final class GitHubAPIRedirectDelegate: NSObject, URLSessionTaskDelegate, Sendable {
        func urlSession(
            _ session: URLSession,
            task: URLSessionTask,
            willPerformHTTPRedirection response: HTTPURLResponse,
            newRequest request: URLRequest,
            completionHandler: @escaping @Sendable (URLRequest?) -> Void
        ) {
            let allowed = request.url?.scheme?.lowercased() == "https"
                && request.url?.host?.lowercased() == "api.github.com"
                && request.url?.user == nil
                && request.url?.password == nil
                && request.url?.port == nil
            completionHandler(allowed ? request : nil)
        }
    }

    private struct Release: Decodable {
        let tag_name: String
        let draft: Bool
        let prerelease: Bool?
        let body: String?
        let assets: [Asset]
    }

    private struct Asset: Decodable {
        let name: String
        let browser_download_url: String
        let size: Int64?
    }
}

enum GitHubPublishedInstallerError: Error, Equatable {
    case unavailable
    case noCompatibleRelease
    case rateLimited
}
