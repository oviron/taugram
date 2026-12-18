import Foundation

public struct TauReleaseTag: Comparable, CustomStringConvertible {
    public let version: [Int]
    public let build: Int
    public let revision: Int

    public init(version: [Int], build: Int, revision: Int) {
        self.version = version
        self.build = build
        self.revision = revision
    }

    public init?(_ string: String) {
        var text = string.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("v") || text.hasPrefix("V") {
            text.removeFirst()
        }
        let parts = text.split(separator: "-", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 2 || parts.count == 3 else {
            return nil
        }
        let versionParts = parts[0].split(separator: ".", omittingEmptySubsequences: false)
        guard !versionParts.isEmpty, versionParts.count <= 4 else {
            return nil
        }
        var version: [Int] = []
        for part in versionParts {
            guard let value = TauReleaseTag.number(String(part)) else {
                return nil
            }
            version.append(value)
        }
        guard let build = TauReleaseTag.number(parts[1]) else {
            return nil
        }
        var revision = 0
        if parts.count == 3 {
            let suffix = parts[2]
            guard suffix.hasPrefix("r"), let value = TauReleaseTag.number(String(suffix.dropFirst())) else {
                return nil
            }
            revision = value
        }
        self.init(version: version, build: build, revision: revision)
    }

    private static func number(_ string: String) -> Int? {
        guard !string.isEmpty, string.count <= 9, string.allSatisfy({ $0 >= "0" && $0 <= "9" }) else {
            return nil
        }
        return Int(string)
    }

    public func matchesBundle(of other: TauReleaseTag) -> Bool {
        return TauReleaseTag(version: version, build: build, revision: 0) == TauReleaseTag(version: other.version, build: other.build, revision: 0)
    }

    public var versionString: String {
        return version.map(String.init).joined(separator: ".")
    }

    public var description: String {
        let base = "v\(versionString)-\(build)"
        return revision > 0 ? "\(base)-r\(revision)" : base
    }

    public static func == (lhs: TauReleaseTag, rhs: TauReleaseTag) -> Bool {
        return compare(lhs, rhs) == 0
    }

    public static func < (lhs: TauReleaseTag, rhs: TauReleaseTag) -> Bool {
        return compare(lhs, rhs) < 0
    }

    private static func compare(_ lhs: TauReleaseTag, _ rhs: TauReleaseTag) -> Int {
        let count = max(lhs.version.count, rhs.version.count)
        for i in 0 ..< count {
            let l = i < lhs.version.count ? lhs.version[i] : 0
            let r = i < rhs.version.count ? rhs.version[i] : 0
            if l != r {
                return l < r ? -1 : 1
            }
        }
        if lhs.build != rhs.build {
            return lhs.build < rhs.build ? -1 : 1
        }
        if lhs.revision != rhs.revision {
            return lhs.revision < rhs.revision ? -1 : 1
        }
        return 0
    }
}

public struct TauCurrentBuild {
    public let tag: TauReleaseTag
    public let isRelease: Bool

    public init(tag: TauReleaseTag, isRelease: Bool) {
        self.tag = tag
        self.isRelease = isRelease
    }

    public init?(info: [String: Any]) {
        guard let short = info["CFBundleShortVersionString"] as? String,
              let build = info["CFBundleVersion"] as? String,
              let bundleTag = TauReleaseTag("v\(short)-\(build)") else {
            return nil
        }
        if let value = info[Configuration.releaseTag.rawValue] as? String, let tag = TauReleaseTag(value), tag.matchesBundle(of: bundleTag) {
            self.init(tag: tag, isRelease: true)
        } else {
            self.init(tag: bundleTag, isRelease: false)
        }
    }
}

public struct TauUpdateConfig: Equatable {
    public let repository: String?
    public let publicKey: Data?
    public let publicKeyInvalid: Bool
    public let variant: String
    public let variantInvalid: Bool

