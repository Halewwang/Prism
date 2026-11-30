import Foundation

public enum LicenseTicketKind: String, Codable, Equatable, Sendable {
    case trial
    case lifetime
}

public struct LicenseTicketPayload: Codable, Equatable, Sendable {
    public let version: Int
    public let kind: LicenseTicketKind
    public let features: [String]
    public let deviceHash: String
    public let issuedAt: Int64
    public let expiresAt: Int64?
    public let licenseMasked: String?
    public let maxDevices: Int
    public let activeDevices: Int

    public init(
        version: Int = 1,
        kind: LicenseTicketKind,
        features: [String],
        deviceHash: String,
        issuedAt: Int64,
        expiresAt: Int64?,
        licenseMasked: String?,
        maxDevices: Int,
        activeDevices: Int
    ) {
        self.version = version
        self.kind = kind
        self.features = features
        self.deviceHash = deviceHash
        self.issuedAt = issuedAt
        self.expiresAt = expiresAt
        self.licenseMasked = licenseMasked
        self.maxDevices = maxDevices
        self.activeDevices = activeDevices
    }

    /// Deterministic canonical signing message shared byte-for-byte with license-server.
    public func canonicalMessage() -> String {
        let sortedFeatures = features.sorted().joined(separator: ",")
        let expiresValue = expiresAt.map(String.init) ?? "none"
        let licenseValue = licenseMasked ?? "none"
        return [
            "prism-license-v\(version)",
            "kind=\(kind.rawValue)",
            "features=\(sortedFeatures)",
            "device=\(deviceHash)",
            "issued=\(issuedAt)",
            "expires=\(expiresValue)",
            "license=\(licenseValue)",
            "maxDevices=\(maxDevices)",
            "activeDevices=\(activeDevices)",
        ].joined(separator: "\n")
    }

    public func includes(_ feature: ProFeature) -> Bool {
        features.contains(feature.rawValue)
    }
}

public struct SignedLicenseTicket: Codable, Equatable, Sendable {
    public let payload: LicenseTicketPayload
    public let signature: String

    public init(payload: LicenseTicketPayload, signature: String) {
        self.payload = payload
        self.signature = signature
    }
}

public enum LicenseState: Equatable, Sendable {
    case free
    case trial(expiresAt: Date, remainingDays: Int)
    case trialExpired
    case pro(maskedCode: String, activatedAt: Date, activeDevices: Int, maxDevices: Int)

    public var isProActive: Bool {
        switch self {
        case .pro, .trial:
            true
        case .free, .trialExpired:
            false
        }
    }

    public var isPaidPro: Bool {
        if case .pro = self { return true }
        return false
    }

    public var isTrialActive: Bool {
        if case .trial = self { return true }
        return false
    }

    public var canStartTrial: Bool {
        self == .free
    }
}

public enum LicenseCodeFormatter {
    private static let allowedAlphabet = Set("0123456789ABCDEFGHJKMNPQRSTVWXYZ")
    private static let externalAllowedAlphabet = Set("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ-_")
    private static let alphanumericAlphabet = Set("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ")
    private static let dashScalars: Set<Unicode.Scalar> = [
        "\u{2010}", "\u{2011}", "\u{2012}", "\u{2013}", "\u{2014}", "\u{2015}",
        "\u{2212}", "\u{FE58}", "\u{FE63}", "\u{FF0D}",
    ]

    public static func normalize(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        var normalized = ""
        normalized.reserveCapacity(trimmed.count)
        for scalar in trimmed.unicodeScalars {
            if CharacterSet.whitespacesAndNewlines.contains(scalar) {
                continue
            }
            if dashScalars.contains(scalar) {
                normalized.append("-")
            } else {
                normalized.unicodeScalars.append(scalar)
            }
        }
        if normalized.hasPrefix("PRISM"), !normalized.contains("-"), normalized.count == 21 {
            let body = Array(normalized.dropFirst(5))
            return "PRISM-"
                + String(body[0 ..< 4]) + "-"
                + String(body[4 ..< 8]) + "-"
                + String(body[8 ..< 12]) + "-"
                + String(body[12 ..< 16])
        }
        return normalized
    }

    public static func isValidFormat(_ raw: String) -> Bool {
        let code = normalize(raw)
        if code.hasPrefix("PRISM-") {
            let parts = code.split(separator: "-", omittingEmptySubsequences: false)
            guard parts.count == 5, parts[0] == "PRISM" else { return false }
            return parts.dropFirst().allSatisfy { segment in
                segment.count == 4 && segment.allSatisfy { allowedAlphabet.contains($0) }
            }
        }
        guard code.count >= 16, code.count <= 64,
              let first = code.first, let last = code.last,
              alphanumericAlphabet.contains(first), alphanumericAlphabet.contains(last),
              code.allSatisfy({ externalAllowedAlphabet.contains($0) })
        else {
            return false
        }
        let alnumCount = code.filter { alphanumericAlphabet.contains($0) }.count
        return alnumCount >= 12
    }

    public static func mask(_ raw: String) -> String {
        let code = normalize(raw)
        let parts = code.split(separator: "-", omittingEmptySubsequences: false)
        if parts.count == 5, parts[0] == "PRISM" {
            return "\(parts[0])-****-****-****-\(parts[4])"
        }
        if code.count >= 10 {
            return "\(code.prefix(4))-****-\(code.suffix(4))"
        }
        return "****-****"
    }
}
