import Foundation

public enum EntitlementPolicy {
    public static func isFeatureUnlocked(
        _ feature: ProFeature,
        state: LicenseState,
        grantedFeatures: Set<ProFeature> = Set(ProFeature.allCases),
        paywallEnabled: Bool = true
    ) -> Bool {
        guard paywallEnabled else { return true }
        guard state.isProActive else { return false }
        return grantedFeatures.contains(feature)
    }

    public static func effectiveSelectorPresentationMode(
        stored: SelectorPresentationMode,
        state: LicenseState,
        grantedFeatures: Set<ProFeature> = Set(ProFeature.allCases),
        paywallEnabled: Bool = true
    ) -> SelectorPresentationMode {
        guard stored == .preview else { return .compact }
        return isFeatureUnlocked(
            .linkPreviewWindowMode,
            state: state,
            grantedFeatures: grantedFeatures,
            paywallEnabled: paywallEnabled
        )
            ? .preview
            : .compact
    }

    /// True when an existing beta user previously chose Link Preview,
    /// and now needs to start a trial or activate Pro to restore it.
    public static func hasLockedLegacyPreviewPreference(
        stored: SelectorPresentationMode,
        state: LicenseState,
        grantedFeatures: Set<ProFeature> = Set(ProFeature.allCases),
        paywallEnabled: Bool = true
    ) -> Bool {
        stored == .preview
            && !isFeatureUnlocked(
                .linkPreviewWindowMode,
                state: state,
                grantedFeatures: grantedFeatures,
                paywallEnabled: paywallEnabled
            )
    }
}
