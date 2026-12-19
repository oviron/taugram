import Foundation
import ApiCredentials
import Network
import Security
import SwiftSignalKit

public enum TauMCPError: Error {
    case invalidParams(String)
    case notFound(String)
    case forbidden(String)
    case failed(String)

    public var message: String {
        switch self {
        case let .invalidParams(text), let .notFound(text), let .forbidden(text), let .failed(text):
            return text
        }
    }
}

public struct TauMCPImage {
    public let data: Data
    public let mimeType: String

    public init(data: Data, mimeType: String) {
        self.data = data
        self.mimeType = mimeType
    }
}

public struct TauMCPOutput {
    public var text: String
    public var images: [TauMCPImage]

    public init(_ text: String, images: [TauMCPImage] = []) {
        self.text = text
        self.images = images
    }
}

public struct TauMCPToolHints: OptionSet {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    public static let readOnly = TauMCPToolHints(rawValue: 1 << 0)
    public static let destructive = TauMCPToolHints(rawValue: 1 << 1)
    public static let idempotent = TauMCPToolHints(rawValue: 1 << 2)
    public static let openWorld = TauMCPToolHints(rawValue: 1 << 3)
}

public struct TauMCPTool {
    public let name: String
    public let title: String
    public let description: String
    public let inputSchema: [String: Any]
    public let hints: TauMCPToolHints
    public let isEnabled: () -> Bool
    public let call: ([String: Any], @escaping (Result<TauMCPOutput, TauMCPError>) -> Void) -> Void

    public init(name: String, title: String, description: String, inputSchema: [String: Any], hints: TauMCPToolHints, isEnabled: @escaping () -> Bool = { true }, call: @escaping ([String: Any], @escaping (Result<TauMCPOutput, TauMCPError>) -> Void) -> Void) {
        self.name = name
        self.title = title
        self.description = description
        self.inputSchema = inputSchema
        self.hints = hints
        self.isEnabled = isEnabled
        self.call = call
    }

    var listing: [String: Any] {
        return [
            "name": self.name,
            "title": self.title,
            "description": self.description,
            "inputSchema": self.inputSchema,
            "annotations": [
                "title": self.title,
                "readOnlyHint": self.hints.contains(.readOnly),
                "destructiveHint": self.hints.contains(.destructive),
                "idempotentHint": self.hints.contains(.idempotent),
                "openWorldHint": self.hints.contains(.openWorld),
            ],
        ]
    }
}

public struct TauMCPPromptArgument {
    public let name: String
    public let description: String
    public let required: Bool

    public init(name: String, description: String, required: Bool) {
        self.name = name
        self.description = description
        self.required = required
    }
}

public struct TauMCPPrompt {
    public let name: String
    public let title: String
    public let description: String
    public let arguments: [TauMCPPromptArgument]
    public let render: ([String: String]) -> String

    public init(name: String, title: String, description: String, arguments: [TauMCPPromptArgument] = [], render: @escaping ([String: String]) -> String) {
        self.name = name
        self.title = title
        self.description = description
        self.arguments = arguments
        self.render = render
    }
}

public struct TauMCPResource {
    public let uri: String
    public let name: String
    public let description: String

    public init(uri: String, name: String, description: String) {
        self.uri = uri
        self.name = name
        self.description = description
    }
}

public struct TauMCPResources {
    public let templates: [[String: Any]]
    public let list: (@escaping ([TauMCPResource]) -> Void) -> Void
    public let read: (String, @escaping (Result<String, TauMCPError>) -> Void) -> Void

    public init(templates: [[String: Any]], list: @escaping (@escaping ([TauMCPResource]) -> Void) -> Void, read: @escaping (String, @escaping (Result<String, TauMCPError>) -> Void) -> Void) {
        self.templates = templates
        self.list = list
        self.read = read
    }
}

public struct TauMCPLogEntry: Equatable {
    public let date: Date
    public let method: String
    public let detail: String
    public let ok: Bool
}

private struct TauMCPKeychain {
    static let service = "com.kidzyaka.taugram.mcp"
    static let account = "token"

