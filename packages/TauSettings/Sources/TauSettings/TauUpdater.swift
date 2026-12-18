import Foundation
import CryptoKit
import Security
import ApiCredentials

public struct TauUpdateRelease: Equatable {
    public let tag: TauReleaseTag
    public let tagName: String
    public let page: URL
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
    case location(TauInstallLocation)
    case untrusted
    case unsupportedSystem
    case busy
}

public enum TauUpdateCheckResult {
    case upToDate
    case available(TauUpdateRelease)
    case failed(TauUpdateError)
}

public struct TauUpdateState: Equatable {
    public var repository: String
    public var current: String
    public var isRelease: Bool
    public var eligibility: TauUpdateEligibility
    public var auto: Bool
    public var checking: Bool
    public var installing: Bool
    public var latest: String?
    public var page: String?
    public var checkedAt: Date?
    public var location: TauInstallLocation

    public var canInstall: Bool {
        return eligibility == .install
    }

    public var installBlocker: TauUpdateError? {
        switch eligibility {
        case .install:
            return nil
        case .off, .checkOnly(.localBuild):
            return .location(.notBundle)
        case let .checkOnly(.location(location)):
            return .location(location)
        case .checkOnly(.untrusted):
            return .untrusted
        case .checkOnly(.unsupportedSystem):
            return .unsupportedSystem
        }
    }
}

public final class TauUpdater {
    public static let shared = TauUpdater(config: .current)

    public static func isActive(sparkle: Bool) -> Bool {
        #if APP_STORE
        let appStore = true
        #else
        let appStore = false
        #endif
        return TauUpdateEligibility.isActive(appStore: appStore, sparkle: sparkle, config: .current)
    }

    public static let interval: TimeInterval = 24 * 60 * 60

    private struct Saved: Codable {
        var repository: String?
        var auto: Bool?
        var checked: Double?
        var latest: String?
        var page: String?
        var notified: String?
    }

    public var onAutoCheckFound: ((TauUpdateRelease) -> Void)?

    public private(set) var state: TauUpdateState
    public let config: TauUpdateConfig
    private let build: TauCurrentBuild?
    private var saved = Saved()
    private var observers: [Int: () -> Void] = [:]
    private var nextObserver = 0
    private var timer: Timer?
    private var started = false
    private let work = DispatchQueue(label: "TauUpdater")
    private let transfer = TauUpdateTransfer()
    private let launchIdentity: TauFileIdentity?
    private var pendingSwap: TauPendingSwap?