    public static let current = TauUpdateConfig(info: Bundle.main.infoDictionary ?? [:])

    public init(info: [String: Any]) {
        let variant = (info[Configuration.buildVariant.rawValue] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if variant.isEmpty || TauReleaseAssets.isValidVariant(variant) {
            self.variant = variant
            self.variantInvalid = false
        } else {
            self.variant = ""
            self.variantInvalid = true
        }
        let repository = (info[Configuration.updateRepository.rawValue] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.repository = TauUpdateConfig.isValidRepository(repository) ? repository : nil
        let key = (info[Configuration.updatePublicKey.rawValue] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if key.isEmpty {
            self.publicKey = nil
            self.publicKeyInvalid = false
        } else if let data = Data(base64Encoded: key), data.count == 32 {
            self.publicKey = data
            self.publicKeyInvalid = false
        } else {
            self.publicKey = nil
            self.publicKeyInvalid = true
        }
    }

    public var isEnabled: Bool {
        return repository != nil
    }

    public var canInstall: Bool {
        return repository != nil && publicKey != nil && !variantInvalid
    }

    public var owner: String? {
        return repository.flatMap { $0.split(separator: "/").first.map(String.init) }
    }

    public var name: String? {
        return repository.flatMap { $0.split(separator: "/").last.map(String.init) }
    }

    public static func isValidRepository(_ value: String) -> Bool {
        let parts = value.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2 else {
            return false
        }
        let owner = parts[0]
        let name = parts[1]
        func ascii(_ c: Character) -> Bool {
            return (c >= "a" && c <= "z") || (c >= "A" && c <= "Z") || (c >= "0" && c <= "9")
        }
        guard (1 ... 39).contains(owner.count), owner.allSatisfy({ ascii($0) || $0 == "-" }), owner.first != "-", owner.last != "-" else {
            return false
        }
        guard (1 ... 100).contains(name.count), name.allSatisfy({ ascii($0) || $0 == "-" || $0 == "_" || $0 == "." }), name != ".", name != ".." else {
            return false
        }
        return true
    }

    public var latestReleaseURL: URL? {
        guard let repository = repository else {
            return nil
        }
        return URL(string: "https://github.com/\(repository)/releases/latest")
    }

    public func releasePage(tag: String) -> URL? {
        guard let repository = repository, TauReleaseTag(tag) != nil, TauReleaseAssets.isSafeName(tag) else {
            return nil
        }
        return URL(string: "https://github.com/\(repository)/releases/tag/\(tag)")
    }

    public func assetURL(tag: String, name: String) -> URL? {
        guard let repository = repository, TauReleaseTag(tag) != nil, TauReleaseAssets.isSafeName(tag), TauReleaseAssets.isSafeName(name) else {
            return nil
        }
        return URL(string: "https://github.com/\(repository)/releases/download/\(tag)/\(name)")
    }

    public func tag(fromLatestRedirect url: URL?) -> String? {
        guard let url = url, let owner = owner, let repo = name,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: true),
              components.scheme == "https", components.host?.lowercased() == "github.com",
              components.port == nil, components.user == nil, components.password == nil,
              components.query == nil, components.fragment == nil else {
            return nil
        }
        let path = url.pathComponents
        guard path.count == 6, path[0] == "/", path[1].lowercased() == owner.lowercased(), path[2].lowercased() == repo.lowercased(),
              path[3] == "releases", path[4] == "tag" else {
            return nil
        }
        let tag = path[5]
        guard tag.count <= 64, TauReleaseAssets.isSafeName(tag), TauReleaseTag(tag) != nil else {
            return nil
        }
        return tag
    }
}

public enum TauUpdateRedirect {
    public static let checkHosts: Set<String> = ["github.com"]
    public static let downloadHosts: Set<String> = ["github.com", "objects.githubusercontent.com", "release-assets.githubusercontent.com"]

    public static func allows(_ url: URL?, hosts: Set<String>) -> Bool {
        guard let url = url, url.scheme == "https", let host = url.host?.lowercased() else {
            return false
        }
        return hosts.contains(host)
    }
}

public enum TauUpdateEligibility: Equatable {
    public enum Reason: Equatable {
        case localBuild
        case location(TauInstallLocation)
        case untrusted
        case unsupportedSystem
    }

    case off
    case checkOnly(Reason)
    case install

    public static func isActive(appStore: Bool, sparkle: Bool, config: TauUpdateConfig) -> Bool {
        return !appStore && !sparkle && config.isEnabled
    }

    public static func evaluate(appStore: Bool, sparkle: Bool, config: TauUpdateConfig, isRelease: Bool, location: TauInstallLocation, systemSupported: Bool = true) -> TauUpdateEligibility {
        guard isActive(appStore: appStore, sparkle: sparkle, config: config) else {
            return .off
        }
        guard systemSupported else {
            return .checkOnly(.unsupportedSystem)
        }
        guard isRelease else {
            return .checkOnly(.localBuild)
        }
        guard location == .ok else {
            return .checkOnly(.location(location))
        }
        guard config.canInstall else {
            return .checkOnly(.untrusted)
        }
        return .install
    }
}

public enum TauReleaseAssets {
    public static let sumsName = "SHA256SUMS"
    public static let signatureName = "SHA256SUMS.sig"

    public static func isSafeName(_ name: String) -> Bool {
        guard !name.isEmpty, name.count <= 255, name != ".", name != "..", !name.hasPrefix(".") else {
            return false
        }
        return name.unicodeScalars.allSatisfy { c in
            (c >= "a" && c <= "z") || (c >= "A" && c <= "Z") || (c >= "0" && c <= "9") || c == "." || c == "_" || c == "-" || c == "+"
        }
    }

    public static func parseSHA256Sums(_ text: String) -> [String: String]? {
        var result: [String: String] = [:]
        for rawLine in text.split(whereSeparator: { $0 == "\n" || $0 == "\r" || $0 == "\r\n" }) {
            let line = String(rawLine)
            guard line.count > 66 else {
                continue
            }
            let hash = String(line.prefix(64)).lowercased()
            guard hash.allSatisfy({ ($0 >= "0" && $0 <= "9") || ($0 >= "a" && $0 <= "f") }) else {
                continue
            }
            var rest = line.dropFirst(64)
            guard rest.first == " " else {
                continue
            }
            rest = rest.dropFirst()
            if rest.first == " " || rest.first == "*" {
                rest = rest.dropFirst()
            }
            let name = String(rest)
            guard isSafeName(name) else {
                continue
            }
            if result[name] != nil {
                return nil
            }
            result[name] = hash
        }
        return result
    }

    private static let universalSuffixes = ["-arm64-x86_64.zip", "-universal.zip"]
    private static let archSuffixes = ["-arm64.zip", "-x86_64.zip"]
    private static let archTokens = ["arm64-x86_64", "universal", "arm64", "x86_64"]

    public static func isValidVariant(_ value: String) -> Bool {
        guard (1 ... 32).contains(value.count), value.first != "-", value.last != "-" else {
            return false
        }
        let parts = value.split(separator: "-", omittingEmptySubsequences: false)
        guard !parts.contains(where: { $0.isEmpty || $0 == "arm64" || $0 == "universal" }) else {
            return false
        }
        return value.unicodeScalars.allSatisfy { c in
            (c >= "a" && c <= "z") || (c >= "0" && c <= "9") || c == "-"
        }
    }

    public static func variant(ofZip name: String) -> String? {
        guard name.hasSuffix(".zip") else {
            return nil
        }
        let base = String(name.dropLast(4))
        for token in archTokens {
            if base.hasSuffix("-\(token)") {
                return ""
            }
            if let range = base.range(of: "-\(token)-", options: .backwards) {
                let rest = String(base[range.upperBound...])
                if isValidVariant(rest) {
                    return rest
                }
            }
        }
        return nil
    }

    public static func zipName(base: String, variant: String) -> String {
        return variant.isEmpty ? "\(base).zip" : "\(base)-\(variant).zip"
    }

    public static func selectZip(names: [String], arch: String, variant: String = "") -> String? {
        let zips = Array(Set(names.filter { $0.hasSuffix(".zip") && !$0.hasPrefix(".") })).sorted()
        if variant.isEmpty {
            return selectStandardZip(zips.filter { (self.variant(ofZip: $0) ?? "") == "" }, arch: arch, allowPlain: true)
        }
        guard isValidVariant(variant) else {
            return nil
        }
        let suffix = "-\(variant).zip"
        var standardized: [String: String] = [:]
        for name in zips where self.variant(ofZip: name) == variant && name.hasSuffix(suffix) {
            standardized[String(name.dropLast(suffix.count)) + ".zip"] = name
        }
        return selectStandardZip(Array(standardized.keys).sorted(), arch: arch, allowPlain: false).flatMap { standardized[$0] }
    }

    private static func selectStandardZip(_ zips: [String], arch: String, allowPlain: Bool) -> String? {
        let exact = zips.filter { $0.hasSuffix("-\(arch).zip") && !universalSuffixes.contains(where: $0.hasSuffix) }
        if exact.count == 1 {
            return exact[0]
        } else if exact.count > 1 {
            return nil
        }
        let universal = zips.filter { name in universalSuffixes.contains(where: name.hasSuffix) }
        if universal.count == 1 {
            return universal[0]
        } else if universal.count > 1 {
            return nil
        }
        guard allowPlain else {
            return nil
        }
        let plain = zips.filter { name in !archSuffixes.contains(where: name.hasSuffix) }
        return plain.count == 1 ? plain[0] : nil
    }

    public static var currentArch: String {
        #if arch(arm64)
        return "arm64"
        #else
        return "x86_64"
        #endif
    }
}

public struct TauFolderInfo: Equatable {
    public let owner: Int
    public let group: Int
    public let permissions: Int
    public let acl: String

    public init(owner: Int, group: Int, permissions: Int, acl: String) {
        self.owner = owner
        self.group = group
        self.permissions = permissions
        self.acl = acl
    }
}

public enum TauInstallLocation: Equatable {
    case ok
    case notBundle
    case diskImage
    case translocated
    case notWritable
    case sharedFolder

    public static let adminGroup = 80
    public static let wheelGroup = 0

    public static func check(appPath: String, canonicalPath: String?, user: Int, isWritable: (String) -> Bool, ownershipEnforced: (String) -> Bool, folder: (String) -> TauFolderInfo?) -> TauInstallLocation {
        guard appPath.hasSuffix(".app"), appPath.hasPrefix("/") else {
            return .notBundle
        }
        if appPath.hasPrefix("/Volumes/") {
            return .diskImage
        }
        if appPath.contains("/AppTranslocation/") {
            return .translocated
        }
        let parent = (appPath as NSString).deletingLastPathComponent
        guard !parent.isEmpty, parent != "/", isWritable(parent) else {
            return .notWritable
        }
        guard let canonicalPath = canonicalPath, canonicalPath == appPath, ownershipEnforced(parent), isTrustedChain(parent, user: user, folder: folder) else {
            return .sharedFolder
        }
        return .ok
    }

    public static func isOwnershipEnforced(mountFlags: UInt32) -> Bool {
        return mountFlags & UInt32(MNT_IGNORE_OWNERSHIP) == 0
    }

    public static func ancestors(of path: String) -> [String] {
        var result: [String] = []
        var current = path
        while true {
            result.append(current)
            if current == "/" || current.isEmpty {
                break
            }
            current = (current as NSString).deletingLastPathComponent
        }
        return result
    }

    public static func isTrustedChain(_ path: String, user: Int, folder: (String) -> TauFolderInfo?) -> Bool {
        for directory in ancestors(of: path) {
            guard let info = folder(directory), isTrustedFolder(info, user: user) else {
                return false
            }
        }
        return true
    }

    public static func isTrustedFolder(_ info: TauFolderInfo, user: Int) -> Bool {
        guard info.owner == user || info.owner == 0 else {
            return false
        }
        guard info.permissions & 0o002 == 0 else {
            return false
        }
        if info.permissions & 0o020 != 0, info.group != adminGroup, info.group != wheelGroup {
            return false
        }
        guard let entries = aclEntries(info.acl) else {
            return false
        }
        return !entries.contains(where: { $0.allow })
    }

    public static func isPrivateStage(_ info: TauFolderInfo, user: Int) -> Bool {
        guard info.owner == user, info.permissions & 0o7777 == 0o700, let entries = aclEntries(info.acl) else {
            return false
        }
        return entries.isEmpty
    }

    public struct AclEntry: Equatable {
        public let allow: Bool
        public let rights: [String]
    }

    public static func aclEntries(_ listing: String) -> [AclEntry]? {
        let lines = listing.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
        guard let header = lines.first, header.hasPrefix("d"), lines.count <= 129 else {
            return nil
        }
        var result: [AclEntry] = []
        for (index, rawLine) in lines.dropFirst().enumerated() {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard line.hasPrefix("\(index): ") else {
                return nil
            }
            let words = line.dropFirst("\(index): ".count).split(whereSeparator: { $0 == " " || $0 == "," }).map(String.init)
            guard words.count >= 3 else {
                return nil
            }
            switch words[1] {
            case "allow":
                result.append(AclEntry(allow: true, rights: Array(words[2...])))
            case "deny":
                result.append(AclEntry(allow: false, rights: Array(words[2...])))
            default:
                return nil
            }
        }
        return result
    }
}

public struct TauExtractedTree: Equatable {
    public var files: Int
    public var bytes: Int64

    public init(files: Int, bytes: Int64) {
        self.files = files
        self.bytes = bytes
    }

    public static let maxFiles = 50_000
    public static let maxBytes: Int64 = 2 * 1024 * 1024 * 1024

    public var isWithinLimits: Bool {
        return files <= TauExtractedTree.maxFiles && bytes <= TauExtractedTree.maxBytes
    }
}

public enum TauQuarantine {
    public static let attribute = "com.apple.quarantine"

    public static func strip(_ root: URL) -> Bool {
        guard clear(root.path) else {
            return false
        }
        var failed = false
        guard let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isSymbolicLinkKey], options: [], errorHandler: { _, _ in
            failed = true
            return false
        }) else {
            return false
        }
        for case let url as URL in enumerator {
            if (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == true {
                _ = clear(url.path)
                continue
            }
            guard clear(url.path) else {
                return false
            }
        }
        return !failed
    }

    public static func isQuarantined(_ path: String) -> Bool {
        return getxattr(path, attribute, nil, 0, 0, XATTR_NOFOLLOW) >= 0 || errno != ENOATTR
    }

    private static func clear(_ path: String) -> Bool {
        return removexattr(path, attribute, XATTR_NOFOLLOW) == 0 || errno == ENOATTR
    }
}

public struct TauFileIdentity: Equatable {
    public let device: Int
    public let inode: Int

