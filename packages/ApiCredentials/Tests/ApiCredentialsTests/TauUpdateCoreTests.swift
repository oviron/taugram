import XCTest
@testable import ApiCredentials

final class TauUpdateCoreTests: XCTestCase {
    private func tag(_ value: String) -> TauReleaseTag {
        return TauReleaseTag(value)!
    }

    func testParsesTags() {
        let tag = TauReleaseTag("v13.4.0-283670-r3")
        XCTAssertEqual(tag?.version, [13, 4, 0])
        XCTAssertEqual(tag?.build, 283670)
        XCTAssertEqual(tag?.revision, 3)
        XCTAssertEqual(tag?.description, "v13.4.0-283670-r3")

        let plain = TauReleaseTag("13.2.0-283468")
        XCTAssertEqual(plain?.revision, 0)
        XCTAssertEqual(plain?.description, "v13.2.0-283468")
    }

    func testRejectsMalformedTags() {
        for value in ["", "v", "v13.4.0", "v13.4.0-", "v13.4.0-abc", "v13.4.0-283670-3", "v13.4.0-283670-r", "v13..0-1", "v13.4.0-283670-r3-x", "latest", "v1.2.3.4.5-1", "v-1-2", "v13.4.0-2836701234"] {
            XCTAssertNil(TauReleaseTag(value), value)
        }
    }

    func testComparesVersionBuildAndRevision() {
        XCTAssertLessThan(tag("v13.4.0-283670-r2"), tag("v13.4.0-283670-r3"))
        XCTAssertLessThan(tag("v13.4.0-283670"), tag("v13.4.0-283670-r1"))
        XCTAssertLessThan(tag("v13.4.0-283641-r3"), tag("v13.4.0-283670"))
        XCTAssertLessThan(tag("v13.4.0-283670-r9"), tag("v13.5.0-1"))
        XCTAssertLessThan(tag("v13.4.0-283670-r9"), tag("v13.4.0-283670-r10"))
        XCTAssertLessThan(tag("v13.2.0-283468"), tag("v13.4.0-283670"))
        XCTAssertEqual(tag("v13.4-283670"), tag("v13.4.0-283670"))
        XCTAssertFalse(tag("v13.4.0-283670-r3") < tag("v13.4.0-283670-r3"))
    }

    func testCurrentBuildUsesReleaseTagOnlyWhenItMatchesTheBundle() {
        let release = TauCurrentBuild(info: [
            "CFBundleShortVersionString": "13.4.0",
            "CFBundleVersion": "283670",
            "TauReleaseTag": "v13.4.0-283670-r3",
        ])
        XCTAssertEqual(release?.isRelease, true)
        XCTAssertEqual(release?.tag.revision, 3)

        let mismatched = TauCurrentBuild(info: [
            "CFBundleShortVersionString": "13.4.0",
            "CFBundleVersion": "283671",
            "TauReleaseTag": "v13.4.0-283670-r3",
        ])
        XCTAssertEqual(mismatched?.isRelease, false)
        XCTAssertEqual(mismatched?.tag.description, "v13.4.0-283671")

        let unresolved = TauCurrentBuild(info: [
            "CFBundleShortVersionString": "13.4.0",
            "CFBundleVersion": "283670",
            "TauReleaseTag": "${TAU_RELEASE_TAG}",
        ])
        XCTAssertEqual(unresolved?.isRelease, false)

        let local = TauCurrentBuild(info: [
            "CFBundleShortVersionString": "13.4.0",
            "CFBundleVersion": "283670",
            "TauReleaseTag": "",
        ])
        XCTAssertEqual(local?.isRelease, false)
        XCTAssertEqual(local?.tag.revision, 0)

        XCTAssertNil(TauCurrentBuild(info: ["CFBundleShortVersionString": "13.4.0"]))
    }

    func testConfigIsOffUnlessRepositoryIsSet() {
        XCTAssertFalse(TauUpdateConfig(info: [:]).isEnabled)
        XCTAssertFalse(TauUpdateConfig(info: ["TauUpdateRepository": ""]).isEnabled)
        XCTAssertFalse(TauUpdateConfig(info: ["TauUpdateRepository": "${TAU_UPDATE_REPO}"]).isEnabled)
        XCTAssertFalse(TauUpdateConfig(info: ["TauUpdateRepository": "$(TAU_UPDATE_REPO)"]).isEnabled)
        for value in ["owner", "owner/", "/repo", "a/b/c", "-owner/repo", "owner-/repo", "owner/..", "owner/.", "own er/repo", "owner/re po", "https://github.com/owner/repo"] {
            XCTAssertFalse(TauUpdateConfig(info: ["TauUpdateRepository": value]).isEnabled, value)
        }
        let config = TauUpdateConfig(info: ["TauUpdateRepository": " kidzyaka/taugram "])
        XCTAssertEqual(config.repository, "kidzyaka/taugram")
        XCTAssertEqual(config.latestReleaseURL?.absoluteString, "https://github.com/kidzyaka/taugram/releases/latest")
        XCTAssertFalse(config.canInstall)
    }

    func testConfigPublicKey() {
        let key = Data(repeating: 7, count: 32).base64EncodedString()
        let signed = TauUpdateConfig(info: ["TauUpdateRepository": "owner/repo", "TauUpdatePublicKey": key])
        XCTAssertEqual(signed.publicKey, Data(repeating: 7, count: 32))
        XCTAssertTrue(signed.canInstall)
        XCTAssertFalse(signed.publicKeyInvalid)

        for value in ["${TAU_UPDATE_PUBLIC_KEY}", "abc", Data(repeating: 1, count: 31).base64EncodedString()] {
            let config = TauUpdateConfig(info: ["TauUpdateRepository": "owner/repo", "TauUpdatePublicKey": value])
            XCTAssertNil(config.publicKey, value)
            XCTAssertTrue(config.publicKeyInvalid, value)
            XCTAssertFalse(config.canInstall, value)
        }
    }

