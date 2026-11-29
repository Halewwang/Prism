import Foundation
import Observation
import PrismCore

@MainActor
protocol LicenseManaging: AnyObject {
    var state: LicenseState { get }
    var grantedFeatures: Set<ProFeature> { get }
    var isBusy: Bool { get }
    var lastError: LicenseOperationError? { get }
    var purchaseURL: URL { get }
    var canDeactivateCurrentMac: Bool { get }

    func reloadFromDisk()
    func refreshExpirationIfNeeded()
    @discardableResult func startSevenDayTrial() async -> Bool
    @discardableResult func activate(code: String) async -> Bool
    @discardableResult func deactivateCurrentMac() async -> Bool
    func clearError()
}

@MainActor
@Observable
final class LicenseManager: LicenseManaging {
    private(set) var state: LicenseState = .free
    private(set) var grantedFeatures: Set<ProFeature> = []
    private(set) var isBusy = false
    private(set) var lastError: LicenseOperationError?
    private(set) var canDeactivateCurrentMac = false

    let purchaseURL: URL

    @ObservationIgnored private let store: any LicenseStoring
    @ObservationIgnored private let apiClient: any LicenseAPIClientProtocol
    @ObservationIgnored private let deviceIdentity: any DeviceIdentityProviding
    @ObservationIgnored private let verifier: LicenseVerifier
    @ObservationIgnored private let now: @Sendable () -> Date

    init(
        store: any LicenseStoring = FileLicenseStore(),
        apiClient: any LicenseAPIClientProtocol = URLLicenseAPIClient(),
        deviceIdentity: any DeviceIdentityProviding = SystemDeviceIdentityProvider(),
        verifier: LicenseVerifier = LicenseVerifier(publicKeyBase64: PrismLicenseTrust.publicKeyBase64),
        purchaseURL: URL = PrismLicenseTrust.purchaseURL,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.store = store
        self.apiClient = apiClient
        self.deviceIdentity = deviceIdentity
        self.verifier = verifier
        self.purchaseURL = purchaseURL
        self.now = now
        reloadFromDisk()
    }

    func reloadFromDisk() {
        guard var record = store.load() else {
            state = .free
            grantedFeatures = []
            canDeactivateCurrentMac = false
            return
        }

        let currentDate = now()
        let currentEpoch = Int64(floor(currentDate.timeIntervalSince1970))

        guard let ticket = record.ticket else {
            state = record.trialPreviouslyEnded ? .trialExpired : .free
            grantedFeatures = []
            canDeactivateCurrentMac = false
            return
        }

        let result = verifier.verify(
            ticket,
            expectedDeviceHash: deviceIdentity.deviceHash(),
            now: currentDate,
            lastObservedTimestamp: record.lastObservedTimestamp
        )

        switch result {
        case let .valid(verifiedState, features):
            state = verifiedState
            grantedFeatures = features
            canDeactivateCurrentMac = verifiedState.isPaidPro && (record.activationCode?.isEmpty == false)
            if currentEpoch > record.lastObservedTimestamp {
                record.lastObservedTimestamp = currentEpoch
                try? store.save(record)
            }
        case .trialExpired:
            state = .trialExpired
            grantedFeatures = []
            canDeactivateCurrentMac = false
            if !record.trialPreviouslyEnded {
                record.trialPreviouslyEnded = true
                record.lastObservedTimestamp = max(record.lastObservedTimestamp, currentEpoch)
                try? store.save(record)
            }
        case .clockTampered:
            state = .trialExpired
            grantedFeatures = []
            canDeactivateCurrentMac = false
        case .invalidSignature, .deviceMismatch, .unsupportedVersion:
            state = record.trialPreviouslyEnded ? .trialExpired : .free
            grantedFeatures = []
            canDeactivateCurrentMac = false
        }
    }

    @discardableResult
    func startSevenDayTrial() async -> Bool {
        guard !isBusy else { return false }
        guard state.canStartTrial else {
            lastError = .trialAlreadyUsed
            return false
        }
        isBusy = true
        lastError = nil
        defer { isBusy = false }

        let deviceHash = deviceIdentity.deviceHash()

        do {
            let ticket = try await apiClient.startTrial(deviceHash: deviceHash)
            let currentDate = now()
            let currentEpoch = Int64(floor(currentDate.timeIntervalSince1970))
            let result = verifier.verify(
                ticket,
                expectedDeviceHash: deviceHash,
                now: currentDate,
                lastObservedTimestamp: nil
            )
            switch result {
            case let .valid(verifiedState, features):
                let record = StoredLicenseRecord(
                    ticket: ticket,
                    activationCode: nil,
                    lastObservedTimestamp: max(currentEpoch, ticket.payload.issuedAt),
                    trialPreviouslyEnded: false
                )
                try store.save(record)
                state = verifiedState
                grantedFeatures = features
                canDeactivateCurrentMac = false
                return true
            case .trialExpired:
                // If the server just issued an active trial (expiresAt > issuedAt), a local
                // `.trialExpired` verdict indicates a forward-skewed Mac clock rather than an
                // actually used trial; do not permanently lock the user out.
                if let expiresAt = ticket.payload.expiresAt, expiresAt > ticket.payload.issuedAt {
                    lastError = .invalidServerTicket
                } else {
                    persistTrialEnded(at: currentEpoch)
                    lastError = .trialAlreadyUsed
                }
                return false
            default:
                lastError = .invalidServerTicket
                return false
            }
        } catch let error as LicenseOperationError {
            if error == .trialAlreadyUsed {
                let currentEpoch = Int64(floor(now().timeIntervalSince1970))
                persistTrialEnded(at: currentEpoch)
            }
            lastError = error
            return false
        } catch {
            lastError = .serverError(error.localizedDescription)
            return false
        }
    }