    public init(device: Int, inode: Int) {
        self.device = device
        self.inode = inode
    }

    public func isSameFile(asStored stored: TauFileIdentity) -> Bool {
        return inode == stored.inode
    }

    public init?(path: String) {
        var info = stat()
        guard lstat(path, &info) == 0 else {
            return nil
        }
        self.init(directory: info)
    }

    public init?(descriptor: Int32) {
        var info = stat()
        guard fstat(descriptor, &info) == 0 else {
            return nil
        }
        self.init(directory: info)
    }

    public init?(descriptor: Int32, name: String) {
        var info = stat()
        guard fstatat(descriptor, name, &info, AT_SYMLINK_NOFOLLOW) == 0 else {
            return nil
        }
        self.init(directory: info)
    }

    private init?(directory info: stat) {
        guard Int(info.st_mode) & Int(S_IFMT) == Int(S_IFDIR) else {
            return nil
        }
        self.init(device: Int(info.st_dev), inode: Int(info.st_ino))
    }
}

public final class TauStage {
    public let path: String
    public let identity: TauFileIdentity
    private var descriptor: Int32

    private init(path: String, identity: TauFileIdentity, descriptor: Int32) {
        self.path = path
        self.identity = identity
        self.descriptor = descriptor
    }

    deinit {
        close()
    }

