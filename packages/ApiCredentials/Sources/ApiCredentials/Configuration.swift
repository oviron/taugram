import Foundation

public enum Configuration : String {
    enum Error: Swift.Error {
        case missingKey, invalidValue
    }
    case source = "SOURCE"
    case apiId = "TauApiId"
    case apiHash = "TauApiHash"
    case updateRepository = "TauUpdateRepository"
    case releaseTag = "TauReleaseTag"
    case updatePublicKey = "TauUpdatePublicKey"
    case buildVariant = "TauBuildVariant"

    public static func value(for key: Configuration) -> String? {
        guard let value = Bundle.main.infoDictionary?[key.rawValue] as? String else {
            return nil
        }
        return value
    }
}
