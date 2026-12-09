import Foundation
import CryptoKit
import ApiCredentials

public struct TauUpdateRelease: Equatable {
    public let tag: TaugramReleaseTag
    public let tagName: String
    public let page: URL
    public let assets: [String: URL]
}

public enum TauUpdateError: Error, Equatable {
    case network
    case badResponse
    case noAsset
    case signature
    case checksum
    case unpack(String)
    case codesign(String)
    case version(String)
    case launch
    case location(TaugramInstallLocation)
    case unsupportedSystem
    case busy
}

public enum TauUpdateCheckResult {
    case upToDate
    case available(TauUpdateRelease)
    case failed(TauUpdateError)
}

public struct TauUpdateState: Equatable {
    public var current: String
    public var isRelease: Bool
    public var auto: Bool
    public var checking: Bool
    public var installing: Bool
    public var latest: String?
    public var page: String?
    public var checkedAt: Date?
    public var location: TaugramInstallLocation

    public var canInstall: Bool {
        return isRelease && location == .ok
    }
}

public final class TauUpdater {
    public static let shared = TauUpdater()

    public static let repository = "oviron/taugram"
    public static let interval: TimeInterval = 24 * 60 * 60

    private struct Saved: Codable {
        var auto: Bool?
        var checked: Double?
        var latest: String?
        var page: String?
        var notified: String?
    }

    public var onAutoCheckFound: ((TauUpdateRelease) -> Void)?

    public private(set) var state: TauUpdateState
    private let build: TaugramCurrentBuild?
    private var saved = Saved()
    private var observers: [Int: () -> Void] = [:]
    private var nextObserver = 0
    private var timer: Timer?
    private var started = false
    private let work = DispatchQueue(label: "TauUpdater")
    private let session: URLSession