    private init(config: TauUpdateConfig) {
        self.config = config
        let info = Bundle.main.infoDictionary ?? [:]
        let build = TauCurrentBuild(info: info)
        self.build = build
        self.launchIdentity = TauFileIdentity(path: Bundle.main.bundleURL.path)
        let location = TauUpdater.installLocation()
        self.state = TauUpdateState(
            repository: config.repository ?? "",
            current: build?.tag.description ?? "",
            isRelease: build?.isRelease ?? false,
            eligibility: TauUpdateEligibility.evaluate(appStore: false, sparkle: false, config: config, isRelease: build?.isRelease ?? false, location: location, systemSupported: TauUpdater.systemSupported),
            auto: true,
            checking: false,
            installing: false,
            latest: nil,
            page: nil,
            checkedAt: nil,
            location: location
        )
        if config.isEnabled {
            self.load()
        }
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

    private var marker: URL {
        return directory.appendingPathComponent("pending-stage")
    }

    private var lockFile: URL {
        return directory.appendingPathComponent("install.lock")
    }

    private func load() {
        if let data = try? Data(contentsOf: stateFile), data.count < 64 * 1024, let value = try? JSONDecoder().decode(Saved.self, from: data) {
            saved = value
        }
        state.auto = saved.auto ?? true
        guard saved.repository?.lowercased() == config.repository?.lowercased() else {
            saved.checked = nil
            saved.latest = nil
            saved.page = nil
            saved.notified = nil
            return
        }
        state.checkedAt = saved.checked.map { Date(timeIntervalSince1970: $0) }
        if let latest = saved.latest, let tag = TauReleaseTag(latest), let current = build?.tag, current < tag,
           let page = saved.page, page == config.releasePage(tag: latest)?.absoluteString {
            state.latest = latest
            state.page = page
        }
    }

    private func store() {
        var value = saved
        value.repository = config.repository
        let file = stateFile
        let folder = directory
        work.async {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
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
        guard !started, config.isEnabled else {
            return
        }
        started = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in
            guard let self = self else {
                return
            }
            if !self.state.installing {
                self.cleanLeftovers()
            }
            self.tick()
            let timer = Timer(timeInterval: 60 * 60, repeats: true) { [weak self] _ in
                self?.tick()
            }
            timer.tolerance = 10 * 60
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }
    }

    private func cleanLeftovers() {
        let folder = downloads
        let marker = self.marker
        let lockFile = self.lockFile
        let runningPath = Bundle.main.bundleURL.standardizedFileURL.path
        let parent = (runningPath as NSString).deletingLastPathComponent
        let runningIdentity = launchIdentity
        let pid = ProcessInfo.processInfo.processIdentifier
        work.async {
            guard TauInstallLock.acquire(lockFile) else {
                return
            }
            defer { TauInstallLock.release() }
            let fm = FileManager.default
            try? fm.removeItem(at: folder)
            guard let text = try? String(contentsOf: marker, encoding: .utf8) else {
                return
            }
            guard let pending = TauSwap.Marker(text) else {
                return
            }
            let stage = URL(fileURLWithPath: pending.stage, isDirectory: true)
            let sampled = Int(Date().timeIntervalSince1970.rounded(.down))
            let elapsed = TauSwap.elapsedSeconds(TauUpdater.execute("/bin/ps", ["-o", "etime=", "-p", String(pid)]).output)
            let runningStart = elapsed.map { sampled - $0 - 1 }
            switch TauSwap.cleanup(marker: pending, runningPath: runningPath, runningIdentity: runningIdentity, runningStart: runningStart) {
            case .ignore, .keep:
                return
            case .removeStage:
                if stage.deletingLastPathComponent().path == parent, TauSwap.isStageName(stage.lastPathComponent) {
                    try? fm.removeItem(at: stage)
                }
                try? fm.removeItem(at: marker)
            }
        }
    }

    private func tick() {
        guard config.isEnabled, state.auto, !state.checking, !state.installing else {
            return
        }
        if let checked = state.checkedAt, Date() >= checked, Date().timeIntervalSince(checked) < TauUpdater.interval {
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
        guard let url = config.latestReleaseURL else {
            completion(.failed(.badResponse))
            return
        }
        state.checking = true
        changed()
        let config = self.config
        transfer.redirectTarget(url, hosts: TauUpdateRedirect.checkHosts) { [weak self] target, failed in
            let result: TauUpdateCheckResult
            if failed {
                result = .failed(.network)
            } else if let release = TauUpdater.release(fromLatestRedirect: target, config: config) {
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
        }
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

    public static func release(fromLatestRedirect target: URL?, config: TauUpdateConfig) -> TauUpdateRelease? {
        guard let tagName = config.tag(fromLatestRedirect: target), let tag = TauReleaseTag(tagName), let page = config.releasePage(tag: tagName) else {
            return nil
        }
        return TauUpdateRelease(tag: tag, tagName: tagName, page: page)
    }

    public func install(_ release: TauUpdateRelease, completion: @escaping (TauUpdateError?) -> Void) {
        assert(Thread.isMainThread)
        guard !state.installing, !state.checking else {
            completion(.busy)
            return
        }
        if let blocker = state.installBlocker {
            completion(blocker)
            return
        }
        guard let current = build?.tag, current < release.tag else {
            completion(.version(release.tagName))
            return
        }
        guard #available(macOS 10.15, *) else {
            completion(.unsupportedSystem)
            return
        }
        guard let publicKey = config.publicKey else {
            completion(.untrusted)
            return
        }
        guard launchIdentity != nil else {
            completion(.location(.sharedFolder))
            return
        }
        state.installing = true
        changed()
        let installer = TauUpdateInstaller(
            transfer: transfer,
            directory: directory,
            folder: downloads,
            marker: marker,
            lockFile: lockFile,
            app: Bundle.main.bundleURL.standardizedFileURL,
            bundleId: Bundle.main.bundleIdentifier,
            config: config,
            publicKey: publicKey,
            current: current,
            release: release
        )
        work.async {
            let result = installer.run()
            DispatchQueue.main.async {
                switch result {
                case let .success(swap):
                    self.pendingSwap = swap
                    completion(nil)
                case let .failure(error):
                    self.state.installing = false
                    self.changed()
                    completion(error)
                }
            }
        }
    }

    static var systemSupported: Bool {
        if #available(macOS 10.15, *) {
            return true
        }
        return false
    }

    static func systemVersion(_ string: String) -> OperatingSystemVersion? {
        let parts = string.split(separator: ".", omittingEmptySubsequences: false)
        guard (1 ... 3).contains(parts.count) else {
            return nil
        }
        var numbers: [Int] = []
        for part in parts {
            guard !part.isEmpty, part.count <= 4, part.allSatisfy({ $0 >= "0" && $0 <= "9" }), let value = Int(part) else {
                return nil
            }
            numbers.append(value)
        }
        while numbers.count < 3 {
            numbers.append(0)
        }
        return OperatingSystemVersion(majorVersion: numbers[0], minorVersion: numbers[1], patchVersion: numbers[2])
    }

    static func hasSymlink(_ path: String) -> Bool {
        for directory in TauInstallLocation.ancestors(of: path) {
            guard let attributes = try? FileManager.default.attributesOfItem(atPath: directory) else {
                return true
            }
            if (attributes[.type] as? FileAttributeType) == .typeSymbolicLink {
                return true
            }
        }
        return false
    }

    static func folderInfo(_ path: String) -> TauFolderInfo? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: path),
              (attributes[.type] as? FileAttributeType) == .typeDirectory,
              let owner = (attributes[.ownerAccountID] as? NSNumber)?.intValue,
              let group = (attributes[.groupOwnerAccountID] as? NSNumber)?.intValue,
              let permissions = (attributes[.posixPermissions] as? NSNumber)?.intValue else {
            return nil
        }
        let listing = execute("/bin/ls", ["-lde", path])
        guard listing.status == 0, !listing.truncated else {
            return nil
        }
        return TauFolderInfo(owner: owner, group: group, permissions: permissions, acl: listing.output)
    }

