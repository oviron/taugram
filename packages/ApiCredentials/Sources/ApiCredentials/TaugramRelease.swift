import Foundation

public struct TaugramReleaseTag: Comparable, CustomStringConvertible {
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
            guard let value = TaugramReleaseTag.number(String(part)) else {
                return nil
            }
            version.append(value)
        }
        guard let build = TaugramReleaseTag.number(parts[1]) else {
            return nil
        }
        var revision = 0
        if parts.count == 3 {
            let suffix = parts[2]
            guard suffix.hasPrefix("r"), let value = TaugramReleaseTag.number(String(suffix.dropFirst())) else {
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

    public func matchesBundle(of other: TaugramReleaseTag) -> Bool {
        return TaugramReleaseTag(version: version, build: build, revision: 0) == TaugramReleaseTag(version: other.version, build: other.build, revision: 0)
    }

    public var versionString: String {
        return version.map(String.init).joined(separator: ".")
    }

    public var description: String {
        let base = "v\(versionString)-\(build)"
        return revision > 0 ? "\(base)-r\(revision)" : base
    }

    public static func == (lhs: TaugramReleaseTag, rhs: TaugramReleaseTag) -> Bool {
        return compare(lhs, rhs) == 0
    }

    public static func < (lhs: TaugramReleaseTag, rhs: TaugramReleaseTag) -> Bool {
        return compare(lhs, rhs) < 0
    }

    private static func compare(_ lhs: TaugramReleaseTag, _ rhs: TaugramReleaseTag) -> Int {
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

public struct TaugramCurrentBuild {
    public static let infoKey = "TaugramReleaseTag"

    public let tag: TaugramReleaseTag
    public let isRelease: Bool

    public init(tag: TaugramReleaseTag, isRelease: Bool) {
        self.tag = tag
        self.isRelease = isRelease
    }

    public init?(info: [String: Any]) {
        let short = info["CFBundleShortVersionString"] as? String
        let build = info["CFBundleVersion"] as? String
        guard let short = short, let build = build, let bundleTag = TaugramReleaseTag("v\(short)-\(build)") else {
            return nil
        }
        if let value = info[TaugramCurrentBuild.infoKey] as? String, let tag = TaugramReleaseTag(value), tag.matchesBundle(of: bundleTag) {
            self.init(tag: tag, isRelease: true)
        } else {
            self.init(tag: bundleTag, isRelease: false)
        }
    }
}

public enum TaugramReleaseAssets {
    public static let sumsName = "SHA256SUMS"
    public static let signatureName = "SHA256SUMS.sig"
    public static let publicKey = "4aR8GHDObX5D4gQrHCd+0w8qsWkuxlWs/xImpf9iRV8="

    public static func parseSHA256Sums(_ text: String) -> [String: String] {
        var result: [String: String] = [:]
        for rawLine in text.split(whereSeparator: { $0 == "\n" || $0 == "\r" }) {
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
            guard !name.isEmpty, !name.contains("/") else {
                continue
            }
            result[name] = hash
        }
        return result
    }

    public static func selectZip(names: [String], arch: String) -> String? {
        let zips = names.filter { $0.hasPrefix("Taugram-") && $0.hasSuffix(".zip") }
        if let exact = zips.first(where: { $0.hasSuffix("-\(arch).zip") && !$0.hasSuffix("-arm64-x86_64.zip") }) {
            return exact
        }
        if arch == "arm64" || arch == "x86_64" {
            return zips.first(where: { $0.hasSuffix("-arm64-x86_64.zip") })
        }
        return nil
    }

    public static var currentArch: String {
        #if arch(arm64)
        return "arm64"
        #else
        return "x86_64"
        #endif
    }
}

public enum TaugramInstallLocation: Equatable {
    case ok
    case notBundle
    case diskImage
    case translocated
    case notWritable

    public static func check(appPath: String, isWritable: (String) -> Bool) -> TaugramInstallLocation {
        guard appPath.hasSuffix(".app") else {
            return .notBundle
        }
        if appPath.hasPrefix("/Volumes/") {
            return .diskImage
        }
        if appPath.contains("/AppTranslocation/") {
            return .translocated
        }
        let parent = (appPath as NSString).deletingLastPathComponent
        guard !parent.isEmpty, isWritable(parent) else {
            return .notWritable
        }
        return .ok
    }
}

public enum TaugramSwap {
    public static let stagePrefix = ".Taugram-update-"

    public static func leftovers(in names: [String]) -> [String] {
        return names.filter { $0.hasPrefix(stagePrefix) && $0.count > stagePrefix.count }
    }

    public static let script = """
    while kill -0 "$1" 2>/dev/null; do sleep 0.2; done
    case "$3" in */.Taugram-update-*) ;; *) exit 1 ;; esac
    [ -d "$3/Taugram.app" ] && [ ! -e "$3/old.app" ] || exit 1
    mv "$2" "$3/old.app" || exit 1
    if [ ! -e "$2" ] && mv "$3/Taugram.app" "$2"; then
      if /usr/bin/open "$2"; then
        exit 0
      fi
      /bin/rm -rf "$2"
    fi
    [ -e "$2" ] || mv "$3/old.app" "$2"
    /usr/bin/open "$2"
    exit 1

    """
}
