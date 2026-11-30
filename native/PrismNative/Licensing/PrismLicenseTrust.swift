import Foundation

enum PrismLicenseTrust {
    /// Master switch for Prism Pro paywall gating and licensing UI.
    /// Keep `false` until custom API/website domains and live checkout URLs are configured.
    static var isPaywallEnabled: Bool {
        #if DEBUG
        if ProcessInfo.processInfo.environment["PRISM_ENABLE_PAYWALL"] == "1" {
            return true
        }
        #endif
        return false
    }

    /// Independent Ed25519 public key for Prism Pro license & 7-day trial tickets.
    /// Replace with your production public key generated via `license-server/scripts/generate-keypair.mjs`.
    static var publicKeyBase64: String {
        #if DEBUG
        if let override = ProcessInfo.processInfo.environment["PRISM_LICENSE_PUBLIC_KEY"], !override.isEmpty {
            return override
        }
        #endif
        return "GzW13/V/Tr7GvBV0kteb0HSvU+SmF07/n4yFJyhwwnY="
    }

    /// License server base URL (deploy `license-server/` to Cloudflare Workers and bind your custom domain).
    static var apiBaseURL: URL {
        #if DEBUG
        if let override = ProcessInfo.processInfo.environment["PRISM_LICENSE_API_URL"],
           let url = URL(string: override)
        {
            return url
        }
        #endif
        return URL(string: "https://prism-license-server.halewwang.workers.dev")!
    }

    /// Pricing / checkout page URL for purchasing an activation code ($4.99 USD · 2 Macs via Dodo Payments).
    static let purchaseURL = URL(string: "https://checkout.dodopayments.com/buy/pdt_0Nt2X22WlSSo5jMw3HblW?quantity=1")!

    static let defaultMaxDevices = 2
    static let trialDays = 7
}