    public static func create(in parent: String, suffix: String) -> TauStage? {
        let path = (parent as NSString).appendingPathComponent(TauSwap.stagePrefix + suffix)
        guard TauSwap.isStageName((path as NSString).lastPathComponent), mkdir(path, 0o700) == 0 else {
            return nil
        }
        let fd = open(path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
        guard fd >= 0 else {
            rmdir(path)
            return nil
        }
        guard let identity = TauFileIdentity(descriptor: fd), TauFileIdentity(path: path) == identity else {
            Darwin.close(fd)
            return nil
        }
        return TauStage(path: path, identity: identity, descriptor: fd)
    }

    public var isIntact: Bool {
        guard descriptor >= 0 else {
            return false
        }
        return TauFileIdentity(descriptor: descriptor) == identity && TauFileIdentity(path: path) == identity
    }

    public func identity(of name: String) -> TauFileIdentity? {
        guard descriptor >= 0, TauSwap.isBundleName(name) || name == TauSwap.oldName else {
            return nil
        }
        return TauFileIdentity(descriptor: descriptor, name: name)
    }

    public func commit(name: String, candidate: TauFileIdentity, destination: String, expected: TauFileIdentity) -> Bool {
        guard descriptor >= 0, TauSwap.isBundleName(name), TauFileIdentity(descriptor: descriptor) == identity,
              identity(of: name) == candidate, identity(of: TauSwap.oldName) == nil,
              let current = TauFileIdentity(path: destination), current == expected else {
            return false
        }
        guard renameatx_np(descriptor, name, AT_FDCWD, destination, UInt32(RENAME_SWAP)) == 0 else {
            return false
        }
        _ = renameat(descriptor, name, descriptor, TauSwap.oldName)
        return true
    }

    public func close() {
        if descriptor >= 0 {
            Darwin.close(descriptor)
            descriptor = -1
        }
    }
}

public enum TauSwap {
    public static let stagePrefix = ".Taugram-update-"
    public static let oldName = "old.app"
    public static let waitSeconds = 120
    public static let relaunchDelay = 4

