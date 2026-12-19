import Foundation
import Darwin

public enum TauLocalSecretStoreError: Error, Equatable {
    case invalidName
    case insecureDirectory
    case insecureFile
    case tooLarge
    case io(Int32)
}

public final class TauLocalSecretStore {
    public static let directoryName = "local-secrets"
    public static let maximumSize = 64 * 1024

    public let directory: URL
    private let lock = NSRecursiveLock()
    private var depth = 0
    private var lockDescriptor: Int32 = -1

    public init(directory: URL) {
        self.directory = directory
    }

    public func read(service: String, account: String) throws -> Data? {
        return try serialized {
            return try readFile(try path(service: service, account: account, suffix: "secret"))
        }
    }

    public func read(service: String, account: String, legacy: () throws -> Data?) throws -> Data? {
        return try serialized {
            let secretPath = try path(service: service, account: account, suffix: "secret")
            if let data = try readFile(secretPath) {
                return data
            }
            let markerPath = try path(service: service, account: account, suffix: "migrated")
            if try exists(markerPath) {
                return nil
            }
            let migrated = try legacy()
            var result = migrated
            if let migrated {
                guard migrated.count <= TauLocalSecretStore.maximumSize else {
                    throw TauLocalSecretStoreError.tooLarge
                }
                if try !commit(migrated, to: secretPath, replacing: false) {
                    result = try readFile(secretPath)
                }
            }
            try markMigrated(markerPath)
            return result
        }
    }

    public func write(_ data: Data, service: String, account: String) throws {
        guard data.count <= TauLocalSecretStore.maximumSize else {
            throw TauLocalSecretStoreError.tooLarge
        }
        try serialized {
            let secretPath = try path(service: service, account: account, suffix: "secret")
            let markerPath = try path(service: service, account: account, suffix: "migrated")
            _ = try commit(data, to: secretPath, replacing: true)
            try markMigrated(markerPath)
        }
    }

    public func add(_ data: Data, service: String, account: String) throws -> Bool {
        guard data.count <= TauLocalSecretStore.maximumSize else {
            throw TauLocalSecretStoreError.tooLarge
        }
        return try serialized {
            let secretPath = try path(service: service, account: account, suffix: "secret")
            let markerPath = try path(service: service, account: account, suffix: "migrated")
            let added = try commit(data, to: secretPath, replacing: false)
            try markMigrated(markerPath)
            return added
        }
    }

    public func remove(service: String, account: String) throws {
        try serialized {
            let secretPath = try path(service: service, account: account, suffix: "secret")
            let markerPath = try path(service: service, account: account, suffix: "migrated")
            try markMigrated(markerPath)
            if unlink(secretPath) != 0 && errno != ENOENT {
                throw TauLocalSecretStoreError.io(errno)
            }
            syncDirectory()
        }
    }

    private func serialized<T>(_ body: () throws -> T) throws -> T {
        lock.lock()
        defer { lock.unlock() }
        if depth == 0 {
            try prepareDirectory()
            let descriptor = open(directory.appendingPathComponent(".lock", isDirectory: false).path, O_RDWR | O_CREAT | O_NOFOLLOW | O_CLOEXEC, S_IRUSR | S_IWUSR)
            guard descriptor >= 0 else {
                throw TauLocalSecretStoreError.io(errno)
            }
            guard flock(descriptor, LOCK_EX) == 0 else {
                let error = errno
                close(descriptor)
                throw TauLocalSecretStoreError.io(error)
            }
            lockDescriptor = descriptor
        }
        depth += 1
        defer {
            depth -= 1
            if depth == 0 {
                flock(lockDescriptor, LOCK_UN)
                close(lockDescriptor)
                lockDescriptor = -1
            }
        }
        return try body()
    }

    static func fileName(service: String, account: String, suffix: String) throws -> String {
        guard !service.isEmpty, !account.isEmpty else {
            throw TauLocalSecretStoreError.invalidName
        }
        let name = escape(service) + "@" + escape(account) + "." + suffix
        guard name.utf8.count <= 200 else {
            throw TauLocalSecretStoreError.invalidName
        }
        return name
    }

    private static func escape(_ value: String) -> String {
        var result = ""
        for byte in value.utf8 {
            switch byte {
            case UInt8(ascii: "a") ... UInt8(ascii: "z"), UInt8(ascii: "A") ... UInt8(ascii: "Z"), UInt8(ascii: "0") ... UInt8(ascii: "9"), UInt8(ascii: "."), UInt8(ascii: "-"):
                result.append(Character(Unicode.Scalar(byte)))
            default:
                result.append(String(format: "_%02X", byte))
            }
        }
        return result
    }

    private func path(service: String, account: String, suffix: String) throws -> String {
        return directory.appendingPathComponent(try TauLocalSecretStore.fileName(service: service, account: account, suffix: suffix), isDirectory: false).path
    }

