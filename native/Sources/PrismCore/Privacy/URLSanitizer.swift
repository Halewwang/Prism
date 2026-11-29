import Foundation

public struct URLSanitizer: Sendable {
    public static let `default` = URLSanitizer()
    private static let maxNestedSanitizationDepth = 3

    private static let nestedQueryValueAllowed: CharacterSet = {
        var set = CharacterSet.urlQueryAllowed
        set.remove(charactersIn: "&=+#;?")
        return set
    }()

    public init() {}

    public func sanitize(_ url: URL) -> URL? {
        sanitize(url, depth: 0)
    }

    private func sanitize(_ url: URL, depth: Int) -> URL? {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return nil
        }

        if let sanitizedPath = sanitizeMatrixParameters(inPercentEncodedPath: components.percentEncodedPath) {
            components.percentEncodedPath = sanitizedPath
        } else {
            return nil
        }

        if let query = components.percentEncodedQuery {
            var safeSegments: [String] = []

            for rawSegment in Self.splitQuerySegments(query) where !rawSegment.isEmpty {
                let equalsIndex = rawSegment.firstIndex(of: "=")
                let rawName = equalsIndex.map { rawSegment[..<$0] } ?? rawSegment[...]
                guard let decodedName = String(rawName).removingPercentEncoding else {
                    return nil
                }

                if isSensitiveQueryName(decodedName) {
                    continue
                }

                if let equalsIndex, depth < Self.maxNestedSanitizationDepth {
                    let rawValue = rawSegment[rawSegment.index(after: equalsIndex)...]
                    if let rewritten = sanitizeNestedURLSegmentIfNeeded(
                        rawName: rawName,
                        rawValue: rawValue,
                        depth: depth
                    ) {
                        if let safeSegment = rewritten {
                            safeSegments.append(safeSegment)
                        }
                        continue
                    }
                }

                safeSegments.append(String(rawSegment))
            }

            components.percentEncodedQuery = safeSegments.isEmpty
                ? nil
                : safeSegments.joined(separator: "&")
        }

