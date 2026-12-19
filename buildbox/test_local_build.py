import os
from pathlib import Path
import plistlib
import shutil
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parent.parent
TAUGRAM_CI = ROOT / "scripts/taugram-ci.sh"
BUILDBOX = ROOT / "buildbox"


class LocalBuildTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)

    def make_repo_copy(self):
        repo = self.root / "repo"
        (repo / "scripts").mkdir(parents=True)
        (repo / "buildbox").mkdir(parents=True)
        (repo / "Telegram-Mac/Telegram-Mac").mkdir(parents=True)
        shutil.copy2(TAUGRAM_CI, repo / "scripts/taugram-ci.sh")
        (repo / "Telegram-Mac/Info.plist").write_bytes(plistlib.dumps({
            "CFBundleIdentifier": "com.kidzyaka.taugram",
            "CFBundleExecutable": "Taugram",
            "CFBundleShortVersionString": "13.4.0",
            "CFBundleVersion": "283670",
        }))
        (repo / "Telegram-Mac/Telegram-Mac.entitlements").write_bytes(plistlib.dumps({}))
        return repo

    def make_macho_app(self, app_path, version="13.4.0", build="283670"):
        contents = app_path / "Contents"
        macos = contents / "MacOS"
        macos.mkdir(parents=True, exist_ok=True)
        src = self.root / "main.c"
        src.write_text("int main(void) { return 0; }\n")
        exe = macos / "Taugram"
        subprocess.run(["clang", "-arch", "arm64", str(src), "-o", str(exe)], check=True, capture_output=True)
        (contents / "Info.plist").write_bytes(plistlib.dumps({
            "CFBundleIdentifier": "com.kidzyaka.taugram",
            "CFBundleExecutable": "Taugram",
            "CFBundleShortVersionString": version,
            "CFBundleVersion": build,
            "CFBundlePackageType": "APPL",
        }))
        return exe

    def test_taugram_ci_bash_syntax(self):
        result = subprocess.run(["bash", "-n", str(TAUGRAM_CI)], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_prepare_secrets_cases(self):
        repo = self.make_repo_copy()
        secrets = repo / "Telegram-Mac/secrets.xcconfig"
        base_env = {k: v for k, v in os.environ.items() if k not in ("TELEGRAM_API_ID", "TELEGRAM_API_HASH", "REQUIRE_REAL_SECRETS") and not k.startswith("TAU_")}

        r1 = subprocess.run(
            ["bash", "scripts/taugram-ci.sh", "prepare-secrets"],
            cwd=repo,
            env=dict(base_env, CI="true", TELEGRAM_API_ID="12345", TELEGRAM_API_HASH="0123456789abcdef0123456789abcdef"),
            capture_output=True, text=True,
        )
        self.assertEqual(r1.returncode, 0, r1.stderr)
        self.assertEqual(secrets.read_text(), "TAU_API_ID = 12345\nTAU_API_HASH = 0123456789abcdef0123456789abcdef\n")

        r_update = subprocess.run(
            ["bash", "scripts/taugram-ci.sh", "prepare-secrets"],
            cwd=repo,
            env=dict(base_env, CI="true", TELEGRAM_API_ID="12345", TELEGRAM_API_HASH="0123456789abcdef0123456789abcdef",
                     TAU_UPDATE_REPO="owner/repo", TAU_RELEASE_TAG="v13.4.0-283670-r4",
                     TAU_UPDATE_PUBLIC_KEY="4aR8GHDObX5D4gQrHCd+0w8qsWkuxl//xImpf9iRV8A="),
            capture_output=True, text=True,
        )
        self.assertEqual(r_update.returncode, 0, r_update.stderr)
        self.assertEqual(secrets.read_text(), "TAU_API_ID = 12345\nTAU_API_HASH = 0123456789abcdef0123456789abcdef\n"
                         "TAU_UPDATE_REPO = owner/repo\nTAU_RELEASE_TAG = v13.4.0-283670-r4\n"
                         "TAU_UPDATE_PUBLIC_KEY = 4aR8GHDObX5D4gQrHCd+0w8qsWkuxl/$()/$()xImpf9iRV8A=\n")

        r_variant = subprocess.run(
            ["bash", "scripts/taugram-ci.sh", "prepare-secrets"],
            cwd=repo,
            env=dict(base_env, CI="true", TELEGRAM_API_ID="12345", TELEGRAM_API_HASH="0123456789abcdef0123456789abcdef",
                     TAU_UPDATE_REPO="owner/repo", TAU_RELEASE_TAG="v13.4.0-283670-r5",
                     TAU_UPDATE_PUBLIC_KEY="4aR8GHDObX5D4gQrHCd+0w8qsWkuxl//xImpf9iRV8A=", TAU_BUILD_VARIANT="no-dictator"),
            capture_output=True, text=True,
        )
        self.assertEqual(r_variant.returncode, 0, r_variant.stderr)
        self.assertEqual(secrets.read_text(), "TAU_API_ID = 12345\nTAU_API_HASH = 0123456789abcdef0123456789abcdef\n"
                         "TAU_UPDATE_REPO = owner/repo\nTAU_RELEASE_TAG = v13.4.0-283670-r5\n"
                         "TAU_UPDATE_PUBLIC_KEY = 4aR8GHDObX5D4gQrHCd+0w8qsWkuxl/$()/$()xImpf9iRV8A=\n"
                         "TAU_BUILD_VARIANT = no-dictator\n")

        for bad_variant in ("No-Dictator", "-x", "x-", "a--b", "a b", "a/b", "lite-arm64", "universal"):
            r_bad_variant = subprocess.run(
                ["bash", "scripts/taugram-ci.sh", "prepare-secrets"],
                cwd=repo,
                env=dict(base_env, CI="true", TELEGRAM_API_ID="12345", TELEGRAM_API_HASH="0123456789abcdef0123456789abcdef",
                         TAU_BUILD_VARIANT=bad_variant),
                capture_output=True, text=True,
            )
            self.assertNotEqual(r_bad_variant.returncode, 0, bad_variant)

        r_bad = subprocess.run(
            ["bash", "scripts/taugram-ci.sh", "prepare-secrets"],
            cwd=repo,
            env=dict(base_env, CI="true", TELEGRAM_API_ID="12345", TELEGRAM_API_HASH="0123456789abcdef0123456789abcdef",
                     TAU_UPDATE_REPO="owner/repo/extra"),
            capture_output=True, text=True,
        )
        self.assertNotEqual(r_bad.returncode, 0)

        secrets.unlink()
        r2 = subprocess.run(
            ["bash", "scripts/taugram-ci.sh", "prepare-secrets"],
            cwd=repo,
            env=dict(base_env, CI="true", REQUIRE_REAL_SECRETS="1"),
            capture_output=True, text=True,
        )
        self.assertNotEqual(r2.returncode, 0)

        r3 = subprocess.run(
            ["bash", "scripts/taugram-ci.sh", "prepare-secrets"],
            cwd=repo,
            env=dict(base_env, CI="true", REQUIRE_REAL_SECRETS="0"),
            capture_output=True, text=True,
        )
        self.assertEqual(r3.returncode, 0, r3.stderr)
        self.assertIn("TAU_API_ID = 1\n", secrets.read_text())

        secrets.write_text("TAU_API_ID = 99999\nTAU_API_HASH = preserved\n")
        r4 = subprocess.run(
            ["bash", "scripts/taugram-ci.sh", "prepare-secrets"],
            cwd=repo,
            env=dict(base_env, CI="false"),
            capture_output=True, text=True,
        )
        self.assertEqual(r4.returncode, 0, r4.stderr)
        self.assertEqual(secrets.read_text(), "TAU_API_ID = 99999\nTAU_API_HASH = preserved\n")

    def test_verify_app_single_arch(self):
        repo = self.make_repo_copy()
        app = self.root / "Taugram.app"
        self.make_macho_app(app, version="13.4.0", build="283670")

        ok = subprocess.run(["bash", "scripts/taugram-ci.sh", "verify-app", str(app), "arm64"], cwd=repo, capture_output=True, text=True)
        self.assertEqual(ok.returncode, 0, ok.stdout + ok.stderr)

        (app / "Contents/Info.plist").write_bytes(plistlib.dumps({
            "CFBundleIdentifier": "com.kidzyaka.taugram",
            "CFBundleExecutable": "Taugram",
            "CFBundleShortVersionString": "13.4.0",
            "CFBundleVersion": "999999",
        }))
        bad_ver = subprocess.run(["bash", "scripts/taugram-ci.sh", "verify-app", str(app), "arm64"], cwd=repo, capture_output=True, text=True)
        self.assertNotEqual(bad_ver.returncode, 0)

        (app / "Contents/Info.plist").write_bytes(plistlib.dumps({
            "CFBundleIdentifier": "com.kidzyaka.taugram",
            "CFBundleExecutable": "Taugram",
            "CFBundleShortVersionString": "13.4.0",
            "CFBundleVersion": "283670",
        }))
        extra = app / "Contents/Resources/Nested.app/Contents/MacOS/Taugram"
        extra.parent.mkdir(parents=True)
        shutil.copy2(app / "Contents/MacOS/Taugram", extra)
        dup = subprocess.run(["bash", "scripts/taugram-ci.sh", "verify-app", str(app), "arm64"], cwd=repo, capture_output=True, text=True)
        self.assertNotEqual(dup.returncode, 0)

    def test_sign_app_and_package_dmg(self):
        repo = self.make_repo_copy()
        app = self.root / "Taugram.app"
        self.make_macho_app(app, version="13.4.0", build="283670")
        env = dict(os.environ, TAUGRAM_SIGN_IDENTITY="-")

        sign = subprocess.run(["bash", "scripts/taugram-ci.sh", "sign-app", str(app)], cwd=repo, env=env, capture_output=True, text=True)
        self.assertEqual(sign.returncode, 0, sign.stdout + sign.stderr)

        codesign = subprocess.run(["codesign", "--verify", "--deep", "--strict", str(app)], capture_output=True, text=True)
        self.assertEqual(codesign.returncode, 0, codesign.stderr)

        out_dir = self.root / "dmg-out"
        pkg = subprocess.run(["bash", "scripts/taugram-ci.sh", "package-dmg", str(app), str(out_dir), "arm64"], cwd=repo, capture_output=True, text=True)
        self.assertEqual(pkg.returncode, 0, pkg.stdout + pkg.stderr)

        dmg = out_dir / "Taugram-13.4.0-283670-arm64.dmg"
        self.assertTrue(dmg.is_file())

        named = subprocess.run(["bash", "scripts/taugram-ci.sh", "package-dmg", str(app), str(out_dir), "arm64", "Taugram-13.4.0-283670-arm64-no-dictator"], cwd=repo, capture_output=True, text=True)
        self.assertEqual(named.returncode, 0, named.stdout + named.stderr)
        self.assertTrue((out_dir / "Taugram-13.4.0-283670-arm64-no-dictator.dmg").is_file())
        bad_name = subprocess.run(["bash", "scripts/taugram-ci.sh", "package-dmg", str(app), str(out_dir), "arm64", "../x"], cwd=repo, capture_output=True, text=True)
        self.assertNotEqual(bad_name.returncode, 0)
        verify_dmg = subprocess.run(["hdiutil", "verify", str(dmg)], capture_output=True, text=True)
        self.assertEqual(verify_dmg.returncode, 0, verify_dmg.stdout + verify_dmg.stderr)

    def test_single_arch_sharedcore_exports_check_and_relink(self):
        repo = self.root / "sharedcore-repo"
        (repo / "buildbox").mkdir(parents=True)
        for name in ("sharedcore-exports.sh", "sharedcore-check.sh", "sharedcore-local-libraries.sh", "sharedcore-relink.py"):
            shutil.copy2(BUILDBOX / name, repo / "buildbox" / name)
        for rel in (
            "core-xprojects/libwebp/build/libwebp/lib/libwebp.a",
            "core-xprojects/libwebp/build/libwebp/lib/libwebpdecoder.a",
            "core-xprojects/libwebp/build/libwebp/lib/libwebpdemux.a",
            "core-xprojects/libwebp/build/libwebp/lib/libsharpyuv.a",
            "core-xprojects/openssl/build/openssl/lib/libssl.a",
            "core-xprojects/openssl/build/openssl/lib/libcrypto.a",
            "core-xprojects/Mozjpeg/build/libjpeg.a",
        ):
            target = repo / rel
            target.parent.mkdir(parents=True, exist_ok=True)
            priv_src = self.root / f"{target.stem}.c"
            priv_obj = self.root / f"{target.stem}.o"
            priv_src.write_text(f"int {target.stem}_private(void) {{ return 1; }}\n")
            subprocess.run(["clang", "-arch", "arm64", "-c", str(priv_src), "-o", str(priv_obj)], check=True, capture_output=True)
            subprocess.run(["ar", "rcs", str(target), str(priv_obj)], check=True, capture_output=True)

        src_dir = self.root / "src"
        src_dir.mkdir()
        sc_src = src_dir / "shared.c"
        sc_obj = src_dir / "shared.o"
        sc_src.write_text("int tau_shared_used(void) { return 42; }\nint tau_shared_unused(void) { return 7; }\n")
        subprocess.run(["clang", "-arch", "arm64", "-c", str(sc_src), "-o", str(sc_obj)], check=True, capture_output=True)

        app = self.root / "Taugram.app"
        fw_ver = app / "Contents/Frameworks/SharedCore.framework/Versions/A"
        fw_ver.mkdir(parents=True)
        fw_bin = fw_ver / "SharedCore"
        link_out = self.root / "Intermediate/SharedCore.build/Release/SharedCore-product-t.build/Objects-normal/arm64/Binary/SharedCore"
        link_out.parent.mkdir(parents=True)

        fw_link_cmd = [
            "clang", "-arch", "arm64", "-target", "arm64-apple-macos12.0", "-dynamiclib",
            "-install_name", "@rpath/SharedCore.framework/Versions/A/SharedCore",
            str(sc_obj), "-o", str(link_out),
        ]
        subprocess.run(fw_link_cmd, check=True, capture_output=True)
        shutil.copyfile(link_out, fw_bin)

        client_src = src_dir / "client.c"
        client_src.write_text("extern int tau_shared_used(void);\nint main(void) { return tau_shared_used(); }\n")
        app_exec = app / "Contents/MacOS/Taugram"
        app_exec.parent.mkdir(parents=True)
        (app / "Contents/Info.plist").write_bytes(plistlib.dumps({
            "CFBundleExecutable": "Taugram",
            "CFBundleIdentifier": "com.kidzyaka.taugram",
        }))
        share_exec = app / "Contents/PlugIns/TelegramShare.appex/Contents/MacOS/TelegramShare"
        share_exec.parent.mkdir(parents=True)
        for target_bin in (app_exec, share_exec):
            subprocess.run([
                "clang", "-arch", "arm64", str(client_src), str(fw_bin), "-o", str(target_bin)
            ], check=True, capture_output=True)

        dsyms = self.root / "dSYMs"
        dsyms.mkdir()
        subprocess.run(["dsymutil", str(app_exec), "-o", str(dsyms / "Taugram.app.dSYM")], check=True, capture_output=True)
        subprocess.run(["dsymutil", str(share_exec), "-o", str(dsyms / "TelegramShare.appex.dSYM")], check=True, capture_output=True)

        list_dir = self.root / "exports"
        exp = subprocess.run(
            ["bash", "buildbox/sharedcore-exports.sh", str(app), str(list_dir), "arm64"],
            cwd=repo, capture_output=True, text=True,
        )
        self.assertEqual(exp.returncode, 0, exp.stdout + exp.stderr)
        exported = (list_dir / "sharedcore-exports-arm64.txt").read_text().splitlines()
        self.assertIn("_tau_shared_used", exported)
        self.assertNotIn("_tau_shared_unused", exported)

        log_path = self.root / "archive.log"
        cmd_line = " ".join(fw_link_cmd)
        log_path.write_text(
            f"Ld {link_out} normal arm64 (in target 'SharedCore-product-t' from project 'SharedCore')\n"
            f"    cd {src_dir}\n"
            f"    {cmd_line}\n"
        )
        relink = subprocess.run(
            ["python3", "-I", "buildbox/sharedcore-relink.py", str(log_path), str(app), str(dsyms), str(list_dir)],
            cwd=repo, capture_output=True, text=True,
        )
        self.assertEqual(relink.returncode, 0, relink.stdout + relink.stderr)

        archs = subprocess.run(["lipo", "-archs", str(fw_bin)], check=True, capture_output=True, text=True).stdout.split()
        self.assertEqual(archs, ["arm64"])
        dyld_exports = subprocess.run(["dyld_info", "-exports", str(fw_bin)], check=True, capture_output=True, text=True).stdout
        self.assertIn("_tau_shared_used", dyld_exports)
        self.assertNotIn("_tau_shared_unused", dyld_exports)

        chk = subprocess.run(
            ["bash", "buildbox/sharedcore-check.sh", str(app), str(list_dir), str(dsyms), "arm64"],
            cwd=repo, capture_output=True, text=True,
        )
        self.assertEqual(chk.returncode, 0, chk.stdout + chk.stderr)

    def test_database_device_key_process_cache(self):
        source = (ROOT / "Telegram-Mac/account/AccountManagerSetup.swift").read_text()
        start = source.index("let databaseDeviceKeyService =")
        read_root_start = source.index("@available(macOS 10.15, *)\nfunc readDatabaseDeviceKey(rootPath:", start)
        delete_items_start = source.index("@available(macOS 10.15, *)\nprivate func deleteDatabaseDeviceKeyItems(", read_root_start)
        delete_root_start = source.index("@available(macOS 10.15, *)\nfunc deleteDatabaseDeviceKey(rootPath:", delete_items_start)
        slice_code = source[start:read_root_start] + "\n" + source[delete_items_start:delete_root_start]
        store_source = (ROOT / "packages/ApiCredentials/Sources/ApiCredentials/TauLocalSecretStore.swift").read_text()
        store_code = "\n".join(line for line in store_source.splitlines() if not line.startswith("import "))
        store_code += "\nextension TauLocalSecretStore {\n    static let shared: TauLocalSecretStore? = nil\n}\n"

        harness = """
import Foundation
import Security

final class Logger {
    static let shared = Logger()
    func log(_ tag: String, _ message: String) {}
}

final class DatabaseDeviceKey {
    enum Status: Equatable {
        case available
        case missing
        case unavailable
        case damaged
    }
    let status: Status
    let key: Data?
    private init(status: Status, key: Data?) {
        self.status = status
        self.key = key
    }
    static func available(_ key: Data) -> DatabaseDeviceKey { DatabaseDeviceKey(status: .available, key: key) }
    static func missing() -> DatabaseDeviceKey { DatabaseDeviceKey(status: .missing, key: nil) }
    static func unavailable() -> DatabaseDeviceKey { DatabaseDeviceKey(status: .unavailable, key: nil) }
    static func damaged() -> DatabaseDeviceKey { DatabaseDeviceKey(status: .damaged, key: nil) }
}
""" + store_code + slice_code + """

func check(_ condition: Bool, _ message: String) {
    if !condition {
        fputs("Assertion failed: \\(message)\\n", stderr)
        exit(1)
    }
}

guard #available(macOS 10.15, *) else { exit(0) }

let systemChain = DatabaseDeviceKeychain.system()
check(systemChain.useProcessCache, "system() must enable useProcessCache")

let sampleKey = Data(repeating: 0xAB, count: 32)
let altKey = Data(repeating: 0xCD, count: 32)
var copyCalls = 0
var storedKeys: [String: Data] = ["svc1|acc1": sampleKey, "svc1|acc2": altKey]
var forcedStatus: OSStatus? = nil

func makeKeychain(useCache: Bool) -> DatabaseDeviceKeychain {
    return DatabaseDeviceKeychain(
        copy: { query in
            copyCalls += 1
            if let forced = forcedStatus {
                return (forced, nil)
            }
            let svc = query[kSecAttrService as String] as? String ?? ""
            let acc = query[kSecAttrAccount as String] as? String ?? ""
            let isDp = query[kSecUseDataProtectionKeychain as String] as? Bool == true
            if !isDp {
                return (errSecItemNotFound, nil)
            }
            if let found = storedKeys["\\(svc)|\\(acc)"] {
                return (errSecSuccess, found)
            }
            return (errSecItemNotFound, nil)
        },
        add: { _ in errSecUnimplemented },
        random: { sampleKey },
        access: { nil },
        dataProtectionEntitled: { _ in true },
        useProcessCache: useCache
    )
}

DatabaseDeviceKeychain.resetCacheForTesting()
copyCalls = 0
let cachedChain = makeKeychain(useCache: true)
let first = readDatabaseDeviceKey(service: "svc1", account: "acc1", accessGroup: "grp", create: false, keychain: cachedChain)
check(first.status == .available && first.key == sampleKey, "first read returns available key")
let callsAfterFirst = copyCalls
check(callsAfterFirst == 1, "first read hits keychain once")

let second = readDatabaseDeviceKey(service: "svc1", account: "acc1", accessGroup: "grp", create: false, keychain: cachedChain)
check(second.status == .available && second.key == sampleKey, "second read returns cached key")
check(copyCalls == callsAfterFirst, "second read does not hit keychain")

let other = readDatabaseDeviceKey(service: "svc1", account: "acc2", accessGroup: "grp", create: false, keychain: cachedChain)
check(other.status == .available && other.key == altKey, "distinct account reads its own key")
check(copyCalls == callsAfterFirst + 1, "distinct account is not served from acc1 cache")

let uncachedChain = makeKeychain(useCache: false)
let beforeUncached = copyCalls
let u1 = readDatabaseDeviceKey(service: "svc1", account: "acc1", accessGroup: "grp", create: false, keychain: uncachedChain)
let u2 = readDatabaseDeviceKey(service: "svc1", account: "acc1", accessGroup: "grp", create: false, keychain: uncachedChain)
check(u1.status == .available && u2.status == .available, "uncached reads succeed")
check(copyCalls == beforeUncached + 2, "useProcessCache=false queries keychain each time")

let deleted = deleteDatabaseDeviceKey(service: "svc1", account: "acc1", accessGroup: "grp", keychain: cachedChain, delete: { query in
    let svc = query[kSecAttrService as String] as? String ?? ""
    let acc = query[kSecAttrAccount as String] as? String ?? ""
    let isDp = query[kSecUseDataProtectionKeychain as String] as? Bool == true
    if isDp && storedKeys.removeValue(forKey: "\\(svc)|\\(acc)") != nil {
        return errSecSuccess
    }
    return errSecItemNotFound
})
check(deleted, "delete returns true")
let callsBeforePostDelete = copyCalls
let postDelete = readDatabaseDeviceKey(service: "svc1", account: "acc1", accessGroup: "grp", create: false, keychain: cachedChain)
check(postDelete.status == .missing, "post-delete read sees missing key")
check(copyCalls > callsBeforePostDelete, "delete invalidated process cache")

for status in [errSecUserCanceled, errSecAuthFailed, errSecInteractionNotAllowed] {
    DatabaseDeviceKeychain.resetCacheForTesting()
    copyCalls = 0
    forcedStatus = status
    let d1 = readDatabaseDeviceKey(service: "svc1", account: "acc1", accessGroup: "grp", create: false, keychain: cachedChain)
    let afterDenied = copyCalls
    let d2 = readDatabaseDeviceKey(service: "svc1", account: "acc1", accessGroup: "grp", create: false, keychain: cachedChain)
    check(d1.status == .unavailable && d2.status == .unavailable, "denied status returns unavailable")
    check(copyCalls == afterDenied, "denied status is negative-cached")
}

check(systemChain.localSecrets == nil, "system() keeps the keychain when the process has a team identifier")

let localDirectory = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("device-key-local-\\(UUID().uuidString)/local-secrets", isDirectory: true)
defer { try? FileManager.default.removeItem(at: localDirectory.deletingLastPathComponent()) }
forcedStatus = nil
storedKeys = ["svc2|acc1": sampleKey]
func makeLocalKeychain() -> DatabaseDeviceKeychain {
    var chain = makeKeychain(useCache: false)
    chain.localSecrets = TauLocalSecretStore(directory: localDirectory)
    return chain
}
copyCalls = 0
let migrated = readDatabaseDeviceKey(service: "svc2", account: "acc1", accessGroup: "grp", create: false, keychain: makeLocalKeychain())
check(migrated.status == .available && migrated.key == sampleKey, "legacy keychain key is migrated to the local store")
let callsAfterMigration = copyCalls
check(callsAfterMigration > 0, "migration reads the legacy keychain")
storedKeys.removeAll()
let afterMigration = readDatabaseDeviceKey(service: "svc2", account: "acc1", accessGroup: "grp", create: false, keychain: makeLocalKeychain())
check(afterMigration.status == .available && afterMigration.key == sampleKey, "migrated key is read from the local store")
check(copyCalls == callsAfterMigration, "migrated key does not touch the keychain again")

let fresh = readDatabaseDeviceKey(service: "svc2", account: "acc2", accessGroup: "grp", create: true, keychain: makeLocalKeychain())
check(fresh.status == .available && fresh.key == sampleKey, "missing key is created in the local store")
let callsAfterCreate = copyCalls
let freshAgain = readDatabaseDeviceKey(service: "svc2", account: "acc2", accessGroup: "grp", create: false, keychain: makeLocalKeychain())
check(freshAgain.status == .available && freshAgain.key == sampleKey, "created key persists")
check(copyCalls == callsAfterCreate, "created key does not touch the keychain")

forcedStatus = errSecUserCanceled
let denied = readDatabaseDeviceKey(service: "svc2", account: "acc3", accessGroup: "grp", create: true, keychain: makeLocalKeychain())
check(denied.status == .unavailable, "denied legacy read does not create a new key")
forcedStatus = nil
storedKeys = ["svc2|acc3": altKey]
let retried = readDatabaseDeviceKey(service: "svc2", account: "acc3", accessGroup: "grp", create: true, keychain: makeLocalKeychain())
check(retried.status == .available && retried.key == altKey, "denied legacy read is retried later")

check(deleteDatabaseDeviceKey(service: "svc2", account: "acc1", accessGroup: "grp", keychain: makeLocalKeychain(), delete: { _ in errSecUnimplemented }), "local delete succeeds without the keychain")
storedKeys = ["svc2|acc1": altKey]
let afterDelete = readDatabaseDeviceKey(service: "svc2", account: "acc1", accessGroup: "grp", create: false, keychain: makeLocalKeychain())
check(afterDelete.status == .missing, "deleted local key is not migrated again")

DatabaseDeviceKeychain.resetCacheForTesting()
storedKeys = ["svc3|acc1": sampleKey]
var cachedLocalChain = makeKeychain(useCache: true)
cachedLocalChain.localSecrets = TauLocalSecretStore(directory: localDirectory)
let blockedURL = localDirectory.appendingPathComponent(try! TauLocalSecretStore.fileName(service: "svc3", account: "acc1", suffix: "secret"))
try! FileManager.default.createDirectory(at: blockedURL.appendingPathComponent("child"), withIntermediateDirectories: true)
let blocked = readDatabaseDeviceKey(service: "svc3", account: "acc1", accessGroup: "grp", create: false, keychain: cachedLocalChain)
check(blocked.status == .unavailable, "unreadable local entry fails closed")
try! FileManager.default.removeItem(at: blockedURL)
let blockedRetry = readDatabaseDeviceKey(service: "svc3", account: "acc1", accessGroup: "grp", create: false, keychain: cachedLocalChain)
check(blockedRetry.status == .available && blockedRetry.key == sampleKey, "a fixed local entry is migrated with the cache enabled")
let callsAfterCachedMigration = copyCalls
storedKeys.removeAll()
DatabaseDeviceKeychain.resetCacheForTesting()
let cachedMigrated = readDatabaseDeviceKey(service: "svc3", account: "acc1", accessGroup: "grp", create: false, keychain: cachedLocalChain)
check(cachedMigrated.status == .available && cachedMigrated.key == sampleKey, "cached chain persisted the migrated key locally")
check(copyCalls == callsAfterCachedMigration, "cached chain does not touch the keychain after migration")

let damagedURL = localDirectory.appendingPathComponent(try! TauLocalSecretStore.fileName(service: "svc2", account: "acc2", suffix: "secret"))
try! Data(repeating: 1, count: 5).write(to: damagedURL)
check(readDatabaseDeviceKey(service: "svc2", account: "acc2", accessGroup: "grp", create: true, keychain: makeLocalKeychain()).status == .damaged, "short local key is reported as damaged")
check(chmod(damagedURL.path, 0) == 0, "chmod")
check(getuid() == 0 || readDatabaseDeviceKey(service: "svc2", account: "acc2", accessGroup: "grp", create: true, keychain: makeLocalKeychain()).status == .unavailable, "unreadable local key fails closed")

print("DEVICE_KEY_CACHE_TESTS_OK")
"""
        test_swift = self.root / "DeviceKeyCacheTests.swift"
        test_bin = self.root / "DeviceKeyCacheTests"
        test_swift.write_text(harness)
        compile = subprocess.run(["swiftc", str(test_swift), "-o", str(test_bin)], capture_output=True, text=True)
        self.assertEqual(compile.returncode, 0, compile.stdout + compile.stderr)
        run = subprocess.run([str(test_bin)], capture_output=True, text=True)
        self.assertEqual(run.returncode, 0, run.stdout + run.stderr)
        self.assertIn("DEVICE_KEY_CACHE_TESTS_OK", run.stdout)

    def test_ad_hoc_container_url_used_for_notifications_and_crash_marker(self):
        files = [
            ROOT / "Telegram-Mac/app/main.swift",
            ROOT / "Telegram-Mac/packages-integration/hooks/LocalAgentHooksInstall.swift",
            ROOT / "Telegram-Mac/utils/UNUserNotifications.swift",
        ]
        for path in files:
            text = path.read_text()
            self.assertIn("ApiEnvironment.containerURL", text, str(path))
            self.assertNotIn("ApiEnvironment.legacyContainerURL", text, str(path))


if __name__ == "__main__":
    unittest.main()