    @discardableResult
    func activate(code rawCode: String) async -> Bool {
        guard !isBusy else { return false }
        let normalized = LicenseCodeFormatter.normalize(rawCode)
        guard LicenseCodeFormatter.isValidFormat(normalized) else {
            lastError = .invalidCodeFormat
            return false
        }

        isBusy = true
        lastError = nil
        defer { isBusy = false }

        let deviceHash = deviceIdentity.deviceHash()
        let deviceName = deviceIdentity.deviceName()
        let currentDate = now()
        let currentEpoch = Int64(floor(currentDate.timeIntervalSince1970))
        let previousTrialEnded = store.load()?.trialPreviouslyEnded ?? (state == .trialExpired)

        do {
            let ticket = try await apiClient.activate(
                code: normalized,
                deviceHash: deviceHash,
                deviceName: deviceName
            )
            let result = verifier.verify(
                ticket,
                expectedDeviceHash: deviceHash,
                now: currentDate,
                lastObservedTimestamp: nil
            )
            guard case let .valid(verifiedState, features) = result, verifiedState.isPaidPro else {
                lastError = .invalidServerTicket
                return false
            }
            let record = StoredLicenseRecord(
                ticket: ticket,
                activationCode: normalized,
                lastObservedTimestamp: max(currentEpoch, ticket.payload.issuedAt),
                trialPreviouslyEnded: previousTrialEnded
            )
            try store.save(record)
            state = verifiedState
            grantedFeatures = features
            canDeactivateCurrentMac = true
            return true
        } catch let error as LicenseOperationError {
            lastError = error
            return false
        } catch {
            lastError = .serverError(error.localizedDescription)
            return false
        }
    }

    @discardableResult
    func deactivateCurrentMac() async -> Bool {
        guard !isBusy else { return false }
        guard let existing = store.load(),
              let code = existing.activationCode,
              !code.isEmpty
        else {
            lastError = .missingStoredCodeForDeactivation
            return false
        }

        isBusy = true
        lastError = nil
        defer { isBusy = false }

        do {
            _ = try await apiClient.deactivate(code: code, deviceHash: deviceIdentity.deviceHash())
            let currentEpoch = Int64(floor(now().timeIntervalSince1970))
            if existing.trialPreviouslyEnded {
                try store.save(
                    StoredLicenseRecord(
                        ticket: nil,
                        activationCode: nil,
                        lastObservedTimestamp: max(existing.lastObservedTimestamp, currentEpoch),
                        trialPreviouslyEnded: true
                    )
                )
                state = .trialExpired
            } else {
                try store.clear()
                state = .free
            }
            grantedFeatures = []
            canDeactivateCurrentMac = false
            return true
        } catch let error as LicenseOperationError {
            lastError = error
            return false
        } catch {
            lastError = .serverError(error.localizedDescription)
            return false
        }
    }

    func clearError() {
        lastError = nil
    }

    func refreshExpirationIfNeeded() {
        guard case .trial = state else { return }
        reloadFromDisk()
    }

    private func persistTrialEnded(at epoch: Int64) {
        let existing = store.load()
        let record = StoredLicenseRecord(
            ticket: nil,
            activationCode: nil,
            lastObservedTimestamp: max(existing?.lastObservedTimestamp ?? 0, epoch),
            trialPreviouslyEnded: true
        )
        try? store.save(record)
        state = .trialExpired
        grantedFeatures = []
        canDeactivateCurrentMac = false
    }
}

@MainActor
@Observable
final class StaticLicenseManager: LicenseManaging {
    var state: LicenseState
    var grantedFeatures: Set<ProFeature>
    var isBusy = false
    var lastError: LicenseOperationError?
    let purchaseURL: URL
    var canDeactivateCurrentMac: Bool

    init(
        state: LicenseState = .free,
        grantedFeatures: Set<ProFeature>? = nil,
        purchaseURL: URL = PrismLicenseTrust.purchaseURL
    ) {
        self.state = state
        self.grantedFeatures = grantedFeatures ?? (state.isProActive ? Set(ProFeature.allCases) : [])
        self.purchaseURL = purchaseURL
        canDeactivateCurrentMac = state.isPaidPro
    }

    func reloadFromDisk() {}
    func refreshExpirationIfNeeded() {}

    @discardableResult
    func startSevenDayTrial() async -> Bool {
        guard state == .free else {
            lastError = .trialAlreadyUsed
            return false
        }
        state = .trial(expiresAt: Date().addingTimeInterval(7 * 86_400), remainingDays: 7)
        grantedFeatures = Set(ProFeature.allCases)
        canDeactivateCurrentMac = false
        lastError = nil
        return true
    }

    @discardableResult
    func activate(code rawCode: String) async -> Bool {
        let normalized = LicenseCodeFormatter.normalize(rawCode)
        guard LicenseCodeFormatter.isValidFormat(normalized) else {
            lastError = .invalidCodeFormat
            return false
        }
        state = .pro(
            maskedCode: LicenseCodeFormatter.mask(normalized),
            activatedAt: Date(),
            activeDevices: 1,
            maxDevices: PrismLicenseTrust.defaultMaxDevices
        )
        grantedFeatures = Set(ProFeature.allCases)
        canDeactivateCurrentMac = true
        lastError = nil
        return true
    }

    @discardableResult
    func deactivateCurrentMac() async -> Bool {
        state = .free
        grantedFeatures = []
        canDeactivateCurrentMac = false
        lastError = nil
        return true
    }

    func clearError() {
        lastError = nil
    }
}