    private struct LegacyReadFailure: Error {}

    enum Read {
        case found(String)
        case notFound
        case failed
    }

    static func read() -> Read {
        let data: Data?
        do {
            if let store = TauLocalSecretStore.shared {
                data = try store.read(service: service, account: account, legacy: { try readKeychain() })
            } else {
                data = try readKeychain()
            }
        } catch {
            return .failed
        }
        guard let data else {
            return .notFound
        }
        guard let token = String(data: data, encoding: .utf8), isValidToken(token) else {
            return .failed
        }
        return .found(token)
    }

    static func isValidToken(_ token: String) -> Bool {
        return token.utf8.count == 64 && token.utf8.allSatisfy { (UInt8(ascii: "0") ... UInt8(ascii: "9")).contains($0) || (UInt8(ascii: "a") ... UInt8(ascii: "f")).contains($0) }
    }

    private static func readKeychain() throws -> Data? {
        var status: OSStatus = errSecSuccess
        let data = readKeychain(status: &status)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw LegacyReadFailure()
        }
        return data
    }

    private static func readKeychain(status: inout OSStatus) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: CFTypeRef?
        status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else {
            return nil
        }
        return data
    }

    @discardableResult
    static func write(_ token: String) -> Bool {
        if let store = TauLocalSecretStore.shared {
            return (try? store.write(Data(token.utf8), service: service, account: account)) != nil
        }
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        let attributes: [String: Any] = [
            kSecValueData as String: Data(token.utf8),
        ]
        let status = SecItemUpdate(base as CFDictionary, attributes as CFDictionary)
        if status == errSecSuccess {
            return true
        }
        guard status == errSecItemNotFound else {
            return false
        }
        var query = base
        query[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        query[kSecValueData as String] = Data(token.utf8)
        return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
    }
}

private func tauMCPRandomToken() -> String {
    var bytes = [UInt8](repeating: 0, count: 32)
    if SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) != errSecSuccess {
        bytes = (0 ..< 32).map { _ in UInt8.random(in: 0 ... 255) }
    }
    return bytes.map { String(format: "%02x", $0) }.joined()
}

private func tauMCPConstantTimeEqual(_ lhs: String, _ rhs: String) -> Bool {
    let a = Array(lhs.utf8)
    let b = Array(rhs.utf8)
    guard a.count == b.count else {
        return false
    }
    var difference: UInt8 = 0
    for i in 0 ..< a.count {
        difference |= a[i] ^ b[i]
    }
    return difference == 0
}

private struct TauHTTPRequest {
    let method: String
    let path: String
    let headers: [String: String]
    let body: Data
}

private func tauParseHTTP(_ data: Data) -> TauHTTPRequest?? {
    guard let range = data.range(of: Data("\r\n\r\n".utf8)) else {
        return data.count > 65536 ? .some(nil) : nil
    }
    guard let head = String(data: data.subdata(in: 0 ..< range.lowerBound), encoding: .utf8) else {
        return .some(nil)
    }
    var lines = head.components(separatedBy: "\r\n")
    guard !lines.isEmpty else {
        return .some(nil)
    }
    let requestLine = lines.removeFirst().components(separatedBy: " ")
    guard requestLine.count >= 2 else {
        return .some(nil)
    }
    var headers: [String: String] = [:]
    var contentLength: Int?
    for line in lines {
        guard let colon = line.firstIndex(of: ":") else {
            continue
        }
        let name = line[line.startIndex ..< colon].trimmingCharacters(in: .whitespaces).lowercased()
        let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        if name == "content-length" {
            guard contentLength == nil,
                  !value.isEmpty,
                  value.utf8.allSatisfy({ $0 >= 0x30 && $0 <= 0x39 }),
                  let parsed = Int(value),
                  parsed >= 0,
                  parsed <= 1_048_576 else {
                return .some(nil)
            }
            contentLength = parsed
        }
        headers[name] = value
    }
    let length = contentLength ?? 0
    let bodyStart = range.upperBound
    guard bodyStart <= data.count, data.count - bodyStart >= length else {
        return nil
    }
    let body = data.subdata(in: bodyStart ..< bodyStart + length)
    return .some(TauHTTPRequest(method: requestLine[0], path: requestLine[1], headers: headers, body: body))
}

