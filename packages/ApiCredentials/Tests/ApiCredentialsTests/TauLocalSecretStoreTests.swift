import XCTest
import Darwin
import Security
@testable import ApiCredentials

final class TauLocalSecretStoreTests: XCTestCase {
    private var root: URL!
    private var directory: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("local-secrets-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        directory = root.appendingPathComponent(TauLocalSecretStore.directoryName, isDirectory: true)
    }

    override func tearDownWithError() throws {
        if let root {
            try? FileManager.default.removeItem(at: root)
        }
    }

    private func permissions(_ url: URL) throws -> Int {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        return (attributes[.posixPermissions] as! NSNumber).intValue & 0o777
    }

    private func secretURL(service: String, account: String) throws -> URL {
        return directory.appendingPathComponent(try TauLocalSecretStore.fileName(service: service, account: account, suffix: "secret"))
    }

    func testWriteCreatesPrivateDirectoryAndFile() throws {
        let store = TauLocalSecretStore(directory: directory)
        let secret = Data((0 ..< 32).map { UInt8($0) })
        try store.write(secret, service: "org.telegram.passcode.v1", account: "credential")

        XCTAssertEqual(try store.read(service: "org.telegram.passcode.v1", account: "credential"), secret)
        XCTAssertEqual(try permissions(directory), 0o700)
        XCTAssertEqual(try permissions(try secretURL(service: "org.telegram.passcode.v1", account: "credential")), 0o600)
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: directory.path).filter { $0.hasPrefix(".tmp-") }
        XCTAssertEqual(leftovers, [])
    }

    func testWriteReplacesValueAndRemoveDeletesIt() throws {
        let store = TauLocalSecretStore(directory: directory)
        try store.write(Data("first".utf8), service: "svc", account: "acc")
        try store.write(Data("second".utf8), service: "svc", account: "acc")
        XCTAssertEqual(try store.read(service: "svc", account: "acc"), Data("second".utf8))
        try store.remove(service: "svc", account: "acc")
        XCTAssertNil(try store.read(service: "svc", account: "acc"))
    }

    func testAddKeepsExistingValue() throws {
        let store = TauLocalSecretStore(directory: directory)
        XCTAssertTrue(try store.add(Data("first".utf8), service: "svc", account: "acc"))
        XCTAssertFalse(try store.add(Data("second".utf8), service: "svc", account: "acc"))
        XCTAssertEqual(try store.read(service: "svc", account: "acc"), Data("first".utf8))
    }

    func testFileNamesAreEscaped() throws {
        let name = try TauLocalSecretStore.fileName(service: "a/b", account: "../c_d", suffix: "secret")
        XCTAssertFalse(name.contains("/"))
        XCTAssertEqual(name, "a_2Fb@.._2Fc_5Fd.secret")
        XCTAssertThrowsError(try TauLocalSecretStore.fileName(service: "", account: "x", suffix: "secret"))
    }

    func testMigratesLegacyValueOnce() throws {
        let store = TauLocalSecretStore(directory: directory)
        var legacyCalls = 0
        let legacy: () throws -> Data? = {
            legacyCalls += 1
            return Data("from-keychain".utf8)
        }
        XCTAssertEqual(try store.read(service: "svc", account: "acc", legacy: legacy), Data("from-keychain".utf8))
        XCTAssertEqual(legacyCalls, 1)
        XCTAssertEqual(try store.read(service: "svc", account: "acc", legacy: legacy), Data("from-keychain".utf8))
        XCTAssertEqual(try TauLocalSecretStore(directory: directory).read(service: "svc", account: "acc", legacy: legacy), Data("from-keychain".utf8))
        XCTAssertEqual(legacyCalls, 1)
        XCTAssertEqual(try permissions(try secretURL(service: "svc", account: "acc")), 0o600)
    }

    func testMissingLegacyValueIsCheckedOnce() throws {
        let store = TauLocalSecretStore(directory: directory)
        var legacyCalls = 0
        let legacy: () throws -> Data? = {
            legacyCalls += 1
            return nil
        }
        XCTAssertNil(try store.read(service: "svc", account: "acc", legacy: legacy))
        XCTAssertNil(try store.read(service: "svc", account: "acc", legacy: legacy))
        XCTAssertEqual(legacyCalls, 1)
        try store.write(Data("new".utf8), service: "svc", account: "acc")
        XCTAssertEqual(try store.read(service: "svc", account: "acc", legacy: legacy), Data("new".utf8))
        XCTAssertEqual(legacyCalls, 1)
    }

    func testRemovedValueIsNotMigratedAgain() throws {
        let store = TauLocalSecretStore(directory: directory)
        var legacyCalls = 0
        let legacy: () throws -> Data? = {
            legacyCalls += 1
            return Data("stale".utf8)
        }
        XCTAssertEqual(try store.read(service: "svc", account: "acc", legacy: legacy), Data("stale".utf8))
        try store.remove(service: "svc", account: "acc")
        XCTAssertNil(try store.read(service: "svc", account: "acc", legacy: legacy))
        XCTAssertEqual(legacyCalls, 1)
    }

    func testWrittenValueSkipsLegacy() throws {
        let store = TauLocalSecretStore(directory: directory)
        try store.write(Data("local".utf8), service: "svc", account: "acc")
        XCTAssertEqual(try store.read(service: "svc", account: "acc", legacy: {
            XCTFail("legacy storage must not be queried")
            return nil
        }), Data("local".utf8))
    }

    func testLegacyFailureIsRetriedAndPropagated() throws {
        struct LegacyFailure: Error {}
        let store = TauLocalSecretStore(directory: directory)
        var legacyCalls = 0
        XCTAssertThrowsError(try store.read(service: "svc", account: "acc", legacy: {
            legacyCalls += 1
            throw LegacyFailure()
        }))
        XCTAssertEqual(try store.read(service: "svc", account: "acc", legacy: {
            legacyCalls += 1
            return Data("later".utf8)
        }), Data("later".utf8))
        XCTAssertEqual(legacyCalls, 2)
    }

    func testSymlinkedSecretIsRejected() throws {
        let store = TauLocalSecretStore(directory: directory)
        try store.write(Data("x".utf8), service: "other", account: "acc")
        let target = root.appendingPathComponent("target")
        try Data("outside".utf8).write(to: target)
        try FileManager.default.createSymbolicLink(at: try secretURL(service: "svc", account: "acc"), withDestinationURL: target)
        XCTAssertThrowsError(try store.read(service: "svc", account: "acc"))
        XCTAssertThrowsError(try store.read(service: "svc", account: "acc", legacy: { Data("legacy".utf8) }))
    }

    func testSymlinkedDirectoryIsRejected() throws {
        let elsewhere = root.appendingPathComponent("elsewhere", isDirectory: true)
        try FileManager.default.createDirectory(at: elsewhere, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: directory, withDestinationURL: elsewhere)
        let store = TauLocalSecretStore(directory: directory)
        XCTAssertThrowsError(try store.write(Data("x".utf8), service: "svc", account: "acc"))
        XCTAssertThrowsError(try store.read(service: "svc", account: "acc"))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: elsewhere.path), [])
    }

    func testUnreadableSecretFailsInsteadOfFallingBack() throws {
        let store = TauLocalSecretStore(directory: directory)
        try store.write(Data("x".utf8), service: "svc", account: "acc")
        let url = try secretURL(service: "svc", account: "acc")
        XCTAssertEqual(chmod(url.path, 0o000), 0)
        defer { chmod(url.path, 0o600) }
        guard getuid() != 0 else {
            return
        }
        XCTAssertThrowsError(try store.read(service: "svc", account: "acc", legacy: {
            XCTFail("legacy storage must not be queried")
            return nil
        }))
    }

    func testOversizedSecretIsRejected() throws {
        let store = TauLocalSecretStore(directory: directory)
        XCTAssertThrowsError(try store.write(Data(count: TauLocalSecretStore.maximumSize + 1), service: "svc", account: "acc"))
        try store.write(Data("x".utf8), service: "svc", account: "acc")
        try Data(count: TauLocalSecretStore.maximumSize + 1).write(to: try secretURL(service: "svc", account: "acc"))
        XCTAssertThrowsError(try store.read(service: "svc", account: "acc"))
    }

    func testLoosePermissionsAreTightenedOnRead() throws {
        let store = TauLocalSecretStore(directory: directory)
        try store.write(Data("x".utf8), service: "svc", account: "acc")
        let url = try secretURL(service: "svc", account: "acc")
        XCTAssertEqual(chmod(url.path, 0o644), 0)
        XCTAssertEqual(chmod(directory.path, 0o755), 0)
        XCTAssertEqual(try store.read(service: "svc", account: "acc"), Data("x".utf8))
        XCTAssertEqual(try permissions(url), 0o600)
        XCTAssertEqual(try permissions(directory), 0o700)
    }

    func testFailedInitialWriteDoesNotSkipMigration() throws {
        let store = TauLocalSecretStore(directory: directory)
        try store.write(Data("x".utf8), service: "other", account: "acc")
        let blocker = try secretURL(service: "svc", account: "acc")
        try FileManager.default.createDirectory(at: blocker.appendingPathComponent("child", isDirectory: true), withIntermediateDirectories: true)
        XCTAssertThrowsError(try store.write(Data("y".utf8), service: "svc", account: "acc"))
        try FileManager.default.removeItem(at: blocker)
        XCTAssertEqual(try store.read(service: "svc", account: "acc", legacy: { Data("legacy".utf8) }), Data("legacy".utf8))
    }

    func testStoreIsUsedOnlyWithoutTeamIdentifier() {
        XCTAssertNil(TauLocalSecretStore.resolve(hasAppleTeamIdentifier: true, containerRoot: root))
        XCTAssertNil(TauLocalSecretStore.resolve(hasAppleTeamIdentifier: false, containerRoot: nil))
        XCTAssertEqual(TauLocalSecretStore.resolve(hasAppleTeamIdentifier: false, containerRoot: root)?.directory, root.appendingPathComponent(TauLocalSecretStore.directoryName, isDirectory: true))
    }

    func testSigningTeamDetectionFailsTowardsKeychain() {
        XCTAssertEqual(ApiEnvironment.signingTeam(status: errSecSuccess, information: [kSecCodeInfoTeamIdentifier as String: "AF4N4AKWPQ"]), .team("AF4N4AKWPQ"))
        XCTAssertEqual(ApiEnvironment.signingTeam(status: errSecSuccess, information: [kSecCodeInfoIdentifier as String: "com.kidzyaka.taugram"]), ApiEnvironment.SigningTeam.none)
        XCTAssertEqual(ApiEnvironment.signingTeam(status: errSecSuccess, information: [kSecCodeInfoTeamIdentifier as String: ""]), .unknown)
        XCTAssertEqual(ApiEnvironment.signingTeam(status: errSecCSUnsigned, information: nil), .unknown)
        XCTAssertEqual(ApiEnvironment.signingTeam(status: errSecSuccess, information: nil), .unknown)
        XCTAssertEqual(ApiEnvironment.signingTeam(status: errSecSuccess, information: [:]), .unknown)
    }
}