    func testEligibility() {
        let off = TauUpdateConfig(info: [:])
        let unsigned = TauUpdateConfig(info: ["TauUpdateRepository": "owner/repo"])
        let signed = TauUpdateConfig(info: ["TauUpdateRepository": "owner/repo", "TauUpdatePublicKey": Data(repeating: 7, count: 32).base64EncodedString()])
        func evaluate(appStore: Bool = false, sparkle: Bool = false, _ config: TauUpdateConfig, release: Bool = true, location: TauInstallLocation = .ok) -> TauUpdateEligibility {
            return TauUpdateEligibility.evaluate(appStore: appStore, sparkle: sparkle, config: config, isRelease: release, location: location)
        }
        XCTAssertEqual(evaluate(off), .off)
        XCTAssertEqual(evaluate(sparkle: true, signed), .off)
        XCTAssertEqual(evaluate(appStore: true, signed), .off)
        XCTAssertEqual(evaluate(signed), .install)
        XCTAssertEqual(evaluate(unsigned), .checkOnly(.untrusted))
        XCTAssertEqual(evaluate(signed, release: false), .checkOnly(.localBuild))
        XCTAssertEqual(evaluate(signed, location: .diskImage), .checkOnly(.location(.diskImage)))
        XCTAssertEqual(evaluate(signed, location: .sharedFolder), .checkOnly(.location(.sharedFolder)))
        XCTAssertEqual(TauUpdateEligibility.evaluate(appStore: false, sparkle: false, config: signed, isRelease: true, location: .ok, systemSupported: false), .checkOnly(.unsupportedSystem))
        XCTAssertFalse(TauUpdateEligibility.isActive(appStore: false, sparkle: false, config: off))
        XCTAssertFalse(TauUpdateEligibility.isActive(appStore: false, sparkle: true, config: unsigned))
        XCTAssertTrue(TauUpdateEligibility.isActive(appStore: false, sparkle: false, config: unsigned))
    }

    func testTagFromLatestRedirect() {
        let config = TauUpdateConfig(info: ["TauUpdateRepository": "Owner/Repo"])
        func target(_ string: String) -> String? {
            return config.tag(fromLatestRedirect: URL(string: string))
        }
        XCTAssertEqual(target("https://github.com/owner/repo/releases/tag/v13.4.0-283670-r3"), "v13.4.0-283670-r3")
        XCTAssertEqual(target("https://github.com/Owner/Repo/releases/tag/v13.2.0-283468"), "v13.2.0-283468")
        XCTAssertNil(target("https://github.com/owner/repo/releases"))
        XCTAssertNil(target("https://github.com/other/repo/releases/tag/v13.4.0-283670"))
        XCTAssertNil(target("http://github.com/owner/repo/releases/tag/v13.4.0-283670"))
        XCTAssertNil(target("https://evil.example/owner/repo/releases/tag/v13.4.0-283670"))
        XCTAssertNil(target("https://github.com:8443/owner/repo/releases/tag/v13.4.0-283670"))
        XCTAssertNil(target("https://github.com/owner/repo/releases/tag/v13.4.0-283670?x=1"))
        XCTAssertNil(target("https://github.com/owner/repo/releases/tag/nightly"))
        XCTAssertNil(target("https://github.com/owner/repo/releases/tag/v13.4.0-283670/extra"))
        XCTAssertNil(config.tag(fromLatestRedirect: nil))
    }

    func testConstructedURLs() {
        let config = TauUpdateConfig(info: ["TauUpdateRepository": "owner/repo"])
        XCTAssertEqual(config.releasePage(tag: "v13.4.0-283670-r3")?.absoluteString, "https://github.com/owner/repo/releases/tag/v13.4.0-283670-r3")
        XCTAssertEqual(config.assetURL(tag: "v13.4.0-283670-r3", name: "SHA256SUMS")?.absoluteString, "https://github.com/owner/repo/releases/download/v13.4.0-283670-r3/SHA256SUMS")
        XCTAssertNil(config.assetURL(tag: "v13.4.0-283670", name: "../x.zip"))
        XCTAssertNil(config.assetURL(tag: "latest", name: "a.zip"))
        XCTAssertNil(TauUpdateConfig(info: [:]).assetURL(tag: "v13.4.0-283670", name: "a.zip"))
    }

    func testRedirectHosts() {
        XCTAssertTrue(TauUpdateRedirect.allows(URL(string: "https://release-assets.githubusercontent.com/x"), hosts: TauUpdateRedirect.downloadHosts))
        XCTAssertTrue(TauUpdateRedirect.allows(URL(string: "https://objects.githubusercontent.com/x"), hosts: TauUpdateRedirect.downloadHosts))
        XCTAssertFalse(TauUpdateRedirect.allows(URL(string: "http://objects.githubusercontent.com/x"), hosts: TauUpdateRedirect.downloadHosts))
        XCTAssertFalse(TauUpdateRedirect.allows(URL(string: "https://example.com/x"), hosts: TauUpdateRedirect.downloadHosts))
        XCTAssertFalse(TauUpdateRedirect.allows(URL(string: "https://objects.githubusercontent.com/x"), hosts: TauUpdateRedirect.checkHosts))
        XCTAssertFalse(TauUpdateRedirect.allows(nil, hosts: TauUpdateRedirect.checkHosts))
    }

    func testParsesSHA256Sums() {
        let a = String(repeating: "a", count: 64)
        let b = String(repeating: "B", count: 64)
        let text = "\(a)  Taugram-13.4.0-283670-arm64.dmg\r\n\(b) *Taugram-13.4.0-283670-arm64.zip\nnot a hash line\n\(a)  ../escape.zip\n\(String(repeating: "g", count: 64))  bad.zip\n\(a)  .hidden.zip\n"
        let sums = TauReleaseAssets.parseSHA256Sums(text)
        XCTAssertEqual(sums?["Taugram-13.4.0-283670-arm64.dmg"], a)
        XCTAssertEqual(sums?["Taugram-13.4.0-283670-arm64.zip"], b.lowercased())
        XCTAssertEqual(sums?.count, 2)
        XCTAssertNil(TauReleaseAssets.parseSHA256Sums("\(a)  same.zip\n\(b)  same.zip\n"))
    }