    static func installLocation() -> TauInstallLocation {
        let path = Bundle.main.bundleURL.standardizedFileURL.path
        let resolved = Bundle.main.bundleURL.resolvingSymlinksInPath().path
        return TauInstallLocation.check(
            appPath: path,
            canonicalPath: TauFileIdentity(path: path) != nil && resolved == path && !TauUpdater.hasSymlink(path) ? path : nil,
            user: Int(getuid()),
            isWritable: { access($0, W_OK) == 0 },
            ownershipEnforced: { path in
                var info = statfs()
                guard statfs(path, &info) == 0 else {
                    return false
                }
                return TauInstallLocation.isOwnershipEnforced(mountFlags: info.f_flags)
            },
            folder: folderInfo
        )
    }

    static func execute(_ tool: String, _ arguments: [String]) -> (status: Int32, output: String, truncated: Bool) {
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
            return (-1, error.localizedDescription, false)
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let limit = 64 * 1024
        guard data.count <= limit, let output = String(data: data, encoding: .utf8) else {
            return (process.terminationStatus, "", true)
        }
        return (process.terminationStatus, output.trimmingCharacters(in: .whitespacesAndNewlines), false)
    }

    public var hasPendingSwap: Bool {
        return pendingSwap != nil
    }

    public func cancelPendingSwap() {
        assert(Thread.isMainThread)
        guard let swap = pendingSwap else {
            return
        }
        pendingSwap = nil
        swap.helper?.terminate()
        try? FileManager.default.removeItem(at: marker)
        swap.stage.close()
        if TauFileIdentity(path: swap.stage.path) == swap.stage.identity {
            try? FileManager.default.removeItem(atPath: swap.stage.path)
        }
        state.installing = false
        changed()
    }

    public func commitPendingSwap() {
        guard var swap = pendingSwap else {
            return
        }
        pendingSwap = nil
        defer { swap.stage.close() }
        if swap.helper?.isRunning != true {
            swap.helper = TauUpdater.startHelper(destination: swap.destination)
        }
        guard swap.helper?.isRunning == true, let expected = launchIdentity, TauUpdater.installLocation() == .ok else {
            return
        }
        let exchanging = TauSwap.Marker(stage: swap.stage.path, destination: swap.destination, candidate: swap.candidate, phase: .exchanging, exchangedAfter: Int.max)
        do {
            guard let text = exchanging.text else {
                return
            }
            try text.write(to: swap.marker, atomically: true, encoding: .utf8)
        } catch {
            return
        }
        if swap.stage.commit(name: swap.name, candidate: swap.candidate, destination: swap.destination, expected: expected) {
            try? TauSwap.Marker(stage: swap.stage.path, destination: swap.destination, candidate: swap.candidate, phase: .exchanging, exchangedAfter: TauSwap.Marker.exchangeTime(now: Date())).text?.write(to: swap.marker, atomically: true, encoding: .utf8)
        } else {
            try? TauSwap.Marker(stage: swap.stage.path, destination: swap.destination, candidate: swap.candidate, phase: .staged).text?.write(to: swap.marker, atomically: true, encoding: .utf8)
        }
    }

