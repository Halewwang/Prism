import CryptoKit
import Foundation
import PrismCore
import Testing
@testable import PrismNative

@Suite("License manager and runtime gate")
@MainActor
struct LicenseManagerTests {
    @Test func trialLifecycleActivationDeactivationAndOfflineReload() async throws {
        let privateKey = Curve25519.Signing.PrivateKey()
        let publicKeyBase64 = privateKey.publicKey.rawRepresentation.base64EncodedString()
        let store = InMemoryLicenseStore()
        let identity = FixedDeviceIdentityProvider(hash: String(repeating: "c", count: 64), name: "Adler Mac")
        let api = MockLicenseAPI(privateKey: privateKey)
        let clock = MutableTestClock(Date(timeIntervalSince1970: 1_764_300_000))

        let manager = LicenseManager(
            store: store,
            apiClient: api,
            deviceIdentity: identity,
            verifier: LicenseVerifier(publicKeyBase64: publicKeyBase64),
            now: { clock.now }
        )

        // Starts free
        #expect(manager.state == .free)
        #expect(!manager.state.isProActive)

        // Start 7-day trial
        #expect(await manager.startSevenDayTrial())
        #expect(manager.state.isTrialActive)
        #expect(manager.state.isProActive)

        // Reload offline in a fresh manager instance -> still active trial without API calls
        let offlineAfterTrial = LicenseManager(
            store: store,
            apiClient: FailingLicenseAPI(),
            deviceIdentity: identity,
            verifier: LicenseVerifier(publicKeyBase64: publicKeyBase64),
            now: { clock.now.addingTimeInterval(2 * 86_400) }
        )
        #expect(offlineAfterTrial.state.isTrialActive)

        // Advance past 7 days -> expires in-place
        clock.now = clock.now.addingTimeInterval(7 * 86_400 + 60)
        manager.refreshExpirationIfNeeded()
        #expect(manager.state == .trialExpired)
        #expect(!manager.state.isProActive)

        // Invalid code format fails immediately without calling API
        #expect(!(await manager.activate(code: "BAD-CODE")))
        #expect(manager.lastError == .invalidCodeFormat)

        // Valid code activates lifetime Pro (up to 2 Macs)
        #expect(await manager.activate(code: "prism-7k9m-2x4p-q8w3-v5n1"))
        #expect(manager.state.isPaidPro)
        #expect(manager.canDeactivateCurrentMac)

        // Offline reload after restart preserves paid Pro without network
        let offlinePro = LicenseManager(
            store: store,
            apiClient: FailingLicenseAPI(),
            deviceIdentity: identity,
            verifier: LicenseVerifier(publicKeyBase64: publicKeyBase64),
            now: { clock.now.addingTimeInterval(365 * 86_400) }
        )
        #expect(offlinePro.state.isPaidPro)

        // Deactivating frees slot and returns to trialExpired (since trial already ended)
        #expect(await manager.deactivateCurrentMac())
        #expect(manager.state == .trialExpired)
        #expect(!manager.canDeactivateCurrentMac)
        #expect(api.deactivatedCodes == ["PRISM-7K9M-2X4P-Q8W3-V5N1"])
    }

    @Test func apiErrorMappingTrustsOnlyJSONErrorCodesAndHandlesRateLimits() {
        #expect(URLLicenseAPIClient.mapError(statusCode: 403, envelope: nil) == .serverError(""))
        #expect(URLLicenseAPIClient.mapError(statusCode: 404, envelope: nil) == .serverError(""))
        #expect(URLLicenseAPIClient.mapError(statusCode: 429, envelope: nil) == .rateLimited)
        #expect(URLLicenseAPIClient.mapError(statusCode: 429, envelope: APIErrorEnvelope(error: "rate_limited", message: "slow down", maxDevices: nil)) == .rateLimited)
        #expect(URLLicenseAPIClient.mapError(statusCode: 403, envelope: APIErrorEnvelope(error: "license_revoked", message: nil, maxDevices: nil)) == .licenseRevoked)
        #expect(URLLicenseAPIClient.mapError(statusCode: 404, envelope: APIErrorEnvelope(error: "license_not_found", message: nil, maxDevices: nil)) == .licenseNotFound)
    }