    func testSelectsZipForArchitecture() {
        let names = [
            "Taugram-13.4.0-283670-arm64.dmg",
            "Taugram-13.4.0-283670-arm64.zip",
            "Taugram-13.4.0-283670-arm64-x86_64.zip",
            "SHA256SUMS",
        ]
        XCTAssertEqual(TauReleaseAssets.selectZip(names: names, arch: "arm64"), "Taugram-13.4.0-283670-arm64.zip")
        XCTAssertEqual(TauReleaseAssets.selectZip(names: names, arch: "x86_64"), "Taugram-13.4.0-283670-arm64-x86_64.zip")
        XCTAssertEqual(TauReleaseAssets.selectZip(names: ["Taugram-13.2.0-283468.zip"], arch: "x86_64"), "Taugram-13.2.0-283468.zip")
        XCTAssertNil(TauReleaseAssets.selectZip(names: ["Taugram-13.4.0-283670-arm64.dmg"], arch: "arm64"))
        XCTAssertNil(TauReleaseAssets.selectZip(names: ["Taugram-13.4.0-283670-arm64.zip"], arch: "x86_64"))
        XCTAssertNil(TauReleaseAssets.selectZip(names: ["A-arm64.zip", "B-arm64.zip"], arch: "arm64"))
        XCTAssertNil(TauReleaseAssets.selectZip(names: ["A.zip", "B.zip"], arch: "arm64"))
    }

    func testSelectsZipForBuildVariant() {
        let names = [
            "Taugram-13.4.0-283670-arm64.dmg",
            "Taugram-13.4.0-283670-arm64.zip",
            "Taugram-13.4.0-283670-arm64-no-dictator.dmg",
            "Taugram-13.4.0-283670-arm64-no-dictator.zip",
            "SHA256SUMS",
        ]
        XCTAssertEqual(TauReleaseAssets.selectZip(names: names, arch: "arm64"), "Taugram-13.4.0-283670-arm64.zip")
        XCTAssertEqual(TauReleaseAssets.selectZip(names: names, arch: "arm64", variant: ""), "Taugram-13.4.0-283670-arm64.zip")
        XCTAssertEqual(TauReleaseAssets.selectZip(names: names, arch: "arm64", variant: "no-dictator"), "Taugram-13.4.0-283670-arm64-no-dictator.zip")
        XCTAssertNil(TauReleaseAssets.selectZip(names: names, arch: "x86_64", variant: "no-dictator"))
        XCTAssertNil(TauReleaseAssets.selectZip(names: ["Taugram-13.4.0-283670-arm64.zip"], arch: "arm64", variant: "no-dictator"))
        XCTAssertNil(TauReleaseAssets.selectZip(names: ["Taugram-13.4.0-283670.zip"], arch: "arm64", variant: "no-dictator"))
        XCTAssertNil(TauReleaseAssets.selectZip(names: ["Taugram-13.4.0-283670-arm64-no-dictator.zip"], arch: "arm64"))
        XCTAssertNil(TauReleaseAssets.selectZip(names: ["Taugram-13.4.0-283670-arm64-other.zip"], arch: "arm64", variant: "no-dictator"))
        XCTAssertEqual(TauReleaseAssets.selectZip(names: ["Taugram-13.4.0-283670-arm64-x86_64-no-dictator.zip", "Taugram-13.4.0-283670-arm64-x86_64.zip"], arch: "x86_64", variant: "no-dictator"), "Taugram-13.4.0-283670-arm64-x86_64-no-dictator.zip")
        XCTAssertNil(TauReleaseAssets.selectZip(names: names, arch: "arm64", variant: "No Dictator"))
        XCTAssertNil(TauReleaseAssets.selectZip(names: names, arch: "arm64", variant: "arm64"))
    }

    func testZipVariantNames() {
        XCTAssertEqual(TauReleaseAssets.variant(ofZip: "Taugram-13.4.0-283670-arm64.zip"), "")
        XCTAssertEqual(TauReleaseAssets.variant(ofZip: "Taugram-13.4.0-283670-arm64-x86_64.zip"), "")
        XCTAssertEqual(TauReleaseAssets.variant(ofZip: "Taugram-13.4.0-283670-arm64-no-dictator.zip"), "no-dictator")
        XCTAssertEqual(TauReleaseAssets.variant(ofZip: "Taugram-13.4.0-283670-x86_64-no-dictator.zip"), "no-dictator")
        XCTAssertEqual(TauReleaseAssets.variant(ofZip: "Taugram-13.4.0-283670-arm64-x86_64-no-dictator.zip"), "no-dictator")
        XCTAssertNil(TauReleaseAssets.variant(ofZip: "Taugram-13.2.0-283468.zip"))
        XCTAssertNil(TauReleaseAssets.variant(ofZip: "Taugram-13.4.0-283670-arm64.dmg"))
        XCTAssertEqual(TauReleaseAssets.zipName(base: "Taugram-13.4.0-283670-arm64", variant: ""), "Taugram-13.4.0-283670-arm64.zip")
        XCTAssertEqual(TauReleaseAssets.zipName(base: "Taugram-13.4.0-283670-arm64", variant: "no-dictator"), "Taugram-13.4.0-283670-arm64-no-dictator.zip")
        for value in ["no-dictator", "lite", "v2"] {
            XCTAssertTrue(TauReleaseAssets.isValidVariant(value), value)
        }
        for value in ["", "-x", "x-", "a--b", "No", "a b", "a.b", "arm64", "universal", "x86_64", "lite-arm64", "arm64-lite", "a-universal-b", String(repeating: "a", count: 33)] {
            XCTAssertFalse(TauReleaseAssets.isValidVariant(value), value)
        }
    }

    func testConfigBuildVariant() {
        let key = "4aR8GHDObX5D4gQrHCd+0w8qsWkuxlWs/xImpf9iRV8="
        let standard = TauUpdateConfig(info: ["TauUpdateRepository": "owner/repo", "TauUpdatePublicKey": key])
        let empty = TauUpdateConfig(info: ["TauUpdateRepository": "owner/repo", "TauUpdatePublicKey": key, "TauBuildVariant": ""])
        let variant = TauUpdateConfig(info: ["TauUpdateRepository": "owner/repo", "TauUpdatePublicKey": key, "TauBuildVariant": "no-dictator"])
        let invalid = TauUpdateConfig(info: ["TauUpdateRepository": "owner/repo", "TauUpdatePublicKey": key, "TauBuildVariant": "$(TAU_BUILD_VARIANT)"])
        XCTAssertEqual(standard.variant, "")
        XCTAssertEqual(standard, empty)
        XCTAssertEqual(variant.variant, "no-dictator")
        XCTAssertNotEqual(standard, variant)
        XCTAssertTrue(variant.canInstall)
        XCTAssertTrue(invalid.variantInvalid)
        XCTAssertFalse(invalid.canInstall)
        XCTAssertNotEqual(invalid, standard)
    }

