import XCTest
@testable import ApiCredentials

final class TaugramReleaseTests: XCTestCase {
    func testParsesTags() {
        let tag = TaugramReleaseTag("v13.4.0-283670-r3")
        XCTAssertEqual(tag?.version, [13, 4, 0])
        XCTAssertEqual(tag?.build, 283670)
        XCTAssertEqual(tag?.revision, 3)
        XCTAssertEqual(tag?.description, "v13.4.0-283670-r3")

        let plain = TaugramReleaseTag("13.4.0-283670")
        XCTAssertEqual(plain?.revision, 0)
        XCTAssertEqual(plain?.description, "v13.4.0-283670")
    }

    func testRejectsMalformedTags() {
        for value in ["", "v", "v13.4.0", "v13.4.0-", "v13.4.0-abc", "v13.4.0-283670-3", "v13.4.0-283670-r", "v13..0-1", "v13.4.0-283670-r3-x", "latest", "v1.2.3.4.5-1", "v-1-2"] {
            XCTAssertNil(TaugramReleaseTag(value), value)
        }
    }

    func testComparesVersionBuildAndRevision() {
        func tag(_ value: String) -> TaugramReleaseTag { TaugramReleaseTag(value)! }
        XCTAssertLessThan(tag("v13.4.0-283670-r2"), tag("v13.4.0-283670-r3"))
        XCTAssertLessThan(tag("v13.4.0-283670"), tag("v13.4.0-283670-r1"))
        XCTAssertLessThan(tag("v13.4.0-283641-r3"), tag("v13.4.0-283670"))
        XCTAssertLessThan(tag("v13.4.0-283670-r9"), tag("v13.5.0-1"))
        XCTAssertLessThan(tag("v13.4.0-283670-r9"), tag("v13.4.0-283670-r10"))
        XCTAssertEqual(tag("v13.4-283670"), tag("v13.4.0-283670"))
        XCTAssertFalse(tag("v13.4.0-283670-r3") < tag("v13.4.0-283670-r3"))
    }

    func testCurrentBuildUsesReleaseTagOnlyWhenItMatchesTheBundle() {
        let release = TaugramCurrentBuild(info: [
            "CFBundleShortVersionString": "13.4.0",
            "CFBundleVersion": "283670",
            "TaugramReleaseTag": "v13.4.0-283670-r3",
        ])
        XCTAssertEqual(release?.isRelease, true)
        XCTAssertEqual(release?.tag.revision, 3)

        let mismatched = TaugramCurrentBuild(info: [
            "CFBundleShortVersionString": "13.4.0",
            "CFBundleVersion": "283671",
            "TaugramReleaseTag": "v13.4.0-283670-r3",
        ])
        XCTAssertEqual(mismatched?.isRelease, false)
        XCTAssertEqual(mismatched?.tag.description, "v13.4.0-283671")

        let local = TaugramCurrentBuild(info: [
            "CFBundleShortVersionString": "13.4.0",
            "CFBundleVersion": "283670",
        ])
        XCTAssertEqual(local?.isRelease, false)
        XCTAssertEqual(local?.tag.revision, 0)

        XCTAssertNil(TaugramCurrentBuild(info: ["CFBundleShortVersionString": "13.4.0"]))
    }

    func testParsesSHA256Sums() {
        let a = String(repeating: "a", count: 64)
        let b = String(repeating: "B", count: 64)
        let text = """
        \(a)  Taugram-13.4.0-283670-arm64.dmg
        \(b) *Taugram-13.4.0-283670-arm64.zip
        not a hash line
        \(a)  ../escape.zip
        \(String(repeating: "g", count: 64))  bad.zip
        """
        let sums = TaugramReleaseAssets.parseSHA256Sums(text)
        XCTAssertEqual(sums["Taugram-13.4.0-283670-arm64.dmg"], a)
        XCTAssertEqual(sums["Taugram-13.4.0-283670-arm64.zip"], b.lowercased())
        XCTAssertEqual(sums.count, 2)
    }

    func testSelectsZipForArchitecture() {
        let names = [
            "Taugram-13.4.0-283670-arm64.dmg",
            "Taugram-13.4.0-283670-arm64.zip",
            "Taugram-13.4.0-283670-arm64-x86_64.zip",
            "SHA256SUMS",
        ]
        XCTAssertEqual(TaugramReleaseAssets.selectZip(names: names, arch: "arm64"), "Taugram-13.4.0-283670-arm64.zip")
        XCTAssertEqual(TaugramReleaseAssets.selectZip(names: names, arch: "x86_64"), "Taugram-13.4.0-283670-arm64-x86_64.zip")
        XCTAssertNil(TaugramReleaseAssets.selectZip(names: ["Taugram-13.4.0-283670-arm64.dmg"], arch: "arm64"))
        XCTAssertNil(TaugramReleaseAssets.selectZip(names: ["Taugram-13.4.0-283670-arm64.zip"], arch: "x86_64"))
    }

    func testInstallLocation() {
        let writable: (String) -> Bool = { _ in true }
        XCTAssertEqual(TaugramInstallLocation.check(appPath: "/Applications/Taugram.app", isWritable: writable), .ok)
        XCTAssertEqual(TaugramInstallLocation.check(appPath: "/Volumes/Taugram/Taugram.app", isWritable: writable), .diskImage)
        XCTAssertEqual(TaugramInstallLocation.check(appPath: "/private/var/folders/x/AppTranslocation/ABC/d/Taugram.app", isWritable: writable), .translocated)
        XCTAssertEqual(TaugramInstallLocation.check(appPath: "/usr/local/bin/taugram", isWritable: writable), .notBundle)
        XCTAssertEqual(TaugramInstallLocation.check(appPath: "/Applications/Taugram.app", isWritable: { _ in false }), .notWritable)
    }

    func testSwapScriptRestoresOldBundleAndOnlyRemovesStagingFolder() {
        let script = TaugramSwap.script
        XCTAssertTrue(script.contains("while kill -0 \"$1\""))
        XCTAssertTrue(script.contains("mv \"$2\" \"$3/old.app\" || exit 1"))
        XCTAssertTrue(script.contains("[ -e \"$2\" ] || mv \"$3/old.app\" \"$2\""))
        XCTAssertTrue(script.contains("*/.Taugram-update-*) ;; *) exit 1 ;;"))
        XCTAssertTrue(script.contains("/usr/bin/open \"$2\""))
        XCTAssertEqual(TaugramSwap.leftovers(in: ["Taugram.app", ".Taugram-update-AB12CD34", ".Taugram-update-", "Other.app"]), [".Taugram-update-AB12CD34"])
    }
}