    public static func isStageName(_ name: String) -> Bool {
        return name.hasPrefix(stagePrefix) && name.count > stagePrefix.count && !name.contains("/")
    }

    public static func isBundleName(_ name: String) -> Bool {
        return name.hasSuffix(".app") && name.count > 4 && !name.contains("/") && !name.hasPrefix(".") && !name.hasPrefix("-") && name != oldName && isPlainPath(name)
    }

    public static func isPlainPath(_ path: String) -> Bool {
        return !path.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) || CharacterSet.newlines.contains($0) }
    }

    public enum Phase: String {
        case staged
        case exchanging
    }

    public struct Marker: Equatable {
        public let stage: String
        public let destination: String
        public let candidate: TauFileIdentity
        public let phase: Phase
        public let exchangedAfter: Int

        public init(stage: String, destination: String, candidate: TauFileIdentity, phase: Phase, exchangedAfter: Int = 0) {
            self.stage = stage
            self.destination = destination
            self.candidate = candidate
            self.phase = phase
            self.exchangedAfter = exchangedAfter
        }

        public init?(_ text: String) {
            let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
            guard lines.count == 6 || (lines.count == 7 && lines[6].isEmpty), lines[0].hasPrefix("/"), lines[1].hasPrefix("/"),
                  let device = Int(lines[2]), let inode = Int(lines[3]), let phase = Phase(rawValue: lines[4]), let exchangedAfter = Int(lines[5]) else {
                return nil
            }
            self.init(stage: lines[0], destination: lines[1], candidate: TauFileIdentity(device: device, inode: inode), phase: phase, exchangedAfter: exchangedAfter)
        }

