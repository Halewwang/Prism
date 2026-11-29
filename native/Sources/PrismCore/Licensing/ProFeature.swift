import Foundation

public enum ProFeature: String, Codable, Hashable, CaseIterable, Sendable {
    public static let allProFeaturesToken = "pro_all"

    case linkPreviewWindowMode = "link_preview"
}
