import Foundation
import PrismCore

enum LicenseOperationError: Error, Equatable, Sendable {
    case invalidCodeFormat
    case licenseNotFound
    case licenseRevoked
    case deviceLimitReached(maxDevices: Int)
    case trialAlreadyUsed
    case rateLimited
    case invalidServerTicket
    case networkUnavailable
    case serverError(String)
    case missingStoredCodeForDeactivation

    var localizedMessage: String {
        switch self {
        case .invalidCodeFormat:
            return String(
                localized: "license.error.invalidCodeFormat",
                defaultValue: "Invalid activation code format. Expected PRISM-XXXX-XXXX-XXXX-XXXX."
            )
        case .licenseNotFound:
            return String(
                localized: "license.error.notFound",
                defaultValue: "This activation code was not found. Please check it and try again."
            )
        case .licenseRevoked:
            return String(
                localized: "license.error.revoked",
                defaultValue: "This activation code is no longer valid."
            )
        case let .deviceLimitReached(maxDevices):
            return String(
                format: String(
                    localized: "license.error.deviceLimitReached",
                    defaultValue: "This activation code is already active on %lld Macs. Deactivate one Mac in Settings before activating another."
                ),
                Int64(maxDevices)
            )
        case .trialAlreadyUsed:
            return String(
                localized: "license.error.trialAlreadyUsed",
                defaultValue: "This Mac has already used its 7-day free trial."
            )
        case .rateLimited:
            return String(
                localized: "license.error.rateLimited",
                defaultValue: "Too many requests. Please wait a minute and try again."
            )
        case .invalidServerTicket:
            return String(
                localized: "license.error.invalidTicket",
                defaultValue: "The license response could not be verified. Please try again."
            )
        case .networkUnavailable:
            return String(
                localized: "license.error.networkUnavailable",
                defaultValue: "Could not reach the license server. Check your internet connection and try again."
            )
        case let .serverError(detail):
            return detail.isEmpty
                ? String(
                    localized: "license.error.serverGeneric",
                    defaultValue: "The license server returned an unexpected error. Please try again."
                )
                : detail
        case .missingStoredCodeForDeactivation:
            return String(
                localized: "license.error.missingStoredCode",
                defaultValue: "No local activation code was found to deactivate."
            )
        }
    }
}

protocol LicenseAPIClientProtocol: Sendable {
    func startTrial(deviceHash: String) async throws -> SignedLicenseTicket
    func activate(code: String, deviceHash: String, deviceName: String) async throws -> SignedLicenseTicket
    func deactivate(code: String, deviceHash: String) async throws -> Bool
}

struct URLLicenseAPIClient: LicenseAPIClientProtocol {
    private let baseURL: URL
    private let session: URLSession

    init(
        baseURL: URL = PrismLicenseTrust.apiBaseURL,
        session: URLSession = .shared
    ) {
        self.baseURL = baseURL
        self.session = session
    }

    func startTrial(deviceHash: String) async throws -> SignedLicenseTicket {
        let response: TicketEnvelope = try await post(
            path: "v1/trial/start",
            body: ["deviceHash": deviceHash]
        )
        return response.ticket
    }

    func activate(code: String, deviceHash: String, deviceName: String) async throws -> SignedLicenseTicket {
        let response: TicketEnvelope = try await post(
            path: "v1/licenses/activate",
            body: [
                "code": code,
                "deviceHash": deviceHash,
                "deviceName": deviceName,
            ]
        )
        return response.ticket
    }

    func deactivate(code: String, deviceHash: String) async throws -> Bool {
        let response: DeactivateEnvelope = try await post(
            path: "v1/licenses/deactivate",
            body: [
                "code": code,
                "deviceHash": deviceHash,
            ]
        )
        return response.deactivated
    }

    private func post<ResponseBody: Decodable>(
        path: String,
        body: [String: String]
    ) async throws -> ResponseBody {
        let url = baseURL.appending(path: path)
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Prism-macOS", forHTTPHeaderField: "User-Agent")
        request.httpBody = try JSONEncoder().encode(body)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw LicenseOperationError.networkUnavailable
        }

        guard let http = response as? HTTPURLResponse else {
            throw LicenseOperationError.networkUnavailable
        }

        if (200 ..< 300).contains(http.statusCode) {
            do {
                return try JSONDecoder().decode(ResponseBody.self, from: data)
            } catch {
                throw LicenseOperationError.invalidServerTicket
            }
        }

        let apiError = try? JSONDecoder().decode(APIErrorEnvelope.self, from: data)
        throw Self.mapError(statusCode: http.statusCode, envelope: apiError)
    }

    static func mapError(statusCode: Int, envelope: APIErrorEnvelope?) -> LicenseOperationError {
        switch envelope?.error {
        case "invalid_code_format":
            return .invalidCodeFormat
        case "license_not_found":
            return .licenseNotFound
        case "license_revoked":
            return .licenseRevoked
        case "device_limit_reached":
            return .deviceLimitReached(maxDevices: envelope?.maxDevices ?? PrismLicenseTrust.defaultMaxDevices)
        case "trial_already_used":
            return .trialAlreadyUsed
        case "rate_limited":
            return .rateLimited
        default:
            if statusCode == 429 { return .rateLimited }
            return .serverError(envelope?.message ?? "")
        }
    }
}

private struct TicketEnvelope: Decodable {
    let ticket: SignedLicenseTicket
}

private struct DeactivateEnvelope: Decodable {
    let deactivated: Bool
}

struct APIErrorEnvelope: Decodable {
    let error: String?
    let message: String?
    let maxDevices: Int?
}
