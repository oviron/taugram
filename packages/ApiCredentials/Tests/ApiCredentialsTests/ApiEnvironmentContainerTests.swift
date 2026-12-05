import XCTest
@testable import ApiCredentials

final class ApiEnvironmentContainerTests: XCTestCase {
    private var temporaryRoot: URL!

    override func setUpWithError() throws {
        temporaryRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("apicreds-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temporaryRoot, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let root = temporaryRoot {
            let locked = root.appendingPathComponent("locked", isDirectory: true)
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked.path)
            try? FileManager.default.removeItem(at: root)
        }
    }

    func testMatchingTeamWithWritableGroupContainerUsesGroupRoot() {
        let groupURL = temporaryRoot.appendingPathComponent("group", isDirectory: true)
        let appSupportURL = temporaryRoot.appendingPathComponent("app-support", isDirectory: true)

        let resolved = ApiEnvironment.resolveContainerRoot(
            hasMatchingTeam: true,
            groupContainerURL: { groupURL },
            appSupportURL: { appSupportURL },
            isWritable: { $0.path.hasPrefix(groupURL.path) },
            bundleId: "com.kidzyaka.taugram",
            prefix: "beta"
        )

        XCTAssertEqual(resolved?.url, groupURL)
        XCTAssertEqual(resolved?.isGroupContainer, true)
    }

    func testNonMatchingTeamSkipsGroupContainerAndFallsBackToApplicationSupport() {
        let groupURL = temporaryRoot.appendingPathComponent("group", isDirectory: true)
        let appSupportURL = temporaryRoot.appendingPathComponent("app-support", isDirectory: true)
        var groupQueried = false

        let resolved = ApiEnvironment.resolveContainerRoot(
            hasMatchingTeam: false,
            groupContainerURL: {
                groupQueried = true
                return groupURL
            },
            appSupportURL: { appSupportURL },
            isWritable: { _ in true },
            bundleId: "com.kidzyaka.taugram",
            prefix: "beta"
        )

        XCTAssertFalse(groupQueried)
        XCTAssertEqual(resolved?.url, appSupportURL.appendingPathComponent("com.kidzyaka.taugram", isDirectory: true))
        XCTAssertEqual(resolved?.isGroupContainer, false)
    }

    func testMatchingTeamWithUnwritableGroupContainerFallsBackToApplicationSupport() {
        let groupURL = temporaryRoot.appendingPathComponent("group", isDirectory: true)
        let appSupportURL = temporaryRoot.appendingPathComponent("app-support", isDirectory: true)

        let resolved = ApiEnvironment.resolveContainerRoot(
            hasMatchingTeam: true,
            groupContainerURL: { groupURL },
            appSupportURL: { appSupportURL },
            isWritable: { $0.path.hasPrefix(appSupportURL.path) },
            bundleId: "com.kidzyaka.taugram",
            prefix: "beta"
        )

        XCTAssertEqual(resolved?.url, appSupportURL.appendingPathComponent("com.kidzyaka.taugram", isDirectory: true))
        XCTAssertEqual(resolved?.isGroupContainer, false)
    }

    func testReturnsNilWhenBothGroupAndApplicationSupportAreUnwritable() {
        let groupURL = temporaryRoot.appendingPathComponent("group", isDirectory: true)
        let appSupportURL = temporaryRoot.appendingPathComponent("app-support", isDirectory: true)

        let resolved = ApiEnvironment.resolveContainerRoot(
            hasMatchingTeam: true,
            groupContainerURL: { groupURL },
            appSupportURL: { appSupportURL },
            isWritable: { _ in false },
            bundleId: "com.kidzyaka.taugram",
            prefix: "beta"
        )

        XCTAssertNil(resolved)
    }

    func testIsWritableDirectoryDetectsWritableAndReadOnlyDirectories() throws {
        let writable = temporaryRoot.appendingPathComponent("writable/nested", isDirectory: true)
        XCTAssertTrue(ApiEnvironment.isWritableDirectory(writable))
        let entries = try FileManager.default.contentsOfDirectory(atPath: writable.path)
        XCTAssertTrue(entries.isEmpty)

        let locked = temporaryRoot.appendingPathComponent("locked", isDirectory: true)
        try FileManager.default.createDirectory(at: locked, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: locked.path)
        let denied = locked.appendingPathComponent("child", isDirectory: true)
        XCTAssertFalse(ApiEnvironment.isWritableDirectory(denied))
    }
}