private func tauHTTPResponse(status: Int, reason: String, contentType: String? = "application/json", body: Data = Data(), extraHeaders: [String: String] = [:]) -> Data {
    var head = "HTTP/1.1 \(status) \(reason)\r\n"
    if let contentType {
        head += "Content-Type: \(contentType)\r\n"
    }
    head += "Content-Length: \(body.count)\r\n"
    head += "Connection: close\r\n"
    for (name, value) in extraHeaders {
        head += "\(name): \(value)\r\n"
    }
    head += "\r\n"
    var data = Data(head.utf8)
    data.append(body)
    return data
}

public enum TauMCPServerStatus: Equatable {
    case stopped
    case unavailable
    case listening(port: Int)
    case failedPort(port: Int)
    case failed(String)

    public var legacyDescription: String {
        switch self {
        case .stopped:
            return "stopped"
        case .unavailable:
            return "unavailable"
        case let .listening(port):
            return "listening on 127.0.0.1:\(port)"
        case let .failedPort(port):
            return "failed to listen on port \(port)"
        case let .failed(reason):
            return "failed: \(reason)"
        }
    }
}

public final class TauMCPServer {
    public static let shared = TauMCPServer()
    public static let protocolVersion = "2025-06-18"
    public static let supportedProtocolVersions = ["2025-06-18", "2025-03-26", "2024-11-05"]

    private let queue = DispatchQueue(label: "taugram.mcp")
    private var listenerStorage: AnyObject?
    private var port: Int = 0
    private var tools: [TauMCPTool] = []
    private var prompts: [TauMCPPrompt] = []
    private var resources: TauMCPResources?
    private var instructions: String = ""
    private var streams: [ObjectIdentifier: AnyObject] = [:]
    private var keepAliveTimer: DispatchSourceTimer?
    private var logEntries: [TauMCPLogEntry] = []
    private let logPromise = ValuePromise<[TauMCPLogEntry]>([], ignoreRepeated: true)
    private let statePromise = ValuePromise<String>("stopped", ignoreRepeated: true)
    private let statusPromise = ValuePromise<TauMCPServerStatus>(.stopped, ignoreRepeated: true)

    private init() {
    }

    private let tokenLock = NSLock()
    private var cachedToken: String?

    public var token: String {
        self.tokenLock.lock()
        defer { self.tokenLock.unlock() }
        if let token = self.cachedToken {
            return token
        }
        switch TauMCPKeychain.read() {
        case let .found(token):
            self.cachedToken = token
            return token
        case .failed:
            return tauMCPRandomToken()
        case .notFound:
            break
        }
        let token = tauMCPRandomToken()
        if TauMCPKeychain.write(token) {
            self.cachedToken = token
        }
        return token
    }

    @discardableResult
    public func regenerateToken() -> Bool {
        let token = tauMCPRandomToken()
        self.tokenLock.lock()
        let stored = TauMCPKeychain.write(token)
        self.cachedToken = stored ? token : nil
        self.tokenLock.unlock()
        self.log("token", detail: stored ? "regenerated" : "keychain write failed", ok: stored)
        return stored
    }

    public var log: Signal<[TauMCPLogEntry], NoError> {
        return self.logPromise.get()
    }

    public var state: Signal<String, NoError> {
        return self.statePromise.get()
    }

    public var status: Signal<TauMCPServerStatus, NoError> {
        return self.statusPromise.get()
    }

    private func setStatus(_ status: TauMCPServerStatus) {
        self.statusPromise.set(status)
        self.statePromise.set(status.legacyDescription)
    }

    public func setTools(_ tools: [TauMCPTool]) {
        self.queue.async {
            self.tools = tools
            self.broadcastLocked(method: "notifications/tools/list_changed")
        }
    }

    public func setPrompts(_ prompts: [TauMCPPrompt]) {
        self.queue.async {
            self.prompts = prompts
        }
    }