        public var text: String? {
            guard TauSwap.isPlainPath(stage), TauSwap.isPlainPath(destination) else {
                return nil
            }
            return "\(stage)\n\(destination)\n\(candidate.device)\n\(candidate.inode)\n\(phase.rawValue)\n\(exchangedAfter)\n"
        }

        public static func exchangeTime(now: Date) -> Int {
            return Int(now.timeIntervalSince1970.rounded(.down)) + 2
        }
    }

    public enum Cleanup: Equatable {
        case keep
        case removeStage
        case ignore
    }

    public static func cleanup(marker: Marker, runningPath: String, runningIdentity: TauFileIdentity?, runningStart: Int?) -> Cleanup {
        guard marker.destination == runningPath else {
            return .ignore
        }
        if let runningIdentity = runningIdentity, runningIdentity.isSameFile(asStored: marker.candidate), marker.phase == .exchanging, let runningStart = runningStart, runningStart >= marker.exchangedAfter {
            return .removeStage
        }
        return marker.phase == .staged ? .removeStage : .keep
    }

    public enum StaleMarker: Equatable {
        case removeMarker
        case removeStage(String)
    }

    public static func isGeneratedStageName(_ name: String) -> Bool {
        let suffix = name.dropFirst(stagePrefix.count)
        return name.hasPrefix(stagePrefix) && suffix.count == 12 && suffix.unicodeScalars.allSatisfy { c in
            (c >= "0" && c <= "9") || (c >= "A" && c <= "F")
        }
    }