    func testParsesSigningIdentities() {
        let output = """
          1) 0123456789ABCDEF0123456789ABCDEF01234567 "Taugram Local Signing"
          2) 89abcdef0123456789abcdef0123456789abcdef "Apple Development: Someone (TEAM123456)"
          3) 0123456789ABCDEF0123456789ABCDEF01234567 "Taugram Local Signing"
          4) 0123 "Broken"
             3 valid identities found
        """
        XCTAssertEqual(TauResign.parseIdentities(output), [
            TauSigningIdentity(sha1: "0123456789ABCDEF0123456789ABCDEF01234567", name: "Taugram Local Signing"),
            TauSigningIdentity(sha1: "89ABCDEF0123456789ABCDEF0123456789ABCDEF", name: "Apple Development: Someone (TEAM123456)"),
        ])
        XCTAssertEqual(TauResign.parseIdentities("     0 valid identities found"), [])
        XCTAssertEqual(TauResign.parseIdentities(""), [])
    }

    func testResignDecision() {
        let sha1 = "0123456789ABCDEF0123456789ABCDEF01234567"
        let local = [TauSigningIdentity(sha1: sha1, name: "Taugram Local Signing")]
        XCTAssertEqual(TauResign.decide(running: .certificate(sha1), candidateMatchesRunning: false, identities: local), .resign(sha1))
        XCTAssertEqual(TauResign.decide(running: .certificate(sha1.lowercased()), candidateMatchesRunning: false, identities: local), .resign(sha1))
        XCTAssertEqual(TauResign.decide(running: .certificate(sha1), candidateMatchesRunning: true, identities: local), .keep)
        XCTAssertEqual(TauResign.decide(running: .certificate(sha1), candidateMatchesRunning: false, identities: []), .skip)
        XCTAssertEqual(TauResign.decide(running: .certificate("89ABCDEF0123456789ABCDEF0123456789ABCDEF"), candidateMatchesRunning: false, identities: local), .skip)
        XCTAssertEqual(TauResign.decide(running: .certificate("not-a-hash"), candidateMatchesRunning: false, identities: local), .skip)
        XCTAssertEqual(TauResign.decide(running: .adHoc, candidateMatchesRunning: false, identities: local), .keep)
        XCTAssertEqual(TauResign.decide(running: .team("TEAM123456"), candidateMatchesRunning: false, identities: local), .keep)
        XCTAssertEqual(TauResign.decide(running: .unknown, candidateMatchesRunning: false, identities: local), .keep)
        XCTAssertTrue(TauResign.needsIdentities(running: .certificate(sha1), candidateMatchesRunning: false))
        XCTAssertFalse(TauResign.needsIdentities(running: .certificate(sha1), candidateMatchesRunning: true))
        XCTAssertFalse(TauResign.needsIdentities(running: .adHoc, candidateMatchesRunning: false))
        XCTAssertFalse(TauResign.needsIdentities(running: .team("TEAM123456"), candidateMatchesRunning: false))
    }

    func testResignSigningOrder() {
        let paths = [
            "Contents",
            "Contents/MacOS/Taugram",
            "Contents/Info.plist",
            "Contents/Frameworks/libswift_Concurrency.dylib",
            "Contents/Frameworks/Sparkle.framework",
            "Contents/Frameworks/Sparkle.framework/Versions/B/Autoupdate",
            "Contents/Frameworks/Sparkle.framework/Versions/B/Updater.app",
            "Contents/XPCServices/TaugramSpeech.xpc",
            "Contents/PlugIns/TelegramShare.appex",
            "Contents/Resources/en.lproj",
            "Contents/Resources/script.sh",
            "Contents/Resources/../evil.dylib",
        ]
        XCTAssertEqual(TauResign.signingOrder(paths), [
            "Contents/Frameworks/Sparkle.framework/Versions/B/Autoupdate",
            "Contents/Frameworks/Sparkle.framework/Versions/B/Updater.app",
            "Contents/Frameworks/Sparkle.framework",
            "Contents/Frameworks/libswift_Concurrency.dylib",
            "Contents/PlugIns/TelegramShare.appex",
            "Contents/XPCServices/TaugramSpeech.xpc",
        ])
        XCTAssertEqual(TauResign.codesignArguments(identity: "0123456789ABCDEF0123456789ABCDEF01234567", path: "/tmp/Taugram.app"), [
            "--force", "--sign", "0123456789ABCDEF0123456789ABCDEF01234567", "--timestamp=none",
            "--preserve-metadata=identifier,entitlements,flags,runtime", "/tmp/Taugram.app",
        ])
    }

    private static func trusted(_ path: String) -> TauFolderInfo? {
        if path == "/Applications" {
            return TauFolderInfo(owner: 0, group: 80, permissions: 0o775, acl: "drwxrwxr-x  root  admin  /Applications\n 0: group:everyone deny delete")
        }
        return TauFolderInfo(owner: 0, group: 0, permissions: 0o755, acl: "drwxr-xr-x  x  y  /p")
    }

    private func check(_ path: String, writable: Bool = true, ownership: Bool = true, folder: @escaping (String) -> TauFolderInfo? = TauUpdateCoreTests.trusted) -> TauInstallLocation {
        return TauInstallLocation.check(appPath: path, canonicalPath: path, user: 501, isWritable: { _ in writable }, ownershipEnforced: { _ in ownership }, folder: folder)
    }