    static func startHelper(destination: String) -> Process? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = TauSwap.arguments(pid: ProcessInfo.processInfo.processIdentifier, app: destination)
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return nil
        }
        return process
    }
}

enum TauInstallLock {
    private static var descriptor: Int32 = -1

    static func acquire(_ url: URL) -> Bool {
        guard descriptor < 0 else {
            return false
        }
        let fd = open(url.path, O_CREAT | O_RDWR | O_NOFOLLOW, 0o600)
        guard fd >= 0 else {
            return false
        }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
            close(fd)
            return false
        }
        descriptor = fd
        return true
    }

    static func release() {
        if descriptor >= 0 {
            flock(descriptor, LOCK_UN)
            close(descriptor)
            descriptor = -1
        }
    }
}

struct TauPendingSwap {
    let stage: TauStage
    let name: String
    let candidate: TauFileIdentity
    let destination: String
    let marker: URL
    let tag: String
    var helper: Process?
}

private final class TauUpdateTransfer: NSObject, URLSessionDataDelegate, URLSessionDownloadDelegate {
    private struct Job {
        let hosts: Set<String>
        let limit: Int64
        var data = Data()
        var failed = false
        let destination: URL?
        var moved = false
        var captureRedirect = false
        var redirect: URL?
        let completion: (Data?, Bool) -> Void
    }