    @Test func legacyPreviewSettingDowngradesUntilUnlockedAndSurvivesResetSettings() async throws {
        let settingsRepo = InMemorySettingsRepository()
        var legacySettings = AppSettings.defaults
        legacySettings.selectorPresentationMode = .preview
        legacySettings.linkPreviewPositionMode = .lastClosedPosition
        try settingsRepo.save(legacySettings)

        let licenseManager = StaticLicenseManager(state: .free)
        let environment = AppEnvironment(
            route: .settings,
            unmatchedBehavior: .alwaysAsk,
            updateChecker: DisabledUpdateChecker(),
            licenseManager: licenseManager,
            paywallEnabled: true,
            ruleRepository: InMemoryRuleRepository(),
            historyRepository: InMemoryHistoryRepository(),
            browserPreferenceRepository: InMemoryBrowserPreferenceRepository(),
            settingsRepository: settingsRepo
        )
        _ = await environment.restoreAndReconcile(
            queue: LinkRequestQueue(store: InMemoryLicensePendingStore()),
            warningSource: nil
        )

        // Stored preference stays .preview, runtime effective mode downgrades to .compact
        #expect(environment.settings.selectorPresentationMode == .preview)
        #expect(environment.effectiveSelectorPresentationMode == .compact)
        #expect(environment.hasLockedLegacyPreviewPreference)

        // Starting trial immediately restores .preview without losing saved position preference
        #expect(await licenseManager.startSevenDayTrial())
        #expect(environment.effectiveSelectorPresentationMode == .preview)
        #expect(!environment.hasLockedLegacyPreviewPreference)
        #expect(environment.settings.linkPreviewPositionMode == .lastClosedPosition)

        // Activating Pro survives Reset All Settings
        #expect(await licenseManager.activate(code: "PRISM-7K9M-2X4P-Q8W3-V5N1"))
        #expect(environment.resetSettingsToDefaults())
        #expect(environment.licenseState.isPaidPro)
    }

    @Test func deviceLimitErrorSurfacesTwoMacLimit() async {
        let privateKey = Curve25519.Signing.PrivateKey()
        let publicKeyBase64 = privateKey.publicKey.rawRepresentation.base64EncodedString()
        let api = MockLicenseAPI(privateKey: privateKey)
        api.failNextActivateWith = .deviceLimitReached(maxDevices: 2)

        let manager = LicenseManager(
            store: InMemoryLicenseStore(),
            apiClient: api,
            deviceIdentity: FixedDeviceIdentityProvider(),
            verifier: LicenseVerifier(publicKeyBase64: publicKeyBase64)
        )

        #expect(!(await manager.activate(code: "PRISM-7K9M-2X4P-Q8W3-V5N1")))
        #expect(manager.lastError == .deviceLimitReached(maxDevices: 2))
        #expect(manager.state == .free)
    }
}

private final class MockLicenseAPI: LicenseAPIClientProtocol, @unchecked Sendable {
    private let privateKey: Curve25519.Signing.PrivateKey
    var failNextActivateWith: LicenseOperationError?
    var deactivatedCodes: [String] = []

    init(privateKey: Curve25519.Signing.PrivateKey) {
        self.privateKey = privateKey
    }

    func startTrial(deviceHash: String) async throws -> SignedLicenseTicket {
        let now: Int64 = 1_764_300_000
        let payload = LicenseTicketPayload(
            kind: .trial,
            features: [ProFeature.linkPreviewWindowMode.rawValue],
            deviceHash: deviceHash,
            issuedAt: now,
            expiresAt: now + 7 * 86_400,
            licenseMasked: nil,
            maxDevices: 1,
            activeDevices: 1
        )
        return try sign(payload)
    }

    func activate(code: String, deviceHash: String, deviceName _: String) async throws -> SignedLicenseTicket {
        if let error = failNextActivateWith {
            failNextActivateWith = nil
            throw error
        }
        let now: Int64 = 1_764_300_000
        let payload = LicenseTicketPayload(
            kind: .lifetime,
            features: [ProFeature.linkPreviewWindowMode.rawValue],
            deviceHash: deviceHash,
            issuedAt: now,
            expiresAt: nil,
            licenseMasked: LicenseCodeFormatter.mask(code),
            maxDevices: 2,
            activeDevices: 1
        )
        return try sign(payload)
    }

    func deactivate(code: String, deviceHash _: String) async throws -> Bool {
        deactivatedCodes.append(code)
        return true
    }

    private func sign(_ payload: LicenseTicketPayload) throws -> SignedLicenseTicket {
        let sig = try privateKey.signature(for: Data(payload.canonicalMessage().utf8))
        let base64URL = sig.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        return SignedLicenseTicket(payload: payload, signature: base64URL)
    }
}

private struct FailingLicenseAPI: LicenseAPIClientProtocol {
    func startTrial(deviceHash _: String) async throws -> SignedLicenseTicket {
        throw LicenseOperationError.networkUnavailable
    }

    func activate(code _: String, deviceHash _: String, deviceName _: String) async throws -> SignedLicenseTicket {
        throw LicenseOperationError.networkUnavailable
    }

    func deactivate(code _: String, deviceHash _: String) async throws -> Bool {
        throw LicenseOperationError.networkUnavailable
    }
}

private actor InMemoryLicensePendingStore: PendingRequestStore {
    private var snapshot = PendingRequestSnapshot(pendingRequests: [], terminalRecords: [])
    func load() async throws -> PendingRequestSnapshot { snapshot }
    func save(_ snapshot: PendingRequestSnapshot) async throws { self.snapshot = snapshot }
}

private final class MutableTestClock: @unchecked Sendable {
    var now: Date
    init(_ now: Date) { self.now = now }
}