    func testInstallLocation() {
        let user = 501
        let trusted = TauUpdateCoreTests.trusted
        XCTAssertEqual(check("/Applications/Taugram.app"), .ok)
        XCTAssertEqual(check("/Volumes/Taugram/Taugram.app"), .diskImage)
        XCTAssertEqual(check("/private/var/folders/x/AppTranslocation/ABC/d/Taugram.app"), .translocated)
        XCTAssertEqual(check("/usr/local/bin/taugram"), .notBundle)
        XCTAssertEqual(check("/Applications/Taugram.app", writable: false), .notWritable)
        XCTAssertEqual(check("/Applications/Taugram.app", ownership: false), .sharedFolder)
        XCTAssertEqual(TauInstallLocation.check(appPath: "/Applications/Taugram.app", canonicalPath: nil, user: user, isWritable: { _ in true }, ownershipEnforced: { _ in true }, folder: trusted), .sharedFolder)
        XCTAssertEqual(check("/tmp/Taugram.app", folder: { path in
            path == "/tmp" ? TauFolderInfo(owner: 0, group: 0, permissions: 0o1777, acl: "drwxr-xr-x  x  y  /p") : trusted(path)
        }), .sharedFolder)
        XCTAssertEqual(check("/Users/Shared/Apps/Taugram.app", folder: { path in
            path == "/Users/Shared" ? TauFolderInfo(owner: 0, group: 0, permissions: 0o1777, acl: "drwxr-xr-x  x  y  /p") : TauFolderInfo(owner: user, group: 20, permissions: 0o755, acl: "drwxr-xr-x  x  y  /p")
        }), .sharedFolder)
        XCTAssertEqual(check("/Applications/Taugram.app", folder: { _ in nil }), .sharedFolder)
    }

    func testTrustedFolderPolicy() {
        let user = 501
        XCTAssertTrue(TauInstallLocation.isTrustedFolder(TauFolderInfo(owner: user, group: 20, permissions: 0o755, acl: "drwxr-xr-x  x  y  /p"), user: user))
        XCTAssertTrue(TauInstallLocation.isTrustedFolder(TauFolderInfo(owner: 0, group: 80, permissions: 0o775, acl: "drwxr-xr-x  x  y  /p"), user: user))
        XCTAssertFalse(TauInstallLocation.isTrustedFolder(TauFolderInfo(owner: 502, group: 20, permissions: 0o755, acl: "drwxr-xr-x  x  y  /p"), user: user))
        XCTAssertFalse(TauInstallLocation.isTrustedFolder(TauFolderInfo(owner: user, group: 20, permissions: 0o775, acl: "drwxr-xr-x  x  y  /p"), user: user))
        XCTAssertFalse(TauInstallLocation.isTrustedFolder(TauFolderInfo(owner: user, group: 20, permissions: 0o757, acl: "drwxr-xr-x  x  y  /p"), user: user))
        XCTAssertFalse(TauInstallLocation.isTrustedFolder(TauFolderInfo(owner: user, group: 20, permissions: 0o755, acl: "drwxr-xr-x+ 3 me staff 96 Dec 9 x\n 0: user:other allow add_file,delete_child"), user: user))
        XCTAssertFalse(TauInstallLocation.isTrustedFolder(TauFolderInfo(owner: user, group: 20, permissions: 0o755, acl: "drwxr-xr-x+ 3 me staff 96 Dec 9 x\n 0: group:staff allow list,search"), user: user))
        XCTAssertTrue(TauInstallLocation.isTrustedFolder(TauFolderInfo(owner: user, group: 20, permissions: 0o755, acl: "drwxr-xr-x+ 3 me staff 96 Dec 9 x\n 0: group:everyone deny delete"), user: user))
        XCTAssertFalse(TauInstallLocation.isTrustedFolder(TauFolderInfo(owner: user, group: 20, permissions: 0o755, acl: ""), user: user))
        XCTAssertFalse(TauInstallLocation.isTrustedFolder(TauFolderInfo(owner: user, group: 20, permissions: 0o755, acl: "drwxr-xr-x+ 3 me staff 96 Dec 9 x\n 0: user:other inherited allow write"), user: user))
        XCTAssertFalse(TauInstallLocation.isTrustedFolder(TauFolderInfo(owner: user, group: 20, permissions: 0o755, acl: "drwxr-xr-x+ 3 me staff 96 Dec 9 x\n garbage"), user: user))
    }

    func testAclEntriesAndPrivateStage() {
        let entries = TauInstallLocation.aclEntries("drwx------+ 2 me staff 64 Dec 9 10:00 .Taugram-update-1\n 0: group:everyone deny delete\n 1: user:other allow write,chown,file_inherit\n")
        XCTAssertEqual(entries?.count, 2)
        XCTAssertEqual(entries?[0], TauInstallLocation.AclEntry(allow: false, rights: ["delete"]))
        XCTAssertEqual(entries?[1].allow, true)
        XCTAssertEqual(entries?[1].rights.contains("chown"), true)
        XCTAssertEqual(TauInstallLocation.aclEntries("drwxr-xr-x  2 me staff 64 Dec 9 10:00 /x")?.isEmpty, true)
        XCTAssertNil(TauInstallLocation.aclEntries(""))
        XCTAssertNil(TauInstallLocation.aclEntries("drwx------+ 2 me staff 64 x\n 1: user:other allow write"))

        let user = 501
        XCTAssertTrue(TauInstallLocation.isPrivateStage(TauFolderInfo(owner: user, group: 80, permissions: 0o700, acl: "drwx------  2 me admin 64 x"), user: user))
        XCTAssertFalse(TauInstallLocation.isPrivateStage(TauFolderInfo(owner: user, group: 80, permissions: 0o700, acl: "drwx------+ 2 me admin 64 x\n 0: group:everyone deny delete"), user: user))
        XCTAssertFalse(TauInstallLocation.isPrivateStage(TauFolderInfo(owner: user, group: 80, permissions: 0o750, acl: "drwxr-xr-x  x  y  /p"), user: user))
        XCTAssertFalse(TauInstallLocation.isPrivateStage(TauFolderInfo(owner: 0, group: 80, permissions: 0o700, acl: "drwxr-xr-x  x  y  /p"), user: user))
    }

    func testOwnershipFlag() {
        XCTAssertTrue(TauInstallLocation.isOwnershipEnforced(mountFlags: 0))
        XCTAssertFalse(TauInstallLocation.isOwnershipEnforced(mountFlags: UInt32(MNT_IGNORE_OWNERSHIP)))
    }

