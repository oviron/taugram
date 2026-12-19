import Cocoa
import Security

public final class ApiEnvironment {
    public static let apiId: Int32 = {
        guard let value = Configuration.value(for: .apiId).flatMap({ Int32($0) }), value > 0 else {
            fatalError("TAU_API_ID is not set: copy Telegram-Mac/secrets.xcconfig.example to Telegram-Mac/secrets.xcconfig")
        }
        return value
    }()
    public static let apiHash: String = {
        guard let value = Configuration.value(for: .apiHash), value.count == 32 else {
            fatalError("TAU_API_HASH is not set: copy Telegram-Mac/secrets.xcconfig.example to Telegram-Mac/secrets.xcconfig")
        }
        return value
    }()
    
    public static var bundleId: String {
        return "com.kidzyaka.taugram"
    }
    public static var teamId: String {
        return "AF4N4AKWPQ"
    }
    
    
    
    internal enum SigningTeam: Equatable {
        case team(String)
        case none
        case unknown
    }

    internal static func signingTeam(status: OSStatus, information: [String: Any]?) -> SigningTeam {
        guard status == errSecSuccess, let information else {
            return .unknown
        }
        guard let team = information[kSecCodeInfoTeamIdentifier as String] else {
            guard let identifier = information[kSecCodeInfoIdentifier as String] as? String, !identifier.isEmpty else {
                return .unknown
            }
            return .none
        }
        guard let identifier = team as? String, !identifier.isEmpty else {
            return .unknown
        }
        return .team(identifier)
    }

    private static let currentSigningTeam: SigningTeam = {
        var code: SecCode?
        guard SecCodeCopySelf(SecCSFlags(), &code) == errSecSuccess, let selfCode = code else {
            return .unknown
        }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(selfCode, SecCSFlags(), &staticCode) == errSecSuccess, let target = staticCode else {
            return .unknown
        }
        var info: CFDictionary?
        let status = SecCodeCopySigningInformation(target, SecCSFlags(rawValue: kSecCSSigningInformation), &info)
        return signingTeam(status: status, information: info as? [String: Any])
    }()

    private static func hasMatchingTeamIdentifier(_ expected: String) -> Bool {
        return currentSigningTeam == .team(expected)
    }

    public static var hasAppleTeamIdentifier: Bool {
        return currentSigningTeam != .none
    }

    internal static func isWritableDirectory(_ url: URL) -> Bool {
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: url, withIntermediateDirectories: true, attributes: nil)
            let probe = url.appendingPathComponent(".write-probe-\(ProcessInfo.processInfo.processIdentifier)")
            guard fm.createFile(atPath: probe.path, contents: Data()) else {
                return false
            }
            try? fm.removeItem(at: probe)
            return true
        } catch {
            return false
        }
    }

    internal static func resolveContainerRoot(
        hasMatchingTeam: Bool,
        groupContainerURL: () -> URL?,
        appSupportURL: () -> URL?,
        isWritable: (URL) -> Bool,
        bundleId: String,
        prefix: String
    ) -> (url: URL, isGroupContainer: Bool)? {
        if hasMatchingTeam,
           let groupRoot = groupContainerURL(),
           isWritable(groupRoot.appendingPathComponent(prefix)) {
            return (groupRoot, true)
        }
        if let appSupport = appSupportURL() {
            let fallbackRoot = appSupport.appendingPathComponent(bundleId, isDirectory: true)
            if isWritable(fallbackRoot.appendingPathComponent(prefix)) {
                return (fallbackRoot, false)
            }
        }
        return nil
    }

    private static let resolvedContainerRoot: (url: URL, isGroupContainer: Bool)? = {
        let fm = FileManager.default
        return resolveContainerRoot(
            hasMatchingTeam: hasMatchingTeamIdentifier(teamId),
            groupContainerURL: { fm.containerURL(forSecurityApplicationGroupIdentifier: group) },
            appSupportURL: { fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first },
            isWritable: isWritableDirectory,
            bundleId: bundleId,
            prefix: prefix
        )
    }()

    public static var containerRootURL: URL? {
        return resolvedContainerRoot?.url
    }

    public static var containerURL: URL? {
        guard let root = resolvedContainerRoot?.url else {
            return nil
        }
        let containerUrl = root.appendingPathComponent(prefix)
        try? FileManager.default.createDirectory(at: containerUrl, withIntermediateDirectories: true, attributes: nil)
        return containerUrl
    }
    
    public static func migrate() {
        if isolatedTestProfile != nil {
            return
        }
        if let containerURL = containerURL, let legacy = legacyContainerURL, let sequence = FileManager.default.enumerator(atPath: legacy.path) {
            let contents = try? FileManager.default.contentsOfDirectory(at: containerURL, includingPropertiesForKeys: nil, options: [])
            if let contents = contents, !contents.isEmpty {
                return
            }
            for value in sequence {
                if let value = value as? String {
                    if !prefixList.contains(value) && !value.hasPrefix("debug-") && !value.hasPrefix(TauLocalSecretStore.directoryName) {
                        try? FileManager.default.moveItem(at: legacy.appendingPathComponent(value), to: containerURL.appendingPathComponent(value))
                    }
                }
            }
        }
    }
    
    public static var legacyContainerURL: URL? {
        guard let resolved = resolvedContainerRoot, resolved.isGroupContainer else {
            return nil
        }
        return resolved.url
    }
    
    public static var group: String {
        return teamId + "." + bundleId
    }
    
    public static var appData: Data {
        let apiData = evaluateApiData() ?? ""
        let dict:[String: String] = ["bundleId": bundleId, "data": apiData]
        return try! JSONSerialization.data(withJSONObject: dict, options: [])
    }
    public static var language: String {
        return "macos"
    }
    
    public static var isolatedTestProfile: String? {
        guard Configuration.value(for: .source) == "DEBUG", let value = ProcessInfo.processInfo.environment["TG_ISOLATED_PROFILE"], !value.isEmpty, value.count <= 32 else {
            return nil
        }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789-")
        guard value.unicodeScalars.allSatisfy({ allowed.contains($0) }) else {
            return nil
        }
        return value
    }

    public static var keychainScope: String? {
        let prefix = ApiEnvironment.prefix
        return prefix == "debug" || prefix.hasPrefix("debug-") ? prefix : nil
    }

    public static var prefixList:[String] {
        return ["debug", "stable", "appstore", "beta"]
    }
    
    public static var prefix: String {
        var prefix: String = ""
        switch Configuration.value(for: .source) {
        case "DEBUG":
            if let profile = isolatedTestProfile {
                prefix = "debug-" + profile
            } else {
                prefix = "debug"
            }
        case "STABLE":
            prefix = "stable"
        case "APP_STORE":
            prefix = "appstore"
        default:
            prefix = "beta"
        }
        return prefix
    }
    
    public static var version: String {
        var suffix: String = ""
        
        suffix = Configuration.value(for: .source) ?? "DEBUG"
        let shortVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] ?? ""
        return "\(shortVersion) \(suffix)"
    }
    
}

extension TauLocalSecretStore {
    public static let shared: TauLocalSecretStore? = resolve(hasAppleTeamIdentifier: ApiEnvironment.hasAppleTeamIdentifier, containerRoot: ApiEnvironment.containerRootURL)

    static func resolve(hasAppleTeamIdentifier: Bool, containerRoot: URL?) -> TauLocalSecretStore? {
        guard !hasAppleTeamIdentifier, let containerRoot else {
            return nil
        }
        return TauLocalSecretStore(directory: containerRoot.appendingPathComponent(directoryName, isDirectory: true))
    }
}