        // Always strip userinfo credentials regardless of URL scheme.
        components.user = nil
        components.password = nil
        components.fragment = nil
        return components.url
    }

    /// Returns `nil` if the value is not a nested HTTP(S) URL needing modification,
    /// `.some(sanitizedSegment)` if rewritten, or `.some(nil)` if the nested URL failed closed and should be dropped.
    private func sanitizeNestedURLSegmentIfNeeded(
        rawName: Substring,
        rawValue: Substring,
        depth: Int
    ) -> String?? {
        guard let decodedValue = String(rawValue).removingPercentEncoding else {
            return .some(nil)
        }
        let lower = decodedValue.lowercased()
        guard lower.hasPrefix("http://") || lower.hasPrefix("https://"),
              let nestedURL = URL(string: decodedValue),
              let host = nestedURL.host, !host.isEmpty
        else {
            return nil
        }
        guard let sanitizedNested = sanitize(nestedURL, depth: depth + 1) else {
            return .some(nil)
        }
        guard sanitizedNested.absoluteString != nestedURL.absoluteString else {
            return nil
        }
        guard let reencoded = sanitizedNested.absoluteString.addingPercentEncoding(
            withAllowedCharacters: Self.nestedQueryValueAllowed
        ) else {
            return .some(nil)
        }
        return .some("\(rawName)=\(reencoded)")
    }

    private func sanitizeMatrixParameters(inPercentEncodedPath path: String) -> String? {
        guard path.contains(";") else { return path }
        let pathParts = path.split(separator: "/", omittingEmptySubsequences: false)
        var sanitizedParts: [String] = []
        sanitizedParts.reserveCapacity(pathParts.count)

        for part in pathParts {
            guard part.contains(";") else {
                sanitizedParts.append(String(part))
                continue
            }
            let matrixPieces = part.split(separator: ";", omittingEmptySubsequences: false)
            var kept: [Substring] = []
            if let first = matrixPieces.first {
                kept.append(first)
            }
            for param in matrixPieces.dropFirst() {
                let rawName = param.prefix { $0 != "=" }
                guard let decodedName = String(rawName).removingPercentEncoding else {
                    return nil
                }
                if !isSensitiveQueryName(decodedName) {
                    kept.append(param)
                }
            }
            sanitizedParts.append(kept.map(String.init).joined(separator: ";"))
        }
        return sanitizedParts.joined(separator: "/")
    }

    private static func splitQuerySegments(_ query: String) -> [Substring] {
        var result: [Substring] = []
        var segmentStart = query.startIndex
        var index = query.startIndex
        while index < query.endIndex {
            let ch = query[index]
            if ch == "&" || ch == ";" {
                result.append(query[segmentStart..<index])
                segmentStart = query.index(after: index)
            }
            index = query.index(after: index)
        }
        result.append(query[segmentStart..<query.endIndex])
        return result
    }

    private func isSensitiveQueryName(_ name: String) -> Bool {
        let lowercased = name.lowercased()
        if Self.sensitiveNames.contains(lowercased) || lowercased.hasPrefix("utm_") {
            return true
        }
        return Self.splitIdentifierSegments(name).contains { Self.sensitiveNameSegments.contains($0) }
    }

    private static func splitIdentifierSegments(_ name: String) -> [String] {
        var segments: [String] = []
        var current = ""
        let characters = Array(name)
        for index in characters.indices {
            let character = characters[index]
            if !character.isLetter && !character.isNumber {
                if !current.isEmpty {
                    segments.append(current.lowercased())
                    current.removeAll(keepingCapacity: true)
                }
                continue
            }
            if !current.isEmpty {
                let previous = characters[index - 1]
                let letterDigitBoundary = (previous.isLetter && character.isNumber)
                    || (previous.isNumber && character.isLetter)
                let camelBoundary: Bool
                if character.isUppercase {
                    let nextIsLowercase = index + 1 < characters.count && characters[index + 1].isLowercase
                    camelBoundary = previous.isLowercase || (previous.isUppercase && nextIsLowercase)
                } else {
                    camelBoundary = false
                }
                if letterDigitBoundary || camelBoundary {
                    segments.append(current.lowercased())
                    current.removeAll(keepingCapacity: true)
                }
            }
            current.append(character)
        }
        if !current.isEmpty {
            segments.append(current.lowercased())
        }
        return segments
    }

    private static let sensitiveNames: Set<String> = [
        "token",
        "access_token",
        "accesstoken",
        "refresh_token",
        "refreshtoken",
        "id_token",
        "idtoken",
        "auth_token",
        "authtoken",
        "api_token",
        "apitoken",
        "oauth_token",
        "oauthtoken",
        "oauth_verifier",
        "auth",
        "authorization",
        "bearer",
        "jwt",
        "code",
        "state",
        "session",
        "session_id",
        "sessionid",
        "jsessionid",
        "phpsessid",
        "sid",
        "sig",
        "signature",
        "otp",
        "nonce",
        "password",
        "pass",
        "passwd",
        "pwd",
        "secret",
        "client_secret",
        "client-secret",
        "clientsecret",
        "api_key",
        "api-key",
        "apikey",
        "key",
        "private_key",
        "privatekey",
        "secret_key",
        "secretkey",
        "access_key",
        "accesskey",
        "credential",
        "credentials",
        "assertion",
        "saml_response",
        "samlresponse",
        "saml_request",
        "samlrequest",
        "gclid",
        "fbclid"
    ]

    private static let sensitiveNameSegments: Set<String> = [
        "token",
        "auth",
        "authorization",
        "bearer",
        "jwt",
        "code",
        "state",
        "session",
        "sessionid",
        "jsessionid",
        "phpsessid",
        "sid",
        "sig",
        "signature",
        "otp",
        "nonce",
        "password",
        "pass",
        "passwd",
        "pwd",
        "secret",
        "key",
        "credential",
        "credentials",
        "assertion",
        "saml"
    ]
}
