import CryptoKit
import Foundation
import Security

enum LocalAgentSelfSigning: Equatable {
    case team(String)
    case certificate(String)
    case adhoc
    case unknown
}

final class LocalAgentPeerTrust {
    static let shared = LocalAgentPeerTrust()
    static let maxEntries = 16
    static let lifetime: TimeInterval = 60

    static func serverRequirement(for signing: LocalAgentSelfSigning, bundleIdentifier: String = DictatorInstall.bundleIdentifier) -> String {
        switch signing {
        case let .team(team):
            return "identifier \"\(bundleIdentifier)\" and anchor apple generic and certificate leaf[subject.OU] = \"\(team)\""
        case let .certificate(sha1):
            return "identifier \"\(bundleIdentifier)\" and certificate leaf = H\"\(sha1)\""
        case .adhoc:
            return "identifier \"\(bundleIdentifier)\""
        case .unknown:
            return "identifier \"\(bundleIdentifier)\" and anchor apple generic and certificate leaf[subject.OU] = \"\(DictatorInstall.teamIdentifier)\""
        }
    }

    static func currentSelfSigning() -> LocalAgentSelfSigning {
        var code: SecCode?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code else {
            return .unknown
        }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode else {
            return .unknown
        }
        var info: CFDictionary?
        guard SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let facts = info as? [String: Any] else {
            return .unknown
        }
        if let team = facts[kSecCodeInfoTeamIdentifier as String] as? String, !team.isEmpty {
            return .team(team)
        }
        if let certificates = facts[kSecCodeInfoCertificates as String] as? [SecCertificate],
           let leaf = certificates.first {
            guard #available(macOS 10.15, *) else {
                return .unknown
            }
            let bytes = SecCertificateCopyData(leaf) as Data
            let sha1 = Insecure.SHA1.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
            return .certificate(sha1)
        }
        return .adhoc
    }

    static func defaultServerRequirement() -> String {
        return serverRequirement(for: currentSelfSigning())
    }

    struct Peer: Hashable {
        let pid: pid_t
        let pidVersion: UInt32
        let requirement: String
    }

    private let lock = NSLock()
    private let now: () -> TimeInterval
    private let check: (Data, SecRequirement) -> Bool
    private var compiled: (text: String, requirement: SecRequirement)?
    private var passed: [Peer: TimeInterval] = [:]
    private var checks = 0

    init(now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }, check: @escaping (Data, SecRequirement) -> Bool = LocalAgentPeerTrust.checkValidity) {
        self.now = now
        self.check = check
    }

    var validityChecks: Int {
        lock.lock()
        defer { lock.unlock() }
        return checks
    }

    func peer(of fd: Int32, satisfies requirement: String) -> Bool {
        var token = audit_token_t()
        var length = socklen_t(MemoryLayout<audit_token_t>.size)
        guard getsockopt(fd, SOL_LOCAL, LOCAL_PEERTOKEN, &token, &length) == 0 else {
            return false
        }
        return satisfies(token: token, requirement: requirement)
    }

    func satisfies(token: audit_token_t, requirement: String) -> Bool {
        let peer = Peer(pid: pid_t(bitPattern: token.val.5), pidVersion: token.val.7, requirement: requirement)
        let started = now()
        lock.lock()
        if peer.pid > 0, let since = passed[peer], started >= since, started - since < LocalAgentPeerTrust.lifetime {
            lock.unlock()
            return true
        }
        let compiledRequirement = compile(requirement)
        lock.unlock()
        guard let compiledRequirement else {
            return false
        }
        let tokenData = withUnsafeBytes(of: token) { Data($0) }
        let valid = check(tokenData, compiledRequirement)
        lock.lock()
        checks += 1
        if valid && peer.pid > 0 {
            if passed[peer] == nil && passed.count >= LocalAgentPeerTrust.maxEntries {
                passed.removeAll()
            }
            passed[peer] = started
        } else {
            passed.removeValue(forKey: peer)
        }
        lock.unlock()
        return valid
    }

    private func compile(_ text: String) -> SecRequirement? {
        if let compiled, compiled.text == text {
            return compiled.requirement
        }
        var requirement: SecRequirement?
        guard SecRequirementCreateWithString(text as CFString, [], &requirement) == errSecSuccess, let requirement else {
            return nil
        }
        compiled = (text, requirement)
        return requirement
    }

    static func checkValidity(_ token: Data, _ requirement: SecRequirement) -> Bool {
        var code: SecCode?
        guard SecCodeCopyGuestWithAttributes(nil, [kSecGuestAttributeAudit: token] as CFDictionary, [], &code) == errSecSuccess, let code else {
            return false
        }
        return SecCodeCheckValidity(code, [], requirement) == errSecSuccess
    }
}