    func testAncestors() {
        XCTAssertEqual(TauInstallLocation.ancestors(of: "/Users/me/Applications"), ["/Users/me/Applications", "/Users/me", "/Users", "/"])
        XCTAssertEqual(TauInstallLocation.ancestors(of: "/"), ["/"])
    }

    func testExtractedTreeLimits() {
        XCTAssertTrue(TauExtractedTree(files: 10, bytes: 1000).isWithinLimits)
        XCTAssertFalse(TauExtractedTree(files: TauExtractedTree.maxFiles + 1, bytes: 0).isWithinLimits)
        XCTAssertFalse(TauExtractedTree(files: 1, bytes: TauExtractedTree.maxBytes + 1).isWithinLimits)
    }

    func testStageCleanupDecision() {
        let candidate = TauFileIdentity(device: 1, inode: 42)
        let other = TauFileIdentity(device: 1, inode: 7)
        let staged = TauSwap.Marker(stage: "/Applications/.Taugram-update-AB12", destination: "/Applications/Taugram.app", candidate: candidate, phase: .staged)
        let exchanging = TauSwap.Marker(stage: "/Applications/.Taugram-update-AB12", destination: "/Applications/Taugram.app", candidate: candidate, phase: .exchanging, exchangedAfter: 1000)
        XCTAssertEqual(TauSwap.cleanup(marker: exchanging, runningPath: "/Applications/Taugram.app", runningIdentity: candidate, runningStart: 1000), .removeStage)
        let drifted = TauFileIdentity(device: 2, inode: 42)
        XCTAssertEqual(TauSwap.cleanup(marker: exchanging, runningPath: "/Applications/Taugram.app", runningIdentity: drifted, runningStart: 1000), .removeStage)
        XCTAssertEqual(TauSwap.cleanup(marker: exchanging, runningPath: "/Applications/Taugram.app", runningIdentity: drifted, runningStart: 999), .keep)
        XCTAssertEqual(TauSwap.cleanup(marker: exchanging, runningPath: "/Applications/Taugram.app", runningIdentity: nil, runningStart: 2000), .keep)
        XCTAssertEqual(TauSwap.cleanup(marker: exchanging, runningPath: "/Applications/Taugram.app", runningIdentity: candidate, runningStart: 999), .keep)
        XCTAssertEqual(TauSwap.cleanup(marker: exchanging, runningPath: "/Applications/Taugram.app", runningIdentity: candidate, runningStart: nil), .keep)
        XCTAssertEqual(TauSwap.cleanup(marker: exchanging, runningPath: "/Applications/Taugram.app", runningIdentity: other, runningStart: 2000), .keep)
        XCTAssertEqual(TauSwap.cleanup(marker: staged, runningPath: "/Applications/Taugram.app", runningIdentity: other, runningStart: nil), .removeStage)
        XCTAssertEqual(TauSwap.cleanup(marker: exchanging, runningPath: "/Users/me/Applications/Taugram.app", runningIdentity: candidate, runningStart: 2000), .ignore)
        XCTAssertEqual(exchanging.text.flatMap(TauSwap.Marker.init), exchanging)
        XCTAssertEqual(staged.text.flatMap(TauSwap.Marker.init), staged)
        let pending = TauSwap.Marker(stage: "/Applications/.Taugram-update-AB12", destination: "/Applications/Taugram.app", candidate: candidate, phase: .exchanging, exchangedAfter: Int.max)
        XCTAssertEqual(pending.text.flatMap(TauSwap.Marker.init), pending)
        XCTAssertEqual(TauSwap.cleanup(marker: pending, runningPath: "/Applications/Taugram.app", runningIdentity: candidate, runningStart: 2000), .keep)
        XCTAssertNil(TauSwap.Marker(stage: "/Applications/.Taugram-update-AB12", destination: "/Applications/Tau\ngram.app", candidate: candidate, phase: .staged).text)
        XCTAssertNil(TauSwap.Marker("relative\n/Applications/Taugram.app\n1\n42\nstaged\n0\n"))
        XCTAssertNil(TauSwap.Marker("/x\n/y\n1\n"))
        XCTAssertNil(TauSwap.Marker("/x\n/y\n1\n42\ndone\n0\n"))
        XCTAssertNil(TauSwap.Marker("/x\n/y\n1\n42\nstaged\n"))
        XCTAssertEqual(TauSwap.Marker.exchangeTime(now: Date(timeIntervalSince1970: 1000.7)), 1002)
        XCTAssertFalse(TauSwap.isBundleName("Tau\ngram.app"))
        XCTAssertEqual(TauSwap.elapsedSeconds("   01:05\n"), 65)
        XCTAssertEqual(TauSwap.elapsedSeconds("02:00:05"), 7205)
        XCTAssertEqual(TauSwap.elapsedSeconds("3-00:00:01"), 259201)
        XCTAssertNil(TauSwap.elapsedSeconds("1:-5"))
        XCTAssertNil(TauSwap.elapsedSeconds("99:99"))
        XCTAssertNil(TauSwap.elapsedSeconds(""))
        XCTAssertNil(TauSwap.elapsedSeconds("1:61"))
        XCTAssertNil(TauSwap.elapsedSeconds("abc"))
        XCTAssertEqual(TauSwap.isStageName(".Taugram-update-AB12"), true)
        XCTAssertEqual(TauSwap.isStageName(".Taugram-update-"), false)
        XCTAssertTrue(TauSwap.isBundleName("Taugram.app"))
        for name in ["old.app", ".x.app", "-x.app", "a/b.app", "Taugram", ".app"] {
            XCTAssertFalse(TauSwap.isBundleName(name), name)
        }
    }