    public func setResources(_ resources: TauMCPResources?) {
        self.queue.async {
            self.resources = resources
        }
    }

    public func setInstructions(_ instructions: String) {
        self.queue.async {
            self.instructions = instructions
        }
    }

    public func notifyToolsChanged() {
        self.queue.async {
            self.broadcastLocked(method: "notifications/tools/list_changed")
        }
    }

    public func log(_ method: String, detail: String, ok: Bool) {
        self.queue.async {
            self.logEntries.insert(TauMCPLogEntry(date: Date(), method: method, detail: detail, ok: ok), at: 0)
            if self.logEntries.count > 200 {
                self.logEntries.removeLast(self.logEntries.count - 200)
            }
            self.logPromise.set(self.logEntries)
        }
    }

    public func clearLog() {
        self.queue.async {
            self.logEntries.removeAll()
            self.logPromise.set([])
        }
    }

    public func configJSON(port: Int) -> String {
        return """
        {
          "mcpServers": {
            "taugram": {
              "type": "http",
              "url": "http://127.0.0.1:\(port)/mcp",
              "headers": {
                "Authorization": "Bearer \(self.token)"
              }
            }
          }
        }
        """
    }

    public func update(enabled: Bool, port: Int) {
        self.queue.async {
            if !enabled {
                self.stopLocked()
                return
            }
            if self.listenerStorage != nil && self.port == port {
                return
            }
            self.stopLocked()
            self.startLocked(port: port)
        }
    }