    private func prepareDirectory() throws {
        let path = directory.path
        let parent = directory.deletingLastPathComponent().path
        if !FileManager.default.fileExists(atPath: parent) {
            try FileManager.default.createDirectory(atPath: parent, withIntermediateDirectories: true, attributes: nil)
        }
        if mkdir(path, 0o700) != 0 && errno != EEXIST {
            throw TauLocalSecretStoreError.io(errno)
        }
        let attributes: [FileAttributeKey: Any]
        do {
            attributes = try FileManager.default.attributesOfItem(atPath: path)
        } catch {
            throw TauLocalSecretStoreError.insecureDirectory
        }
        guard attributes[.type] as? FileAttributeType == .typeDirectory,
              (attributes[.ownerAccountID] as? NSNumber)?.uint32Value == getuid(),
              let permissions = (attributes[.posixPermissions] as? NSNumber)?.uint16Value else {
            throw TauLocalSecretStoreError.insecureDirectory
        }
        if permissions & 0o777 != 0o700 {
            guard chmod(path, 0o700) == 0 else {
                throw TauLocalSecretStoreError.io(errno)
            }
        }
    }

    private func exists(_ path: String) throws -> Bool {
        var info = stat()
        if lstat(path, &info) == 0 {
            guard info.st_mode & S_IFMT == S_IFREG, info.st_uid == getuid() else {
                throw TauLocalSecretStoreError.insecureFile
            }
            return true
        }
        if errno == ENOENT {
            return false
        }
        throw TauLocalSecretStoreError.io(errno)
    }

    private func readFile(_ path: String) throws -> Data? {
        let fd = open(path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK)
        if fd < 0 {
            if errno == ENOENT {
                return nil
            }
            if errno == ELOOP {
                throw TauLocalSecretStoreError.insecureFile
            }
            throw TauLocalSecretStoreError.io(errno)
        }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        var info = stat()
        guard fstat(fd, &info) == 0 else {
            throw TauLocalSecretStoreError.io(errno)
        }
        guard info.st_mode & S_IFMT == S_IFREG, info.st_uid == getuid() else {
            throw TauLocalSecretStoreError.insecureFile
        }
        guard info.st_size <= off_t(TauLocalSecretStore.maximumSize) else {
            throw TauLocalSecretStoreError.tooLarge
        }
        if info.st_mode & 0o077 != 0 {
            guard fchmod(fd, 0o600) == 0 else {
                throw TauLocalSecretStoreError.io(errno)
            }
        }
        let data: Data
        if #available(macOS 10.15.4, *) {
            data = try handle.read(upToCount: TauLocalSecretStore.maximumSize + 1) ?? Data()
        } else {
            data = handle.readData(ofLength: TauLocalSecretStore.maximumSize + 1)
        }
        guard data.count <= TauLocalSecretStore.maximumSize else {
            throw TauLocalSecretStoreError.tooLarge
        }
        return data
    }

    private func commit(_ data: Data, to path: String, replacing: Bool) throws -> Bool {
        let temporary = directory.appendingPathComponent(".tmp-" + UUID().uuidString, isDirectory: false).path
        let fd = open(temporary, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, S_IRUSR | S_IWUSR)
        guard fd >= 0 else {
            throw TauLocalSecretStoreError.io(errno)
        }
        var linked = false
        defer {
            if !linked {
                unlink(temporary)
            }
        }
        do {
            let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
            guard fchmod(fd, 0o600) == 0 else {
                throw TauLocalSecretStoreError.io(errno)
            }
            if #available(macOS 10.15.4, *) {
                try handle.write(contentsOf: data)
                try handle.synchronize()
            } else {
                handle.write(data)
                handle.synchronizeFile()
            }
        }
        if replacing {
            guard rename(temporary, path) == 0 else {
                throw TauLocalSecretStoreError.io(errno)
            }
            linked = true
            syncDirectory()
            return true
        }
        if link(temporary, path) != 0 {
            if errno == EEXIST {
                return false
            }
            throw TauLocalSecretStoreError.io(errno)
        }
        syncDirectory()
        return true
    }

    private func markMigrated(_ path: String) throws {
        let fd = open(path, O_WRONLY | O_CREAT | O_NOFOLLOW | O_CLOEXEC, S_IRUSR | S_IWUSR)
        guard fd >= 0 else {
            if errno == ELOOP {
                throw TauLocalSecretStoreError.insecureFile
            }
            throw TauLocalSecretStoreError.io(errno)
        }
        close(fd)
    }

    private func syncDirectory() {
        let fd = open(directory.path, O_RDONLY | O_CLOEXEC)
        if fd >= 0 {
            fsync(fd)
            close(fd)
        }
    }
}