    func testStaleMarkerRecovery() {
        let app = "/Applications/Taugram.app"
        let stage = "/Applications/.Taugram-update-3720FAE9EFC4"
        let own = TauFolderInfo(owner: 501, group: 20, permissions: 0o700, acl: "drwx------  3 me  admin  96 Dec 18 10:00 \(stage)\n")
        let swapped: (String) -> (info: TauFolderInfo, entries: [String])? = { _ in (info: own, entries: [TauSwap.oldName]) }
        let unpacked: (String) -> (info: TauFolderInfo, entries: [String])? = { _ in (info: own, entries: ["Taugram.app"]) }
        func pending(_ stage: String, phase: TauSwap.Phase = .exchanging, after: Int = 1000) -> String? {
            return TauSwap.Marker(stage: stage, destination: "/Applications/Taugram.app", candidate: TauFileIdentity(device: 16777233, inode: 799110550), phase: phase, exchangedAfter: after).text
        }
        XCTAssertEqual(TauSwap.staleMarker(pending(stage), destination: app, user: 501, inspect: swapped), .removeStage(stage))
        XCTAssertEqual(TauSwap.staleMarker(pending(stage, after: Int.max), destination: app, user: 501, inspect: unpacked), .removeStage(stage))
        XCTAssertEqual(TauSwap.staleMarker(pending(stage, phase: .staged), destination: app, user: 501, inspect: unpacked), .removeStage(stage))
        XCTAssertEqual(TauSwap.staleMarker(pending(stage), destination: app, user: 501, inspect: { _ in (info: own, entries: []) }), .removeStage(stage))
        XCTAssertEqual(TauSwap.staleMarker(pending(stage), destination: app, user: 501, inspect: { _ in nil }), .removeMarker)
        XCTAssertEqual(TauSwap.staleMarker(nil, destination: app, user: 501, inspect: swapped), .removeMarker)
        XCTAssertEqual(TauSwap.staleMarker("garbage", destination: app, user: 501, inspect: swapped), .removeMarker)
        XCTAssertEqual(TauSwap.staleMarker(pending(stage), destination: "/Users/me/Applications/Taugram.app", user: 501, inspect: swapped), .removeMarker)
        XCTAssertEqual(TauSwap.staleMarker(pending(stage), destination: app, user: 502, inspect: swapped), .removeMarker)
        let shared = TauFolderInfo(owner: 501, group: 20, permissions: 0o755, acl: own.acl)
        XCTAssertEqual(TauSwap.staleMarker(pending(stage), destination: app, user: 501, inspect: { _ in (info: shared, entries: [TauSwap.oldName]) }), .removeMarker)
        XCTAssertEqual(TauSwap.staleMarker(pending(stage), destination: app, user: 501, inspect: { _ in (info: own, entries: ["notes.txt"]) }), .removeMarker)
        XCTAssertEqual(TauSwap.staleMarker(pending(stage), destination: app, user: 501, inspect: { _ in (info: own, entries: [TauSwap.oldName, "Taugram.app"]) }), .removeMarker)
        for other in ["/Users/me/.Taugram-update-3720FAE9EFC4", "/Applications/.Taugram-update-backup", "/Applications/.Taugram-update-3720fae9efc4", "/Applications/Other.app", "/Applications/x/../.Taugram-update-3720FAE9EFC4"] {
            XCTAssertEqual(TauSwap.staleMarker(pending(other), destination: app, user: 501, inspect: swapped), .removeMarker, other)
        }
        var inspected = false
        XCTAssertEqual(TauSwap.staleMarker(pending(stage + "/"), destination: app, user: 501, inspect: { _ in inspected = true; return (info: own, entries: []) }), .removeMarker)
        XCTAssertEqual(TauSwap.staleMarker(pending("/Applications//.Taugram-update-3720FAE9EFC4"), destination: app, user: 501, inspect: { _ in inspected = true; return (info: own, entries: []) }), .removeMarker)
        XCTAssertFalse(inspected)
        XCTAssertTrue(TauSwap.isGeneratedStageName(".Taugram-update-3720FAE9EFC4"))
        XCTAssertFalse(TauSwap.isGeneratedStageName(".Taugram-update-AB12"))
    }

