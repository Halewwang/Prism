import CryptoKit
import Foundation
import PrismCore
import Testing

@Suite("License verification and entitlement policy")
struct LicenseVerifierTests {
    private static let sampleDeviceHash = String(repeating: "a", count: 64)

    @Test func verifiesCrossLanguageEd25519SignatureFromLicenseServer() {
        // Real vector produced by license-server/src/crypto.ts (Web Crypto Ed25519)
        let publicKeyBase64 = "9NxTYn/y4J0hRbohUaZVofg+PVVXiP5xPsJPCpbA/IM="
        let ticket = SignedLicenseTicket(
            payload: LicenseTicketPayload(
                version: 1,
                kind: .lifetime,
                features: ["link_preview"],
                deviceHash: Self.sampleDeviceHash,
                issuedAt: 1_764_300_000,
                expiresAt: nil,
                licenseMasked: "PRISM-****-****-****-7K9M",
                maxDevices: 2,
                activeDevices: 1
            ),
            signature: "qBaJU0orIQ9ReQpwLF1plzBVALoTkCW5X5SUewt2kW2351Cj6cTCoB7U8G_InwNBoyrnGya0suw5kLRhQA7TAw"
        )

        let verifier = LicenseVerifier(publicKeyBase64: publicKeyBase64)
        let result = verifier.verify(ticket, expectedDeviceHash: Self.sampleDeviceHash)

        #expect(result == .valid(
            .pro(
                maskedCode: "PRISM-****-****-****-7K9M",
                activatedAt: Date(timeIntervalSince1970: 1_764_300_000),
                activeDevices: 1,
                maxDevices: 2
            ),
            grantedFeatures: [.linkPreviewWindowMode]
        ))
    }

    @Test func rejectsTamperedPayloadWrongDeviceAndWrongKey() throws {
        let privateKey = Curve25519.Signing.PrivateKey()
        let verifier = LicenseVerifier(publicKeyBase64: privateKey.publicKey.rawRepresentation.base64EncodedString())
        let payload = LicenseTicketPayload(
            kind: .lifetime,
            features: [ProFeature.linkPreviewWindowMode.rawValue],
            deviceHash: Self.sampleDeviceHash,
            issuedAt: 1_764_300_000,
            expiresAt: nil,
            licenseMasked: "PRISM-****-****-****-2X4P",
            maxDevices: 2,
            activeDevices: 1
        )
        let ticket = try sign(payload, with: privateKey)

        // Wrong device hash
        #expect(verifier.verify(ticket, expectedDeviceHash: String(repeating: "b", count: 64)) == .deviceMismatch)

        // Tampered maxDevices
        let tampered = SignedLicenseTicket(
            payload: LicenseTicketPayload(
                kind: .lifetime,
                features: [ProFeature.linkPreviewWindowMode.rawValue],
                deviceHash: Self.sampleDeviceHash,
                issuedAt: 1_764_300_000,
                expiresAt: nil,
                licenseMasked: "PRISM-****-****-****-2X4P",
                maxDevices: 99,
                activeDevices: 1
            ),
            signature: ticket.signature
        )
        #expect(verifier.verify(tampered, expectedDeviceHash: Self.sampleDeviceHash) == .invalidSignature)

        // Different public key
        let otherKey = Curve25519.Signing.PrivateKey().publicKey.rawRepresentation.base64EncodedString()
        #expect(LicenseVerifier(publicKeyBase64: otherKey).verify(ticket, expectedDeviceHash: Self.sampleDeviceHash) == .invalidSignature)
    }

    @Test func validatesSevenDayTrialExpiryAndClockRollbackGuard() throws {
        let privateKey = Curve25519.Signing.PrivateKey()
        let verifier = LicenseVerifier(publicKeyBase64: privateKey.publicKey.rawRepresentation.base64EncodedString())
        let start: Int64 = 1_764_300_000
        let expires: Int64 = start + 7 * 86_400
        let payload = LicenseTicketPayload(
            kind: .trial,
            features: [ProFeature.linkPreviewWindowMode.rawValue],
            deviceHash: Self.sampleDeviceHash,
            issuedAt: start,
            expiresAt: expires,
            licenseMasked: nil,
            maxDevices: 1,
            activeDevices: 1
        )
        let ticket = try sign(payload, with: privateKey)

        // Day 1 active
        let day1 = verifier.verify(
            ticket,
            expectedDeviceHash: Self.sampleDeviceHash,
            now: Date(timeIntervalSince1970: TimeInterval(start + 100)),
            lastObservedTimestamp: start
        )
        #expect(day1 == .valid(
            .trial(expiresAt: Date(timeIntervalSince1970: TimeInterval(expires)), remainingDays: 7),
            grantedFeatures: [.linkPreviewWindowMode]
        ))

        // Clock rolled back by 1 hour from lastObservedTimestamp -> tampered (tolerance is 10 minutes)
        let rolledBack = verifier.verify(
            ticket,
            expectedDeviceHash: Self.sampleDeviceHash,
            now: Date(timeIntervalSince1970: TimeInterval(start + 3_600)),
            lastObservedTimestamp: start + 7_200 + 10
        )
        #expect(rolledBack == .clockTampered)

        // Past expiry -> trialExpired
        let expired = verifier.verify(
            ticket,
            expectedDeviceHash: Self.sampleDeviceHash,
            now: Date(timeIntervalSince1970: TimeInterval(expires + 1)),
            lastObservedTimestamp: expires
        )
        #expect(expired == .trialExpired)
    }

    @Test func entitlementPolicyDowngradesLegacyPreviewPreferenceWithoutLosingIt() {
        #expect(EntitlementPolicy.effectiveSelectorPresentationMode(stored: .preview, state: .free) == .compact)
        #expect(EntitlementPolicy.hasLockedLegacyPreviewPreference(stored: .preview, state: .free))
        #expect(!EntitlementPolicy.hasLockedLegacyPreviewPreference(stored: .compact, state: .free))

        let trialState = LicenseState.trial(expiresAt: Date().addingTimeInterval(86_400), remainingDays: 1)
        #expect(EntitlementPolicy.effectiveSelectorPresentationMode(stored: .preview, state: trialState) == .preview)
        #expect(!EntitlementPolicy.hasLockedLegacyPreviewPreference(stored: .preview, state: trialState))

        let proState = LicenseState.pro(
            maskedCode: "PRISM-****-****-****-7K9M",
            activatedAt: Date(),
            activeDevices: 1,
            maxDevices: 2
        )
        #expect(EntitlementPolicy.effectiveSelectorPresentationMode(stored: .preview, state: proState) == .preview)
        #expect(EntitlementPolicy.effectiveSelectorPresentationMode(stored: .compact, state: proState) == .compact)
        #expect(EntitlementPolicy.effectiveSelectorPresentationMode(stored: .preview, state: .trialExpired) == .compact)

        // When paywall is disabled, all features remain unlocked regardless of license state
        #expect(EntitlementPolicy.isFeatureUnlocked(.linkPreviewWindowMode, state: .free, paywallEnabled: false))
        #expect(EntitlementPolicy.effectiveSelectorPresentationMode(stored: .preview, state: .free, paywallEnabled: false) == .preview)
        #expect(!EntitlementPolicy.hasLockedLegacyPreviewPreference(stored: .preview, state: .free, paywallEnabled: false))
    }

    @Test func wildcardProAllTokenGrantsAllProFeaturesOffline() throws {
        let privateKey = Curve25519.Signing.PrivateKey()
        let verifier = LicenseVerifier(publicKeyBase64: privateKey.publicKey.rawRepresentation.base64EncodedString())
        let payload = LicenseTicketPayload(
            kind: .lifetime,
            features: [ProFeature.allProFeaturesToken],
            deviceHash: Self.sampleDeviceHash,
            issuedAt: 1_764_300_000,
            expiresAt: nil,
            licenseMasked: "PRISM-****-****-****-9Z8X",
            maxDevices: 2,
            activeDevices: 1
        )
        let ticket = try sign(payload, with: privateKey)
        let result = verifier.verify(ticket, expectedDeviceHash: Self.sampleDeviceHash)

        guard case let .valid(state, grantedFeatures) = result else {
            Issue.record("Expected valid ticket for pro_all token, got \(result)")
            return
        }
        #expect(state.isPaidPro)
        #expect(grantedFeatures == Set(ProFeature.allCases))
    }

    @Test func licenseCodeFormatterNormalizesValidatesAndMasks() {
        #expect(LicenseCodeFormatter.normalize("  prism-7k9m–2x4p—q8w3-v5n1 \n") == "PRISM-7K9M-2X4P-Q8W3-V5N1")
        #expect(LicenseCodeFormatter.normalize("prism7k9m2x4pq8w3v5n1") == "PRISM-7K9M-2X4P-Q8W3-V5N1")
        #expect(LicenseCodeFormatter.isValidFormat("prism-7k9m-2x4p-q8w3-v5n1"))
        #expect(LicenseCodeFormatter.isValidFormat("DODO-TEST-1234-ABCD-5678"))
        #expect(LicenseCodeFormatter.isValidFormat("550e8400-e29b-41d4-a716-446655440000"))
        #expect(!LicenseCodeFormatter.isValidFormat("PRISM-OOOO-1111-IIII-LLLL"))
        #expect(!LicenseCodeFormatter.isValidFormat("NOT-A-CODE"))
        #expect(LicenseCodeFormatter.mask("prism-7k9m-2x4p-q8w3-v5n1") == "PRISM-****-****-****-V5N1")
        #expect(LicenseCodeFormatter.mask("DODO-TEST-1234-ABCD-5678") == "DODO-****-5678")
    }

    private func sign(_ payload: LicenseTicketPayload, with key: Curve25519.Signing.PrivateKey) throws -> SignedLicenseTicket {
        let signature = try key.signature(for: Data(payload.canonicalMessage().utf8))
        let base64URL = signature.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        return SignedLicenseTicket(payload: payload, signature: base64URL)
    }
}
