import Foundation
import PrismCore

enum BrowserLaunchResult: Equatable, Sendable {
    case handoffSucceeded
}

enum BrowserLaunchError: Error {
    case applicationUnavailable
    case rejected
    case timedOut
    case system(Error)
}

@MainActor
protocol BrowserLaunching: AnyObject {
    func open(_ url: URL, with browser: BrowserDescriptor) async throws -> BrowserLaunchResult
}

@MainActor
final class BrowserLauncherService: BrowserLaunching {
    private let workspace: any WorkspaceClient
    private let profileDiscovery: ChromiumProfileDiscovery

    init(
        workspace: any WorkspaceClient = SystemWorkspaceClient(),
        profileDiscovery: ChromiumProfileDiscovery = ChromiumProfileDiscovery()
    ) {
        self.workspace = workspace
        self.profileDiscovery = profileDiscovery
    }

    func open(_ url: URL, with browser: BrowserDescriptor) async throws -> BrowserLaunchResult {
        guard Self.isLaunchableURL(url), !Self.isSelfBrowser(browser) else {
            throw BrowserLaunchError.rejected
        }
        guard browser.availability == .available,
              browser.applicationURL.isFileURL,
              FileManager.default.fileExists(atPath: browser.applicationURL.path),
              FileManager.default.isReadableFile(atPath: browser.applicationURL.path) else {
            throw BrowserLaunchError.applicationUnavailable
        }

        do {
            if let profile = browser.profile {
                guard browser.id == profile.browserID(bundleIdentifier: browser.bundleIdentifier),
                      profileDiscovery.isAvailable(profile, bundleIdentifier: browser.bundleIdentifier) else {
                    throw BrowserLaunchError.applicationUnavailable
                }
                try await workspace.openApplication(
                    at: browser.applicationURL,
                    arguments: ["--profile-directory=\(profile.directoryName)", "--", url.absoluteString]
                )
            } else {
                try await workspace.open(url, with: browser.applicationURL)
            }
            return .handoffSucceeded
        } catch let error as BrowserLaunchError {
            throw error
        } catch WorkspaceClientError.applicationUnavailable {
            throw BrowserLaunchError.applicationUnavailable
        } catch WorkspaceClientError.rejected {
            throw BrowserLaunchError.rejected
        } catch WorkspaceClientError.timedOut {
            throw BrowserLaunchError.timedOut
        } catch WorkspaceClientError.system(let error) {
            throw BrowserLaunchError.system(error)
        } catch {
            throw BrowserLaunchError.system(error)
        }
    }

    private static func isLaunchableURL(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased() else { return false }
        if scheme == "http" || scheme == "https" {
            return !(url.host ?? "").isEmpty
        }
        if scheme == "file", url.isFileURL {
            let resolved = url.resolvingSymlinksInPath().standardizedFileURL
            let ext = resolved.pathExtension.lowercased()
            guard ext == "html" || ext == "htm" else { return false }
            let values = try? resolved.resourceValues(forKeys: [.isRegularFileKey])
            return values?.isRegularFile == true
        }
        return false
    }

    private static func isSelfBrowser(_ browser: BrowserDescriptor) -> Bool {
        let lowerBundle = browser.bundleIdentifier.lowercased()
        if lowerBundle == "com.prism" || lowerBundle.hasPrefix("com.prism.") {
            return true
        }
        if let mainID = Bundle.main.bundleIdentifier?.lowercased(), lowerBundle == mainID {
            return true
        }
        let mainURL = Bundle.main.bundleURL.resolvingSymlinksInPath().standardizedFileURL
        let targetURL = browser.applicationURL.resolvingSymlinksInPath().standardizedFileURL
        return targetURL == mainURL
    }
}