    private func temporaryDirectory() throws -> URL {
        let url = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true).appendingPathComponent("tau-update-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true, attributes: nil)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: url)
        }
        return url
    }

    private func makeBundle(_ url: URL, marker: String) throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true, attributes: nil)
        try marker.write(to: url.appendingPathComponent("marker"), atomically: true, encoding: .utf8)
    }

    private func marker(_ url: URL) -> String? {
        return try? String(contentsOf: url.appendingPathComponent("marker"), encoding: .utf8)
    }

    func testStageCommitSwapsAtomicallyAndKeepsOldBundle() throws {
        let root = try temporaryDirectory()
        let destination = root.appendingPathComponent("Taugram.app")
        try makeBundle(destination, marker: "old")
        let launch = TauFileIdentity(path: destination.path)
        guard let stage = TauStage.create(in: root.path, suffix: "TEST1") else {
            return XCTFail("stage")
        }
        XCTAssertTrue(stage.isIntact)
        XCTAssertEqual(((try FileManager.default.attributesOfItem(atPath: stage.path))[.posixPermissions] as? NSNumber)?.intValue, 0o700)
        XCTAssertNil(TauStage.create(in: root.path, suffix: "TEST1"))
        try makeBundle(URL(fileURLWithPath: stage.path).appendingPathComponent("Taugram.app"), marker: "new")
        guard let candidate = stage.identity(of: "Taugram.app") else {
            return XCTFail("candidate")
        }
        guard let launch = launch else {
            return XCTFail("launch")
        }
        XCTAssertTrue(stage.commit(name: "Taugram.app", candidate: candidate, destination: destination.path, expected: launch))
        XCTAssertEqual(marker(destination), "new")
        XCTAssertEqual(marker(URL(fileURLWithPath: stage.path).appendingPathComponent("old.app")), "old")
        XCTAssertFalse(FileManager.default.fileExists(atPath: URL(fileURLWithPath: stage.path).appendingPathComponent("Taugram.app").path))
    }

    func testStageCommitRefusesChangedDestinationOrCandidate() throws {
        let root = try temporaryDirectory()
        let destination = root.appendingPathComponent("Taugram.app")
        try makeBundle(destination, marker: "old")
        guard let stage = TauStage.create(in: root.path, suffix: "TEST2") else {
            return XCTFail("stage")
        }
        let candidateURL = URL(fileURLWithPath: stage.path).appendingPathComponent("Taugram.app")
        try makeBundle(candidateURL, marker: "new")
        guard let candidate = stage.identity(of: "Taugram.app") else {
            return XCTFail("candidate")
        }
        XCTAssertFalse(stage.commit(name: "Taugram.app", candidate: candidate, destination: destination.path, expected: TauFileIdentity(device: -1, inode: -1)))
        XCTAssertEqual(marker(destination), "old")

        try FileManager.default.moveItem(at: candidateURL, to: root.appendingPathComponent("kept.app"))
        try makeBundle(candidateURL, marker: "swapped")
        let launch = TauFileIdentity(path: destination.path)!
        XCTAssertFalse(stage.commit(name: "Taugram.app", candidate: candidate, destination: destination.path, expected: launch))
        XCTAssertEqual(marker(destination), "old")

        guard let replacement = stage.identity(of: "Taugram.app") else {
            return XCTFail("replacement")
        }
        XCTAssertNotEqual(replacement, candidate)
        XCTAssertFalse(stage.commit(name: "Taugram.app", candidate: replacement, destination: root.appendingPathComponent("Missing.app").path, expected: launch))
        XCTAssertEqual(marker(candidateURL), "swapped")
        XCTAssertTrue(stage.commit(name: "Taugram.app", candidate: replacement, destination: destination.path, expected: launch))
    }

    func testStageCommitUsesTheOpenedDirectoryEvenIfItsEntryIsReplaced() throws {
        let root = try temporaryDirectory()
        let destination = root.appendingPathComponent("Taugram.app")
        try makeBundle(destination, marker: "old")
        guard let stage = TauStage.create(in: root.path, suffix: "TEST3") else {
            return XCTFail("stage")
        }
        try makeBundle(URL(fileURLWithPath: stage.path).appendingPathComponent("Taugram.app"), marker: "verified")
        guard let candidate = stage.identity(of: "Taugram.app") else {
            return XCTFail("candidate")
        }
        let moved = root.appendingPathComponent("moved-stage")
        try FileManager.default.moveItem(atPath: stage.path, toPath: moved.path)
        try makeBundle(URL(fileURLWithPath: stage.path).appendingPathComponent("Taugram.app"), marker: "attacker")
        XCTAssertFalse(stage.isIntact)
        XCTAssertTrue(stage.commit(name: "Taugram.app", candidate: candidate, destination: destination.path, expected: TauFileIdentity(path: destination.path)!))
        XCTAssertEqual(marker(destination), "verified")
        XCTAssertEqual(marker(moved.appendingPathComponent("old.app")), "old")
    }

    private func runScript(pid: Int32, app: String, open: String, wait: Int) throws -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = TauSwap.arguments(pid: pid, app: app, open: open, wait: wait, delay: 0)
        try process.run()
        process.waitUntilExit()
        return process.terminationStatus
    }

    private func exitedPid() throws -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/true")
        try process.run()
        process.waitUntilExit()
        return process.processIdentifier
    }

    func testHandoffScriptOpensAfterTheAppExits() throws {
        let root = try temporaryDirectory()
        let app = root.appendingPathComponent("Taugram.app")
        try makeBundle(app, marker: "new")
        let delayed = Process()
        delayed.executableURL = URL(fileURLWithPath: "/bin/sh")
        delayed.arguments = TauSwap.arguments(pid: try exitedPid(), app: app.path, open: "/usr/bin/true", wait: 1)
        let started = Date()
        try delayed.run()
        delayed.waitUntilExit()
        XCTAssertEqual(delayed.terminationStatus, 0)
        XCTAssertGreaterThanOrEqual(Date().timeIntervalSince(started), Double(TauSwap.relaunchDelay))
        XCTAssertGreaterThanOrEqual(TauSwap.relaunchDelay, 4)
        XCTAssertEqual(try runScript(pid: try exitedPid(), app: app.path, open: "/usr/bin/true", wait: 1), 0)
        XCTAssertEqual(try runScript(pid: try exitedPid(), app: app.path, open: "/usr/bin/false", wait: 1), 1)
        XCTAssertEqual(try runScript(pid: try exitedPid(), app: root.appendingPathComponent("Missing.app").path, open: "/usr/bin/true", wait: 1), 1)
    }

    func testStripsQuarantineFromTheUnpackedBundleOnly() throws {
        let root = try temporaryDirectory()
        let app = root.appendingPathComponent("Taugram.app")
        try makeBundle(app, marker: "new")
        let macOS = app.appendingPathComponent("Contents/MacOS", isDirectory: true)
        try FileManager.default.createDirectory(at: macOS, withIntermediateDirectories: true, attributes: nil)
        try Data("binary".utf8).write(to: macOS.appendingPathComponent("Taugram"))
        let outside = root.appendingPathComponent("outside")
        try Data("outside".utf8).write(to: outside)
        try FileManager.default.createSymbolicLink(at: app.appendingPathComponent("Contents/Link"), withDestinationURL: outside)
        let value = "00c1;00000000;Taugram;"
        var paths = [app.path, outside.path]
        for case let url as URL in FileManager.default.enumerator(at: app, includingPropertiesForKeys: nil, options: [])! where url.lastPathComponent != "Link" {
            paths.append(url.path)
        }
        XCTAssertEqual(paths.count, 6)
        for path in paths {
            XCTAssertEqual(setxattr(path, TauQuarantine.attribute, value, value.utf8.count, 0, XATTR_NOFOLLOW), 0, path)
            XCTAssertTrue(TauQuarantine.isQuarantined(path), path)
        }

        XCTAssertTrue(TauQuarantine.strip(app))
        for path in paths where path != outside.path {
            XCTAssertFalse(TauQuarantine.isQuarantined(path), path)
        }
        XCTAssertTrue(TauQuarantine.isQuarantined(outside.path))
        XCTAssertTrue(TauQuarantine.strip(app))
    }

    func testHandoffScriptGivesUpWhileTheAppIsStillRunning() throws {
        let root = try temporaryDirectory()
        let app = root.appendingPathComponent("Taugram.app")
        try makeBundle(app, marker: "new")
        let started = Date()
        XCTAssertEqual(try runScript(pid: ProcessInfo.processInfo.processIdentifier, app: app.path, open: "/usr/bin/true", wait: 1), 2)
        XCTAssertLessThan(Date().timeIntervalSince(started), 10)
        XCTAssertTrue(FileManager.default.fileExists(atPath: app.path))
    }
}
