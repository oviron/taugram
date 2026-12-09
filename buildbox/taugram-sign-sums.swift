import CryptoKit
import Foundation

func fail(_ message: String) -> Never {
    FileHandle.standardError.write((message + "\n").data(using: .utf8)!)
    exit(1)
}

func sha256(_ url: URL) -> String {
    guard let handle = try? FileHandle(forReadingFrom: url) else {
        fail("can't read \(url.path)")
    }
    var hasher = SHA256()
    while true {
        let chunk = handle.readData(ofLength: 4 * 1024 * 1024)
        if chunk.isEmpty {
            break
        }
        hasher.update(data: chunk)
    }
    handle.closeFile()
    return hasher.finalize().map { String(format: "%02x", $0) }.joined()
}

func parse(_ text: String) -> [String: String] {
    var result: [String: String] = [:]
    for line in text.split(separator: "\n") {
        let parts = line.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        guard parts.count == 2, parts[0].count == 64 else {
            continue
        }
        var name = parts[1].trimmingCharacters(in: .whitespaces)
        if name.hasPrefix("*") {
            name.removeFirst()
        }
        if !name.isEmpty, !name.contains("/") {
            result[name] = String(parts[0]).lowercased()
        }
    }
    return result
}

let arguments = Array(CommandLine.arguments.dropFirst())
guard arguments.count >= 2 else {
    fail("usage: taugram-sign-sums.swift <dir> <file>... (TAUGRAM_UPDATE_SIGNING_KEY: base64 Ed25519 private key)")
}
guard let keyText = ProcessInfo.processInfo.environment["TAUGRAM_UPDATE_SIGNING_KEY"],
      let keyData = Data(base64Encoded: keyText.trimmingCharacters(in: .whitespacesAndNewlines)),
      let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: keyData) else {
    fail("TAUGRAM_UPDATE_SIGNING_KEY is missing or invalid")
}
guard let expectedKey = ProcessInfo.processInfo.environment["TAUGRAM_UPDATE_PUBLIC_KEY"], !expectedKey.isEmpty,
      key.publicKey.rawRepresentation.base64EncodedString() == expectedKey else {
    fail("TAUGRAM_UPDATE_SIGNING_KEY does not match the public key built into the app")
}
let directory = URL(fileURLWithPath: arguments[0], isDirectory: true)
var sums: [String: String] = [:]

let previous = directory.appendingPathComponent("previous", isDirectory: true)
let previousSums = previous.appendingPathComponent("SHA256SUMS")
if FileManager.default.fileExists(atPath: previousSums.path) {
    guard let data = try? Data(contentsOf: previousSums),
          let signatureText = try? String(contentsOf: previous.appendingPathComponent("SHA256SUMS.sig"), encoding: .utf8),
          let signature = Data(base64Encoded: signatureText.trimmingCharacters(in: .whitespacesAndNewlines)),
          key.publicKey.isValidSignature(signature, for: data),
          let text = String(data: data, encoding: .utf8) else {
        fail("the release already has a SHA256SUMS that is not signed by this key")
    }
    sums = parse(text)
    print("kept \(sums.count) signed entries from the existing release")
}

for name in arguments.dropFirst() {
    sums[name] = sha256(directory.appendingPathComponent(name))
}

let body = sums.keys.sorted().map { "\(sums[$0]!)  \($0)\n" }.joined()
let bodyData = body.data(using: .utf8)!
guard let signature = try? key.signature(for: bodyData) else {
    fail("signing failed")
}
do {
    try bodyData.write(to: directory.appendingPathComponent("SHA256SUMS"))
    try (signature.base64EncodedString() + "\n").write(to: directory.appendingPathComponent("SHA256SUMS.sig"), atomically: true, encoding: .utf8)
} catch {
    fail("can't write: \(error)")
}
print("public key: \(key.publicKey.rawRepresentation.base64EncodedString())")
print(body, terminator: "")