    private func stopLocked() {
        if #available(macOS 10.14, *), let listener = self.listenerStorage as? NWListener {
            listener.cancel()
        }
        if #available(macOS 10.14, *) {
            for (_, stream) in self.streams {
                (stream as? NWConnection)?.cancel()
            }
        }
        self.streams.removeAll()
        self.keepAliveTimer?.cancel()
        self.keepAliveTimer = nil
        self.listenerStorage = nil
        self.port = 0
        self.setStatus(.stopped)
    }

    private func startLocked(port: Int) {
        guard #available(macOS 10.14, *), let nwPort = NWEndpoint.Port(rawValue: UInt16(clamping: port)) else {
            self.setStatus(.unavailable)
            return
        }
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: nwPort)
        parameters.allowLocalEndpointReuse = true
        guard let listener = try? NWListener(using: parameters) else {
            self.setStatus(.failedPort(port: port))
            return
        }
        listener.stateUpdateHandler = { [weak self] state in
            guard let self else {
                return
            }
            switch state {
            case .ready:
                self.setStatus(.listening(port: port))
            case let .failed(error):
                self.setStatus(.failed(error.localizedDescription))
            default:
                break
            }
        }
        listener.newConnectionHandler = { [weak self] connection in
            self?.accept(connection)
        }
        listener.start(queue: self.queue)
        self.listenerStorage = listener
        self.port = port
    }

    @available(macOS 10.14, *)
    private func accept(_ connection: NWConnection) {
        connection.start(queue: self.queue)
        self.receive(connection, buffer: Data())
    }

    @available(macOS 10.14, *)
    private func receive(_ connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            guard let self else {
                connection.cancel()
                return
            }
            var buffer = buffer
            if let data {
                buffer.append(data)
            }
            switch tauParseHTTP(buffer) {
            case .none:
                if isComplete || error != nil {
                    connection.cancel()
                } else {
                    self.receive(connection, buffer: buffer)
                }
            case .some(.none):
                self.send(connection, tauHTTPResponse(status: 400, reason: "Bad Request", contentType: nil))
            case let .some(.some(request)):
                self.handle(request, reply: { [weak self] response in
                    self?.send(connection, response)
                }, openStream: { [weak self] in
                    self?.openStream(connection)
                })
            }
        }
    }

    @available(macOS 10.14, *)
    private func send(_ connection: NWConnection, _ data: Data) {
        connection.send(content: data, completion: .contentProcessed({ _ in
            connection.cancel()
        }))
    }

    @available(macOS 10.14, *)
    private func openStream(_ connection: NWConnection) {
        let head = "HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nCache-Control: no-cache\r\nTransfer-Encoding: chunked\r\n\r\n"
        let key = ObjectIdentifier(connection)
        connection.send(content: Data(head.utf8), completion: .contentProcessed({ [weak self] error in
            if error != nil {
                self?.closeStream(key)
            }
        }))
        self.streams[key] = connection
        self.log("stream", detail: "agent subscribed to notifications", ok: true)
        self.watchStream(connection, key: key)
        self.ensureKeepAliveLocked()
    }

    @available(macOS 10.14, *)
    private func watchStream(_ connection: NWConnection, key: ObjectIdentifier) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [weak self] _, _, isComplete, error in
            guard let self else {
                return
            }
            if isComplete || error != nil {
                self.closeStream(key)
            } else {
                self.watchStream(connection, key: key)
            }
        }
    }

    private func closeStream(_ key: ObjectIdentifier) {
        guard let stream = self.streams.removeValue(forKey: key) else {
            return
        }
        if #available(macOS 10.14, *) {
            (stream as? NWConnection)?.cancel()
        }
        if self.streams.isEmpty {
            self.keepAliveTimer?.cancel()
            self.keepAliveTimer = nil
        }
    }

    private func ensureKeepAliveLocked() {
        guard self.keepAliveTimer == nil else {
            return
        }
        let timer = DispatchSource.makeTimerSource(queue: self.queue)
        timer.schedule(deadline: .now() + 20, repeating: 20)
        timer.setEventHandler { [weak self] in
            self?.writeToStreamsLocked(": keepalive\n\n")
        }
        timer.resume()
        self.keepAliveTimer = timer
    }

    private func broadcastLocked(method: String) {
        guard !self.streams.isEmpty else {
            return
        }
        let message: [String: Any] = ["jsonrpc": "2.0", "method": method]
        guard let data = try? JSONSerialization.data(withJSONObject: message), let json = String(data: data, encoding: .utf8) else {
            return
        }
        self.writeToStreamsLocked("event: message\ndata: \(json)\n\n")
    }

    private func writeToStreamsLocked(_ event: String) {
        guard #available(macOS 10.14, *) else {
            return
        }
        let payload = Data(event.utf8)
        var chunk = Data(String(payload.count, radix: 16).utf8)
        chunk.append(Data("\r\n".utf8))
        chunk.append(payload)
        chunk.append(Data("\r\n".utf8))
        for (key, stream) in self.streams {
            guard let connection = stream as? NWConnection else {
                continue
            }
            connection.send(content: chunk, completion: .contentProcessed({ [weak self] error in
                if error != nil {
                    self?.closeStream(key)
                }
            }))
        }
    }

    private func isAllowedHost(_ host: String?) -> Bool {
        guard let host else {
            return false
        }
        return host == "127.0.0.1:\(self.port)" || host == "localhost:\(self.port)"
    }

    private func isAllowedOrigin(_ origin: String?) -> Bool {
        guard let origin else {
            return true
        }
        return origin == "http://127.0.0.1:\(self.port)" || origin == "http://localhost:\(self.port)"
    }

    private func handle(_ request: TauHTTPRequest, reply: @escaping (Data) -> Void, openStream: @escaping () -> Void) {
        guard self.isAllowedHost(request.headers["host"]), self.isAllowedOrigin(request.headers["origin"]) else {
            self.log("http", detail: "rejected host or origin", ok: false)
            reply(tauHTTPResponse(status: 403, reason: "Forbidden", contentType: nil))
            return
        }
        let auth = request.headers["authorization"] ?? ""
        let expected = "Bearer " + self.token
        guard tauMCPConstantTimeEqual(auth, expected) else {
            self.log("http", detail: "rejected token", ok: false)
            reply(tauHTTPResponse(status: 401, reason: "Unauthorized", contentType: nil, extraHeaders: ["WWW-Authenticate": "Bearer"]))
            return
        }
        guard request.path.hasPrefix("/mcp") else {
            reply(tauHTTPResponse(status: 404, reason: "Not Found", contentType: nil))
            return
        }
        switch request.method {
        case "POST":
            break
        case "GET":
            if (request.headers["accept"] ?? "").contains("text/event-stream") {
                openStream()
            } else {
                reply(tauHTTPResponse(status: 406, reason: "Not Acceptable", contentType: nil))
            }
            return
        case "DELETE":
            reply(tauHTTPResponse(status: 200, reason: "OK", contentType: nil))
            return
        default:
            reply(tauHTTPResponse(status: 405, reason: "Method Not Allowed", contentType: nil, extraHeaders: ["Allow": "GET, POST, DELETE"]))
            return
        }
        guard let json = try? JSONSerialization.jsonObject(with: request.body) else {
            reply(self.jsonResponse(self.rpcError(id: NSNull(), code: -32700, message: "Parse error")))
            return
        }
        if let batch = json as? [[String: Any]] {
            var responses: [[String: Any]] = []
            let group = DispatchGroup()
            let lock = NSLock()
            for message in batch {
                group.enter()
                self.handleRPC(message, completion: { response in
                    if let response {
                        lock.lock()
                        responses.append(response)
                        lock.unlock()
                    }
                    group.leave()
                })
            }
            group.notify(queue: self.queue) {
                if responses.isEmpty {
                    reply(tauHTTPResponse(status: 202, reason: "Accepted", contentType: nil))
                } else {
                    reply(self.jsonResponse(responses))
                }
            }
        } else if let message = json as? [String: Any] {
            self.handleRPC(message, completion: { response in
                self.queue.async {
                    if let response {
                        reply(self.jsonResponse(response))
                    } else {
                        reply(tauHTTPResponse(status: 202, reason: "Accepted", contentType: nil))
                    }
                }
            })
        } else {
            reply(self.jsonResponse(self.rpcError(id: NSNull(), code: -32600, message: "Invalid Request")))
        }
    }

    private func jsonResponse(_ object: Any) -> Data {
        let body = (try? JSONSerialization.data(withJSONObject: object)) ?? Data()
        return tauHTTPResponse(status: 200, reason: "OK", body: body)
    }

    private func rpcError(id: Any, code: Int, message: String) -> [String: Any] {
        return ["jsonrpc": "2.0", "id": id, "error": ["code": code, "message": message]]
    }

    private func rpcResult(id: Any, _ result: [String: Any]) -> [String: Any] {
        return ["jsonrpc": "2.0", "id": id, "result": result]
    }

    private func handleRPC(_ message: [String: Any], completion: @escaping ([String: Any]?) -> Void) {
        let method = message["method"] as? String ?? ""
        guard let id = message["id"] else {
            completion(nil)
            return
        }
        let params = message["params"] as? [String: Any] ?? [:]
        switch method {
        case "initialize":
            let requested = params["protocolVersion"] as? String ?? TauMCPServer.protocolVersion
            let version = TauMCPServer.supportedProtocolVersions.contains(requested) ? requested : TauMCPServer.protocolVersion
            self.log("initialize", detail: (params["clientInfo"] as? [String: Any])?["name"] as? String ?? "unknown client", ok: true)
            completion(self.rpcResult(id: id, [
                "protocolVersion": version,
                "capabilities": [
                    "tools": ["listChanged": true],
                    "prompts": ["listChanged": false],
                    "resources": ["listChanged": false, "subscribe": false],
                    "logging": [:],
                ],
                "serverInfo": ["name": "taugram", "title": "Taugram", "version": "2.0"],
                "instructions": self.instructions,
            ]))
        case "ping", "logging/setLevel":
            completion(self.rpcResult(id: id, [:]))
        case "completion/complete":
            completion(self.rpcResult(id: id, ["completion": ["values": [], "hasMore": false]]))
        case "tools/list":
            let tools = self.tools.filter { $0.isEnabled() }.map { $0.listing }
            completion(self.rpcResult(id: id, ["tools": tools]))
        case "tools/call":
            let name = params["name"] as? String ?? ""
            let arguments = params["arguments"] as? [String: Any] ?? [:]
            guard let tool = self.tools.first(where: { $0.name == name }) else {
                self.log(name, detail: "unknown tool", ok: false)
                completion(self.rpcError(id: id, code: -32602, message: "Unknown tool: \(name)"))
                return
            }
            guard tool.isEnabled() else {
                self.log(name, detail: "disabled in settings", ok: false)
                //TODOLANG
                completion(self.rpcResult(id: id, ["content": [["type": "text", "text": "\(name) is turned off in Taugram settings (Settings > Taugram > Agents). Ask the user to turn it on."]], "isError": true]))
                return
            }
            var argumentsText = (try? JSONSerialization.data(withJSONObject: arguments, options: [.sortedKeys])).flatMap { String(data: $0, encoding: .utf8) } ?? ""
            if argumentsText.count > 400 {
                argumentsText = String(argumentsText.prefix(400)) + "…"
            }
            tool.call(arguments, { [weak self] result in
                guard let self else {
                    return
                }
                switch result {
                case let .success(output):
                    self.log(name, detail: argumentsText, ok: true)
                    var content: [[String: Any]] = [["type": "text", "text": output.text]]
                    for image in output.images {
                        content.append(["type": "image", "data": image.data.base64EncodedString(), "mimeType": image.mimeType])
                    }
                    completion(self.rpcResult(id: id, ["content": content, "isError": false]))
                case let .failure(error):
                    self.log(name, detail: "\(argumentsText) → \(error.message)", ok: false)
                    completion(self.rpcResult(id: id, ["content": [["type": "text", "text": error.message]], "isError": true]))
                }
            })
        case "prompts/list":
            let prompts = self.prompts.map { prompt -> [String: Any] in
                return [
                    "name": prompt.name,
                    "title": prompt.title,
                    "description": prompt.description,
                    "arguments": prompt.arguments.map { ["name": $0.name, "description": $0.description, "required": $0.required] },
                ]
            }
            completion(self.rpcResult(id: id, ["prompts": prompts]))
        case "prompts/get":
            let name = params["name"] as? String ?? ""
            guard let prompt = self.prompts.first(where: { $0.name == name }) else {
                completion(self.rpcError(id: id, code: -32602, message: "Unknown prompt: \(name)"))
                return
            }
            var arguments: [String: String] = [:]
            for (key, value) in params["arguments"] as? [String: Any] ?? [:] {
                arguments[key] = (value as? String) ?? "\(value)"
            }
            for argument in prompt.arguments where argument.required && (arguments[argument.name] ?? "").isEmpty {
                completion(self.rpcError(id: id, code: -32602, message: "Missing argument: \(argument.name)"))
                return
            }
            self.log("prompt", detail: name, ok: true)
            completion(self.rpcResult(id: id, [
                "description": prompt.description,
                "messages": [["role": "user", "content": ["type": "text", "text": prompt.render(arguments)]]],
            ]))
        case "resources/list":
            guard let resources = self.resources else {
                completion(self.rpcResult(id: id, ["resources": []]))
                return
            }
            resources.list { items in
                completion(self.rpcResult(id: id, ["resources": items.map { ["uri": $0.uri, "name": $0.name, "title": $0.name, "description": $0.description, "mimeType": "text/plain"] }]))
            }
        case "resources/templates/list":
            completion(self.rpcResult(id: id, ["resourceTemplates": self.resources?.templates ?? []]))
        case "resources/read":
            let uri = params["uri"] as? String ?? ""
            guard let resources = self.resources else {
                completion(self.rpcError(id: id, code: -32002, message: "Resource not found"))
                return
            }
            resources.read(uri) { [weak self] result in
                guard let self else {
                    return
                }
                switch result {
                case let .success(text):
                    self.log("resource", detail: uri, ok: true)
                    completion(self.rpcResult(id: id, ["contents": [["uri": uri, "mimeType": "text/plain", "text": text]]]))
                case let .failure(error):
                    self.log("resource", detail: "\(uri) → \(error.message)", ok: false)
                    completion(self.rpcError(id: id, code: -32002, message: error.message))
                }
            }
        default:
            completion(self.rpcError(id: id, code: -32601, message: "Method not found: \(method)"))
        }
    }
}