    private init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 60
        configuration.timeoutIntervalForResource = 30 * 60
        configuration.httpAdditionalHeaders = ["User-Agent": "Taugram-Updater"]
        self.session = URLSession(configuration: configuration)
        let info = Bundle.main.infoDictionary ?? [:]
        self.build = TaugramCurrentBuild(info: info)
        let location = TaugramInstallLocation.check(appPath: Bundle.main.bundleURL.resolvingSymlinksInPath().path, isWritable: { path in
            access(path, W_OK) == 0
        })
        self.state = TauUpdateState(
            current: build?.tag.description ?? "",
            isRelease: build?.isRelease ?? false,
            auto: true,
            checking: false,
            installing: false,
            latest: nil,
            page: nil,
            checkedAt: nil,
            location: location
        )
        self.load()
    }

    private var directory: URL {
        let root = ApiEnvironment.containerURL ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        return root.appendingPathComponent("taugram-update", isDirectory: true)
    }

    private var stateFile: URL {
        return directory.appendingPathComponent("update.json")
    }

    private var downloads: URL {
        return directory.appendingPathComponent("download", isDirectory: true)
    }

    private func load() {
        if let data = try? Data(contentsOf: stateFile), data.count < 64 * 1024, let value = try? JSONDecoder().decode(Saved.self, from: data) {
            saved = value
        }
        state.auto = saved.auto ?? true
        state.checkedAt = saved.checked.map { Date(timeIntervalSince1970: $0) }
        if let latest = saved.latest, let tag = TaugramReleaseTag(latest), let current = build?.tag, current < tag {
            state.latest = latest
            state.page = saved.page
        }
    }

    private func store() {
        let value = saved
        let file = stateFile
        let folder = directory
        work.async {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: nil)
            if let data = try? JSONEncoder().encode(value) {
                try? data.write(to: file, options: .atomic)
            }
        }
    }

    public func addObserver(_ f: @escaping () -> Void) -> Int {
        assert(Thread.isMainThread)
        nextObserver += 1
        observers[nextObserver] = f
        return nextObserver
    }

    public func removeObserver(_ id: Int) {
        assert(Thread.isMainThread)
        observers.removeValue(forKey: id)
    }

    private func changed() {
        for observer in observers.values {
            observer()
        }
    }

    public func start() {
        assert(Thread.isMainThread)
        guard !started, state.isRelease else {
            return
        }
        started = true
        let folder = downloads
        let parent = Bundle.main.bundleURL.resolvingSymlinksInPath().deletingLastPathComponent()
        let marker = directory.appendingPathComponent("pending-stage")
        let currentTag = state.current
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in
            if self?.state.installing == false {
                self?.work.async {
                    let fm = FileManager.default
                    try? fm.removeItem(at: folder)
                    guard let text = try? String(contentsOf: marker, encoding: .utf8) else {
                        return
                    }
                    let lines = text.split(separator: "\n").map(String.init)
                    guard lines.count == 2, lines[0] == currentTag else {
                        return
                    }
                    let stage = URL(fileURLWithPath: lines[1], isDirectory: true)
                    guard stage.deletingLastPathComponent().path == parent.path, TaugramSwap.leftovers(in: [stage.lastPathComponent]).count == 1 else {
                        return
                    }
                    guard !fm.fileExists(atPath: stage.appendingPathComponent("Taugram.app").path) else {
                        return
                    }
                    try? fm.removeItem(at: stage)
                    try? fm.removeItem(at: marker)
                }
            }
            self?.tick()
            let timer = Timer(timeInterval: 60 * 60, repeats: true) { [weak self] _ in
                self?.tick()
            }
            timer.tolerance = 10 * 60
            RunLoop.main.add(timer, forMode: .common)
            self?.timer = timer
        }
    }

    private func tick() {
        guard state.auto, state.isRelease, !state.checking, !state.installing else {
            return
        }
        if let checked = state.checkedAt, Date().timeIntervalSince(checked) < TauUpdater.interval {
            return
        }
        check { [weak self] result in
            guard let self = self, case let .available(release) = result else {
                return
            }
            if self.saved.notified != release.tagName {
                self.saved.notified = release.tagName
                self.store()
                self.onAutoCheckFound?(release)
            }
        }
    }

    public func setAuto(_ value: Bool) {
        assert(Thread.isMainThread)
        state.auto = value
        saved.auto = value
        store()
        changed()
    }

    public func check(_ completion: @escaping (TauUpdateCheckResult) -> Void) {
        assert(Thread.isMainThread)
        guard !state.checking, !state.installing else {
            completion(.failed(.busy))
            return
        }
        guard let url = URL(string: "https://api.github.com/repos/\(TauUpdater.repository)/releases/latest") else {
            completion(.failed(.badResponse))
            return
        }
        state.checking = true
        changed()
        var request = URLRequest(url: url)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        session.dataTask(with: request) { [weak self] data, response, error in
            let result: TauUpdateCheckResult
            if error != nil {
                result = .failed(.network)
            } else if let data = data, (response as? HTTPURLResponse)?.statusCode == 200, data.count < 4 * 1024 * 1024, let release = TauUpdater.parseRelease(data) {
                result = .available(release)
            } else {
                result = .failed(.badResponse)
            }
            DispatchQueue.main.async {
                guard let self = self else {
                    return
                }
                completion(self.finishCheck(result))
            }
        }.resume()
    }

    private func finishCheck(_ result: TauUpdateCheckResult) -> TauUpdateCheckResult {
        state.checking = false
        defer { changed() }
        guard case let .available(release) = result else {
            return result
        }
        let now = Date()
        state.checkedAt = now
        saved.checked = now.timeIntervalSince1970
        guard let current = build?.tag, current < release.tag else {
            state.latest = nil
            state.page = nil
            saved.latest = nil
            saved.page = nil
            store()
            return .upToDate
        }
        state.latest = release.tagName
        state.page = release.page.absoluteString
        saved.latest = release.tagName
        saved.page = release.page.absoluteString
        store()
        return .available(release)
    }

    static func parseRelease(_ data: Data) -> TauUpdateRelease? {
        guard let object = try? JSONSerialization.jsonObject(with: data, options: []) as? [String: Any] else {
            return nil
        }
        if (object["draft"] as? Bool) == true || (object["prerelease"] as? Bool) == true {
            return nil
        }
        guard let tagName = object["tag_name"] as? String, let tag = TaugramReleaseTag(tagName) else {
            return nil
        }
        let pagePrefix = "https://github.com/\(repository)/releases/"
        guard let pageString = object["html_url"] as? String, pageString.hasPrefix(pagePrefix), let page = URL(string: pageString) else {
            return nil
        }
        let downloadPrefix = "https://github.com/\(repository)/releases/download/"
        var assets: [String: URL] = [:]
        for item in (object["assets"] as? [[String: Any]]) ?? [] {
            guard let name = item["name"] as? String, let link = item["browser_download_url"] as? String, link.hasPrefix(downloadPrefix), let url = URL(string: link) else {
                continue
            }
            assets[name] = url
        }
        return TauUpdateRelease(tag: tag, tagName: tagName, page: page, assets: assets)
    }

    public func install(_ release: TauUpdateRelease, completion: @escaping (TauUpdateError?) -> Void) {
        assert(Thread.isMainThread)
        guard !state.installing, !state.checking else {
            completion(.busy)
            return
        }
        guard state.isRelease else {
            completion(.location(.notBundle))
            return
        }
        guard state.location == .ok else {
            completion(.location(state.location))
            return
        }
        guard #available(macOS 10.15, *) else {
            completion(.unsupportedSystem)
            return
        }
        state.installing = true
        changed()
        let app = Bundle.main.bundleURL.resolvingSymlinksInPath()
        let bundleId = Bundle.main.bundleIdentifier
        let folder = downloads
        let marker = directory.appendingPathComponent("pending-stage")
        let session = self.session
        work.async {
            let result = TauUpdateInstaller(session: session, folder: folder, marker: marker, app: app, bundleId: bundleId, release: release).run()
            DispatchQueue.main.async {
                if result != nil {
                    self.state.installing = false
                    self.changed()
                }
                completion(result)
            }
        }
    }
}

@available(macOS 10.15, *)
private struct TauUpdateInstaller {
    let session: URLSession
    let folder: URL
    let marker: URL
    let app: URL
    let bundleId: String?
    let release: TauUpdateRelease

