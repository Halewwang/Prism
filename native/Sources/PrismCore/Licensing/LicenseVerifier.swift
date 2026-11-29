import CryptoKit
import Foundation

public enum LicenseVerificationResult: Equatable, Sendable {
    case valid(LicenseState, grantedFeatures: Set<ProFeature>)
    case invalidSignature
    case deviceMismatch
    case unsupportedVersion
    case clockTampered
    case trialExpired
}

public struct LicenseVerifier: Sendable {
    // Unix epoch is UTC and unaffected by timezone changes; 10 minutes absorbs NTP skew
    // without allowing a daily clock-rollback loop to extend trials indefinitely.
    private static let clockRollbackToleranceSeconds: Int64 = 600
    private static let secondsPerDay: Double = 86_400

    private let publicKeyRawData: Data?

    public init(publicKeyBase64: String) {
        if let decoded = Self.decodeBase64(publicKeyBase64.trimmingCharacters(in: .whitespacesAndNewlines)),
           decoded.count == 32
        {
            publicKeyRawData = decoded
        } else {
            publicKeyRawData = nil
        }
    }

    public func verify(
        _ ticket: SignedLicenseTicket,
        expectedDeviceHash: String,
        now: Date = Date(),
        lastObservedTimestamp: Int64? = nil
    ) -> LicenseVerificationResult {
        guard ticket.payload.version == 1 else {
            return .unsupportedVersion
        }
        guard let publicKeyRawData,
              let publicKey = try? Curve25519.Signing.PublicKey(rawRepresentation: publicKeyRawData),
              let signatureData = Self.decodeBase64URL(ticket.signature),
              signatureData.count == 64
        else {
            return .invalidSignature
        }

        let messageData = Data(ticket.payload.canonicalMessage().utf8)
        guard publicKey.isValidSignature(signatureData, for: messageData) else {
            return .invalidSignature
        }

        guard ticket.payload.deviceHash.lowercased() == expectedDeviceHash.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() else {
            return .deviceMismatch
        }

        var granted = Set(ticket.payload.features.compactMap(ProFeature.init(rawValue:)))
        if ticket.payload.features.contains(ProFeature.allProFeaturesToken) {
            granted.formUnion(ProFeature.allCases)
        }

        switch ticket.payload.kind {
        case .lifetime:
            let masked = ticket.payload.licenseMasked ?? "PRISM-****-****-****-****"
            let activatedAt = Date(timeIntervalSince1970: TimeInterval(ticket.payload.issuedAt))
            let maxDevices = max(1, ticket.payload.maxDevices)
            let activeDevices = max(1, min(ticket.payload.activeDevices, maxDevices))
            return .valid(
                .pro(
                    maskedCode: masked,
                    activatedAt: activatedAt,
                    activeDevices: activeDevices,
                    maxDevices: maxDevices
                ),
                grantedFeatures: granted
            )

        case .trial:
            guard let expiresAtEpoch = ticket.payload.expiresAt else {
                return .invalidSignature
            }
            let nowEpoch = Int64(floor(now.timeIntervalSince1970))
            if let lastObservedTimestamp,
               nowEpoch < lastObservedTimestamp - Self.clockRollbackToleranceSeconds
            {
                return .clockTampered
            }
            if nowEpoch < ticket.payload.issuedAt - Self.clockRollbackToleranceSeconds {
                return .clockTampered
            }
            if nowEpoch >= expiresAtEpoch {
                return .trialExpired
            }
            let remainingSeconds = Double(expiresAtEpoch - nowEpoch)
            let remainingDays = max(1, Int(ceil(remainingSeconds / Self.secondsPerDay)))
            return .valid(
                .trial(
                    expiresAt: Date(timeIntervalSince1970: TimeInterval(expiresAtEpoch)),
                    remainingDays: remainingDays
                ),
                grantedFeatures: granted
            )
        }
    }

    private static func decodeBase64(_ value: String) -> Data? {
        Data(base64Encoded: value)
    }

    private static func decodeBase64URL(_ value: String) -> Data? {
        var base64 = value
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = base64.count % 4
        if remainder > 0 {
            base64.append(String(repeating: "=", count: 4 - remainder))
        }
        return Data(base64Encoded: base64)
    }
}