    public static func staleMarker(_ text: String?, destination: String, user: Int, inspect: (String) -> (info: TauFolderInfo, entries: [String])?) -> StaleMarker {
        guard let text = text, let marker = Marker(text), marker.destination == destination else {
            return .removeMarker
        }
        let name = (marker.stage as NSString).lastPathComponent
        let parent = (destination as NSString).deletingLastPathComponent
        guard isGeneratedStageName(name), marker.stage == (parent as NSString).appendingPathComponent(name),
              let found = inspect(marker.stage), TauInstallLocation.isPrivateStage(found.info, user: user),
              found.entries.count <= 1, found.entries.allSatisfy({ $0 == oldName || isBundleName($0) }) else {
            return .removeMarker
        }
        return .removeStage(marker.stage)
    }

    public static func elapsedSeconds(_ text: String) -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var days = 0
        var clock = Substring(trimmed)
        if let dash = trimmed.firstIndex(of: "-") {
            guard let value = Int(trimmed[..<dash]), value >= 0 else {
                return nil
            }
            days = value
            clock = trimmed[trimmed.index(after: dash)...]
        }
        let parts = clock.split(separator: ":", omittingEmptySubsequences: false)
        guard (2...3).contains(parts.count) else {
            return nil
        }
        var total = 0
        for (index, part) in parts.enumerated() {
            guard (1...2).contains(part.count), part.allSatisfy({ $0.isASCII && $0.isNumber }), let value = Int(part), index == 0 || value < 60 else {
                return nil
            }
            total = total * 60 + value
        }
        return days * 86400 + total
    }

    public static func arguments(pid: Int32, app: String, open: String = "/usr/bin/open", wait: Int = waitSeconds, delay: Int = relaunchDelay) -> [String] {
        return ["-c", script, "sh", String(pid), app, open, String(wait * 5), String(delay)]
    }