    func run() -> TauUpdateError? {
        let fm = FileManager.default
        try? fm.removeItem(at: folder)
        do {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        } catch {
            return .unpack(error.localizedDescription)
        }
        defer { try? fm.removeItem(at: folder) }

        guard let zipName = TaugramReleaseAssets.selectZip(names: Array(release.assets.keys), arch: TaugramReleaseAssets.currentArch),
              let zipURL = release.assets[zipName],
              let sumsURL = release.assets[TaugramReleaseAssets.sumsName],
              let signatureURL = release.assets[TaugramReleaseAssets.signatureName] else {
            return .noAsset
        }
        guard let sums = fetch(sumsURL, limit: 64 * 1024), let signature = fetch(signatureURL, limit: 4 * 1024) else {
            return .network
        }
        guard TauUpdateInstaller.verify(sums: sums, signature: signature) else {
            return .signature
        }
        guard let text = String(data: sums, encoding: .utf8), let expected = TaugramReleaseAssets.parseSHA256Sums(text)[zipName] else {
            return .checksum
        }
        let zip = folder.appendingPathComponent(zipName)
        guard download(zipURL, to: zip) else {
            return .network
        }
        guard let actual = TauUpdateInstaller.sha256(of: zip), actual == expected else {
            return .checksum
        }

        let parent = app.deletingLastPathComponent()
        let stage = parent.appendingPathComponent(TaugramSwap.stagePrefix + String(UUID().uuidString.prefix(8)), isDirectory: true)
        do {
            try fm.createDirectory(at: stage, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        } catch {
            return .location(.notWritable)
        }
        var keepStage = false
        defer {
            if !keepStage {
                try? fm.removeItem(at: stage)
            }
        }
        let unpacked = TauUpdateInstaller.execute("/usr/bin/ditto", ["-x", "-k", zip.path, stage.path])
        guard unpacked.status == 0 else {
            return .unpack(unpacked.output)
        }
        let contents = (try? fm.contentsOfDirectory(atPath: stage.path)) ?? []
        let next = stage.appendingPathComponent("Taugram.app", isDirectory: true)
        guard contents == ["Taugram.app"] else {
            return .unpack(contents.joined(separator: ", "))
        }
        let signed = TauUpdateInstaller.execute("/usr/bin/codesign", ["--verify", "--deep", "--strict", next.path])
        guard signed.status == 0 else {
            return .codesign(signed.output)
        }
        guard let info = NSDictionary(contentsOf: next.appendingPathComponent("Contents/Info.plist")) as? [String: Any],
              let nextBuild = TaugramCurrentBuild(info: info) else {
            return .version("")
        }
        guard nextBuild.isRelease, nextBuild.tag == release.tag, (info["CFBundleIdentifier"] as? String) == bundleId else {
            return .version(nextBuild.tag.description)
        }

        do {
            try (release.tag.description + "\n" + stage.path).write(to: marker, atomically: true, encoding: .utf8)
        } catch {
            return .launch
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", TaugramSwap.script, "sh", String(ProcessInfo.processInfo.processIdentifier), app.path, stage.path]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            try? FileManager.default.removeItem(at: marker)
            return .launch
        }
        keepStage = true
        return nil
    }

    private func fetch(_ url: URL, limit: Int) -> Data? {
        let semaphore = DispatchSemaphore(value: 0)
        var result: Data?
        session.dataTask(with: url) { data, response, error in
            if error == nil, (response as? HTTPURLResponse)?.statusCode == 200, let data = data, data.count <= limit {
                result = data
            }
            semaphore.signal()
        }.resume()
        semaphore.wait()
        return result
    }

    private func download(_ url: URL, to destination: URL) -> Bool {
        let semaphore = DispatchSemaphore(value: 0)
        var ok = false
        session.downloadTask(with: url) { location, response, error in
            if error == nil, (response as? HTTPURLResponse)?.statusCode == 200, let location = location {
                ok = (try? FileManager.default.moveItem(at: location, to: destination)) != nil
            }
            semaphore.signal()
        }.resume()
        semaphore.wait()
        return ok
    }

    static func verify(sums: Data, signature: Data) -> Bool {
        guard let keyData = Data(base64Encoded: TaugramReleaseAssets.publicKey),
              let key = try? Curve25519.Signing.PublicKey(rawRepresentation: keyData),
              let text = String(data: signature, encoding: .utf8),
              let raw = Data(base64Encoded: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              raw.count == 64 else {
            return false
        }
        return key.isValidSignature(raw, for: sums)
    }

    static func sha256(of file: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: file) else {
            return nil
        }
        defer { handle.closeFile() }
        var hasher = SHA256()
        while true {
            let chunk = handle.readData(ofLength: 1024 * 1024)
            if chunk.isEmpty {
                break
            }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    static func execute(_ tool: String, _ arguments: [String]) -> (status: Int32, output: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        process.standardInput = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return (-1, error.localizedDescription)
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let output = String(data: data.prefix(2048), encoding: .utf8) ?? ""
        return (process.terminationStatus, output.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}