    private let lock = NSLock()
    private var jobs: [Int: Job] = [:]
    private lazy var session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 60
        configuration.timeoutIntervalForResource = 30 * 60
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.httpAdditionalHeaders = ["User-Agent": "Taugram-Updater"]
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        return URLSession(configuration: configuration, delegate: self, delegateQueue: queue)
    }()

    func data(_ url: URL, hosts: Set<String>, limit: Int64, accept: String? = nil, completion: @escaping (Data?, Bool) -> Void) {
        var request = URLRequest(url: url)
        if let accept = accept {
            request.setValue(accept, forHTTPHeaderField: "Accept")
        }
        let task = session.dataTask(with: request)
        register(task, Job(hosts: hosts, limit: limit, destination: nil, completion: completion))
    }

    func redirectTarget(_ url: URL, hosts: Set<String>, completion: @escaping (URL?, Bool) -> Void) {
        let task = session.dataTask(with: URLRequest(url: url))
        var job = Job(hosts: hosts, limit: 64 * 1024, destination: nil, completion: { _, _ in })
        job.captureRedirect = true
        register(task, job, redirected: completion)
    }

    func download(_ url: URL, hosts: Set<String>, limit: Int64, to destination: URL, completion: @escaping (Bool) -> Void) {
        let task = session.downloadTask(with: url)
        register(task, Job(hosts: hosts, limit: limit, destination: destination, completion: { _, failed in completion(!failed) }))
    }

    func dataSync(_ url: URL, hosts: Set<String>, limit: Int64) -> Data? {
        let semaphore = DispatchSemaphore(value: 0)
        var result: Data?
        data(url, hosts: hosts, limit: limit) { data, failed in
            result = failed ? nil : data
            semaphore.signal()
        }
        semaphore.wait()
        return result
    }

    func downloadSync(_ url: URL, hosts: Set<String>, limit: Int64, to destination: URL) -> Bool {
        let semaphore = DispatchSemaphore(value: 0)
        var ok = false
        download(url, hosts: hosts, limit: limit, to: destination) { value in
            ok = value
            semaphore.signal()
        }
        semaphore.wait()
        return ok
    }

    private var redirectCompletions: [Int: (URL?, Bool) -> Void] = [:]

    private func register(_ task: URLSessionTask, _ job: Job, redirected: ((URL?, Bool) -> Void)? = nil) {
        guard TauUpdateRedirect.allows(task.originalRequest?.url, hosts: job.hosts) else {
            job.completion(nil, true)
            redirected?(nil, true)
            return
        }
        lock.lock()
        jobs[task.taskIdentifier] = job
        if let redirected = redirected {
            redirectCompletions[task.taskIdentifier] = redirected
        }
        lock.unlock()
        task.resume()
    }

    private func update(_ task: URLSessionTask, _ f: (inout Job) -> Void) {
        lock.lock()
        if var job = jobs[task.taskIdentifier] {
            f(&job)
            jobs[task.taskIdentifier] = job
        }
        lock.unlock()
    }

    private func job(_ task: URLSessionTask) -> Job? {
        lock.lock()
        defer { lock.unlock() }
        return jobs[task.taskIdentifier]
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        if let job = job(task), job.captureRedirect {
            update(task) { job in
                if job.redirect == nil {
                    job.redirect = request.url
                } else {
                    job.failed = true
                }
            }
            completionHandler(nil)
            task.cancel()
            return
        }
        guard let job = job(task), TauUpdateRedirect.allows(request.url, hosts: job.hosts) else {
            update(task) { $0.failed = true }
            task.cancel()
            completionHandler(nil)
            return
        }
        completionHandler(request)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse, completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        if let job = job(dataTask), job.captureRedirect {
            completionHandler(.cancel)
            return
        }
        guard let job = job(dataTask), (response as? HTTPURLResponse)?.statusCode == 200, response.expectedContentLength <= job.limit else {
            update(dataTask) { $0.failed = true }
            completionHandler(.cancel)
            return
        }
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        var overflow = false
        update(dataTask) { job in
            job.data.append(data)
            if Int64(job.data.count) > job.limit {
                job.failed = true
                job.data = Data()
                overflow = true
            }
        }
        if overflow {
            dataTask.cancel()
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard let job = job(downloadTask) else {
            return
        }
        if totalBytesWritten > job.limit || totalBytesExpectedToWrite > job.limit {
            update(downloadTask) { $0.failed = true }
            downloadTask.cancel()
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let job = job(downloadTask), !job.failed, let destination = job.destination,
              (downloadTask.response as? HTTPURLResponse)?.statusCode == 200 else {
            update(downloadTask) { $0.failed = true }
            return
        }
        let size = ((try? FileManager.default.attributesOfItem(atPath: location.path))?[.size] as? NSNumber)?.int64Value ?? Int64.max
        let moved = size <= job.limit && (try? FileManager.default.moveItem(at: location, to: destination)) != nil
        update(downloadTask) { job in
            job.moved = moved
            job.failed = job.failed || !moved
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        lock.lock()
        let job = jobs.removeValue(forKey: task.taskIdentifier)
        let redirected = redirectCompletions.removeValue(forKey: task.taskIdentifier)
        lock.unlock()
        guard let job = job else {
            return
        }
        if job.captureRedirect {
            let status = (task.response as? HTTPURLResponse)?.statusCode ?? 0
            if job.failed {
                redirected?(nil, true)
            } else if let target = job.redirect {
                redirected?(target, false)
            } else if status == 404 || status == 200 {
                redirected?(nil, false)
            } else {
                redirected?(nil, true)
            }
            return
        }
        let ok = error == nil && !job.failed && (job.destination == nil || job.moved) && (task.response as? HTTPURLResponse)?.statusCode == 200
        job.completion(ok ? job.data : nil, !ok)
    }
}

@available(macOS 10.15, *)
private struct TauUpdateInstaller {
    let transfer: TauUpdateTransfer
    let directory: URL
    let folder: URL
    let marker: URL
    let lockFile: URL
    let app: URL
    let bundleId: String?
    let config: TauUpdateConfig
    let publicKey: Data
    let current: TauReleaseTag
    let release: TauUpdateRelease

    static let zipLimit: Int64 = 1024 * 1024 * 1024

    func run() -> Result<TauPendingSwap, TauUpdateError> {
        let fm = FileManager.default
        try? fm.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        guard TauInstallLock.acquire(lockFile) else {
            return .failure(.busy)
        }
        var handedOff = false
        defer {
            if !handedOff {
                TauInstallLock.release()
            }
        }
        if fm.fileExists(atPath: marker.path) {
            let text = try? String(contentsOf: marker, encoding: .utf8)
            let stale = TauSwap.staleMarker(text, destination: app.path, user: Int(getuid())) { path in
                guard let info = TauUpdater.folderInfo(path), let entries = try? fm.contentsOfDirectory(atPath: path) else {
                    return nil
                }
                return (info: info, entries: entries)
            }
            if case let .removeStage(stage) = stale {
                try? fm.removeItem(atPath: stage)
            }
            try? fm.removeItem(at: marker)
            guard !fm.fileExists(atPath: marker.path) else {
                return .failure(.launch)
            }
        }
        try? fm.removeItem(at: folder)
        do {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        } catch {
            return .failure(.unpack(error.localizedDescription))
        }
        defer { try? fm.removeItem(at: folder) }

        guard let sumsURL = config.assetURL(tag: release.tagName, name: TauReleaseAssets.sumsName),
              let signatureURL = config.assetURL(tag: release.tagName, name: TauReleaseAssets.signatureName) else {
            return .failure(.noAsset)
        }
        guard let sums = transfer.dataSync(sumsURL, hosts: TauUpdateRedirect.downloadHosts, limit: 64 * 1024),
              let signature = transfer.dataSync(signatureURL, hosts: TauUpdateRedirect.downloadHosts, limit: 4 * 1024) else {
            return .failure(.network)
        }
        guard TauUpdateInstaller.verify(sums: sums, signature: signature, publicKey: publicKey) else {
            return .failure(.signature)
        }
        guard let text = String(data: sums, encoding: .utf8), let expectedSums = TauReleaseAssets.parseSHA256Sums(text) else {
            return .failure(.checksum)
        }
        guard let zipName = TauReleaseAssets.selectZip(names: Array(expectedSums.keys), arch: TauReleaseAssets.currentArch, variant: config.variant),
              let zipURL = config.assetURL(tag: release.tagName, name: zipName), let expected = expectedSums[zipName] else {
            return .failure(.noAsset)
        }
        let zip = folder.appendingPathComponent("update.zip")
        guard transfer.downloadSync(zipURL, hosts: TauUpdateRedirect.downloadHosts, limit: TauUpdateInstaller.zipLimit, to: zip) else {
            return .failure(.network)
        }
        guard let actual = TauUpdateInstaller.sha256(of: zip), actual == expected else {
            return .failure(.checksum)
        }

        let requirement: String?
        let runningSigner = TauUpdateInstaller.runningSigner()
        switch runningSigner {
        case .failed:
            return .failure(.codesign(""))
        case .adHoc, .certificate:
            requirement = nil
        case let .team(team, identifier):
            requirement = "anchor apple generic and identifier \"\(identifier)\" and certificate leaf[subject.OU] = \"\(team)\""
        }

        let parent = app.deletingLastPathComponent()
        guard let stageDirectory = TauStage.create(in: parent.path, suffix: String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(12))) else {
            return .failure(.location(.notWritable))
        }
        let stage = URL(fileURLWithPath: stageDirectory.path, isDirectory: true)
        var keepStage = false
        defer {
            if !keepStage {
                stageDirectory.close()
                if TauFileIdentity(path: stage.path) == stageDirectory.identity {
                    try? fm.removeItem(at: stage)
                }
            }
        }
        guard let stageInfo = TauUpdater.folderInfo(stage.path), TauInstallLocation.isPrivateStage(stageInfo, user: Int(getuid())),
              stageDirectory.isIntact, TauUpdater.installLocation() == .ok else {
            return .failure(.location(.sharedFolder))
        }
        let unpacked = TauUpdateInstaller.execute("/usr/bin/ditto", ["-x", "-k", zip.path, stage.path])
        guard unpacked.status == 0 else {
            return .failure(.unpack(unpacked.output))
        }
        guard TauUpdateInstaller.measure(stage).isWithinLimits else {
            return .failure(.unpack(""))
        }
        let contents = (try? fm.contentsOfDirectory(atPath: stage.path)) ?? []
        guard contents.count == 1, let name = contents.first, TauSwap.isBundleName(name) else {
            return .failure(.unpack(contents.prefix(5).joined(separator: ", ")))
        }
        let next = stage.appendingPathComponent(name, isDirectory: true)
        guard stageDirectory.isIntact, let candidate = stageDirectory.identity(of: name), TauFileIdentity(path: next.path) == candidate else {
            return .failure(.unpack(name))
        }
        let signed = TauUpdateInstaller.execute("/usr/bin/codesign", ["--verify", "--deep", "--strict", next.path])
        guard signed.status == 0 else {
            return .failure(.codesign(signed.output))
        }
        if let requirement = requirement, !TauUpdateInstaller.satisfies(next, requirement: requirement) {
            return .failure(.codesign(requirement))
        }
        if let error = checkCandidate(next) {
            return .failure(error)
        }
        if let error = TauUpdateInstaller.keepLocalSignature(next, running: runningSigner) {
            return .failure(error)
        }
        guard TauQuarantine.strip(next) else {
            return .failure(.unpack(TauQuarantine.attribute))
        }
        guard stageDirectory.isIntact, stageDirectory.identity(of: name) == candidate else {
            return .failure(.unpack(name))
        }
        do {
            guard let text = TauSwap.Marker(stage: stage.path, destination: app.path, candidate: candidate, phase: .staged).text else {
                return .failure(.launch)
            }
            try text.write(to: marker, atomically: true, encoding: .utf8)
        } catch {
            return .failure(.launch)
        }
        guard let helper = TauUpdater.startHelper(destination: app.path) else {
            try? fm.removeItem(at: marker)
            return .failure(.launch)
        }
        keepStage = true
        handedOff = true
        return .success(TauPendingSwap(stage: stageDirectory, name: name, candidate: candidate, destination: app.path, marker: marker, tag: release.tagName, helper: helper))
    }

    private func checkCandidate(_ next: URL) -> TauUpdateError? {
        guard let info = NSDictionary(contentsOf: next.appendingPathComponent("Contents/Info.plist")) as? [String: Any],
              let nextBuild = TauCurrentBuild(info: info) else {
            return .version("")
        }
        guard nextBuild.isRelease, (info[Configuration.releaseTag.rawValue] as? String) == release.tagName, nextBuild.tag == release.tag, current < nextBuild.tag else {
            return .version(nextBuild.tag.description)
        }
        guard (info["CFBundleIdentifier"] as? String) == bundleId, TauUpdateConfig(info: info) == config else {
            return .version(nextBuild.tag.description)
        }
        guard let minimum = (info["LSMinimumSystemVersion"] as? String).flatMap(TauUpdater.systemVersion), ProcessInfo.processInfo.isOperatingSystemAtLeast(minimum) else {
            return .unsupportedSystem
        }
        #if arch(arm64)
        let arch = 0x0100000c
        #else
        let arch = 0x01000007
        #endif
        guard let architectures = Bundle(url: next)?.executableArchitectures, architectures.contains(where: { $0.intValue == arch }) else {
            return .unsupportedSystem
        }
        return nil
    }

    static func measure(_ root: URL) -> TauExtractedTree {
        var tree = TauExtractedTree(files: 0, bytes: 0)
        guard let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.fileSizeKey, .isSymbolicLinkKey], options: []) else {
            return TauExtractedTree(files: Int.max, bytes: Int64.max)
        }
        for case let url as URL in enumerator {
            tree.files += 1
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
            tree.bytes += Int64(size)
            if !tree.isWithinLimits {
                break
            }
        }
        return tree
    }

    static func verify(sums: Data, signature: Data, publicKey: Data) -> Bool {
        guard let key = try? Curve25519.Signing.PublicKey(rawRepresentation: publicKey),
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

    enum Signer {
        case failed
        case adHoc
        case certificate(String)
        case team(String, String)

        var kind: TauRunningSigner {
            switch self {
            case .failed:
                return .unknown
            case .adHoc:
                return .adHoc
            case let .certificate(sha1):
                return .certificate(sha1)
            case let .team(team, _):
                return .team(team)
            }
        }
    }

    static func keepLocalSignature(_ next: URL, running: Signer) -> TauUpdateError? {
        guard case .certificate = running else {
            return nil
        }
        let matches = satisfiesRunningRequirement(next)
        var identities: [TauSigningIdentity] = []
        if TauResign.needsIdentities(running: running.kind, candidateMatchesRunning: matches) {
            let listed = TauUpdater.execute("/usr/bin/security", ["find-identity", "-v", "-p", "codesigning"])
            if listed.status == 0, !listed.truncated {
                identities = TauResign.parseIdentities(listed.output)
            }
        }
        guard case let .resign(identity) = TauResign.decide(running: running.kind, candidateMatchesRunning: matches, identities: identities) else {
            return nil
        }
        for item in TauResign.signingOrder(nestedCode(next)) + [""] {
            let path = item.isEmpty ? next.path : next.appendingPathComponent(item).path
            let signed = execute("/usr/bin/codesign", TauResign.codesignArguments(identity: identity, path: path))
            guard signed.status == 0 else {
                return .codesign(signed.output)
            }
        }
        let verified = execute("/usr/bin/codesign", ["--verify", "--deep", "--strict", next.path])
        guard verified.status == 0 else {
            return .codesign(verified.output)
        }
        guard satisfiesRunningRequirement(next) else {
            return .codesign(identity)
        }
        return nil
    }

    static func nestedCode(_ bundle: URL) -> [String] {
        let root = bundle.standardizedFileURL.path
        guard let enumerator = FileManager.default.enumerator(at: bundle, includingPropertiesForKeys: [.isSymbolicLinkKey], options: []) else {
            return []
        }
        var result: [String] = []
        for case let url as URL in enumerator {
            if (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == true {
                continue
            }
            let path = url.standardizedFileURL.path
            guard path.hasPrefix(root + "/") else {
                continue
            }
            result.append(String(path.dropFirst(root.count + 1)))
        }
        return result
    }

    static func runningStaticCode() -> SecStaticCode? {
        var code: SecCode?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code = code else {
            return nil
        }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode = staticCode else {
            return nil
        }
        return staticCode
    }

    static func satisfiesRunningRequirement(_ bundle: URL) -> Bool {
        guard let running = runningStaticCode() else {
            return false
        }
        var requirement: SecRequirement?
        guard SecCodeCopyDesignatedRequirement(running, [], &requirement) == errSecSuccess, let requirement = requirement else {
            return false
        }
        var staticCode: SecStaticCode?
        guard SecStaticCodeCreateWithPath(bundle as CFURL, [], &staticCode) == errSecSuccess, let staticCode = staticCode else {
            return false
        }
        let flags = SecCSFlags(rawValue: UInt32(kSecCSCheckAllArchitectures) | UInt32(kSecCSStrictValidate) | UInt32(kSecCSCheckNestedCode))
        return SecStaticCodeCheckValidityWithErrors(staticCode, flags, requirement, nil) == errSecSuccess
    }

    static func runningSigner() -> Signer {
        guard let staticCode = runningStaticCode() else {
            return .failed
        }
        var information: CFDictionary?
        guard SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: UInt32(kSecCSSigningInformation)), &information) == errSecSuccess,
              let dictionary = information as? [String: Any],
              let identifier = dictionary[kSecCodeInfoIdentifier as String] as? String, !identifier.isEmpty else {
            return .failed
        }
        guard let team = dictionary[kSecCodeInfoTeamIdentifier as String] as? String, !team.isEmpty else {
            guard let certificates = dictionary[kSecCodeInfoCertificates as String] as? [SecCertificate], let leaf = certificates.first else {
                return .adHoc
            }
            let der = SecCertificateCopyData(leaf) as Data
            return .certificate(Insecure.SHA1.hash(data: der).map { String(format: "%02X", $0) }.joined())
        }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: ".-_"))
        guard team.unicodeScalars.allSatisfy({ allowed.contains($0) }), identifier.unicodeScalars.allSatisfy({ allowed.contains($0) }) else {
            return .failed
        }
        return .team(team, identifier)
    }

    static func satisfies(_ bundle: URL, requirement text: String) -> Bool {
        var staticCode: SecStaticCode?
        guard SecStaticCodeCreateWithPath(bundle as CFURL, [], &staticCode) == errSecSuccess, let staticCode = staticCode else {
            return false
        }
        var requirement: SecRequirement?
        guard SecRequirementCreateWithString(text as CFString, [], &requirement) == errSecSuccess, let requirement = requirement else {
            return false
        }
        let flags = SecCSFlags(rawValue: UInt32(kSecCSCheckAllArchitectures) | UInt32(kSecCSStrictValidate) | UInt32(kSecCSCheckNestedCode))
        return SecStaticCodeCheckValidityWithErrors(staticCode, flags, requirement, nil) == errSecSuccess
    }

    static func execute(_ tool: String, _ arguments: [String]) -> (status: Int32, output: String) {
        let result = TauUpdater.execute(tool, arguments)
        return (result.truncated ? -1 : result.status, String(result.output.prefix(2048)))
    }
}