    public static let script = """
    n=0
    while kill -0 "$1" 2>/dev/null; do
      n=$((n + 1))
      [ "$n" -le "$4" ] || exit 2
      sleep 0.2
    done
    sleep "$5"
    [ -d "$2" ] || exit 1
    exec "$3" "$2"

    """
}

public struct TauSigningIdentity: Equatable {
    public let sha1: String
    public let name: String

    public init(sha1: String, name: String) {
        self.sha1 = sha1
        self.name = name
    }
}

public enum TauRunningSigner: Equatable {
    case unknown
    case adHoc
    case team(String)
    case certificate(String)
}

public enum TauResignDecision: Equatable {
    case keep
    case resign(String)
    case skip
}

public enum TauResign {
    public static let nestedExtensions: Set<String> = ["framework", "dylib", "xpc", "appex", "app"]
    public static let nestedExecutables: Set<String> = ["Autoupdate"]

    public static func isSHA1(_ value: String) -> Bool {
        return value.count == 40 && value.unicodeScalars.allSatisfy { c in
            (c >= "0" && c <= "9") || (c >= "A" && c <= "F")
        }
    }

    public static func parseIdentities(_ output: String) -> [TauSigningIdentity] {
        var result: [TauSigningIdentity] = []
        for rawLine in output.split(whereSeparator: { $0 == "\n" || $0 == "\r" }) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard let close = line.firstIndex(of: ")"), line[line.startIndex ..< close].allSatisfy({ $0 >= "0" && $0 <= "9" }), line.startIndex != close else {
                continue
            }
            let rest = line[line.index(after: close)...].trimmingCharacters(in: .whitespaces)
            let hash = String(rest.prefix(40)).uppercased()
            guard isSHA1(hash) else {
                continue
            }
            let tail = rest.dropFirst(40).trimmingCharacters(in: .whitespaces)
            guard tail.first == "\"", let end = tail.dropFirst().firstIndex(of: "\"") else {
                continue
            }
            let name = String(tail[tail.index(after: tail.startIndex) ..< end])
            let identity = TauSigningIdentity(sha1: hash, name: name)
            if !result.contains(identity) {
                result.append(identity)
            }
        }
        return result
    }

    public static func needsIdentities(running: TauRunningSigner, candidateMatchesRunning: Bool) -> Bool {
        if case .certificate = running {
            return !candidateMatchesRunning
        }
        return false
    }

    public static func decide(running: TauRunningSigner, candidateMatchesRunning: Bool, identities: [TauSigningIdentity]) -> TauResignDecision {
        guard case let .certificate(sha1) = running else {
            return .keep
        }
        if candidateMatchesRunning {
            return .keep
        }
        let wanted = sha1.uppercased()
        guard isSHA1(wanted), identities.contains(where: { $0.sha1 == wanted }) else {
            return .skip
        }
        return .resign(wanted)
    }

    public static func isNestedCode(_ relativePath: String) -> Bool {
        let components = relativePath.split(separator: "/").map(String.init)
        guard let last = components.last, !last.isEmpty, !components.contains(".."), !components.contains(".") else {
            return false
        }
        if nestedExecutables.contains(last) {
            return true
        }
        guard let dot = last.lastIndex(of: "."), dot != last.startIndex else {
            return false
        }
        return nestedExtensions.contains(String(last[last.index(after: dot)...]))
    }

    public static func signingOrder(_ relativePaths: [String]) -> [String] {
        let nested = Array(Set(relativePaths.filter(isNestedCode)))
        return nested.sorted { lhs, rhs in
            let l = lhs.split(separator: "/").count
            let r = rhs.split(separator: "/").count
            return l != r ? l > r : lhs < rhs
        }
    }

    public static func codesignArguments(identity: String, path: String) -> [String] {
        return ["--force", "--sign", identity, "--timestamp=none", "--preserve-metadata=identifier,entitlements,flags,runtime", path]
    }
}
