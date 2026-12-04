#!/usr/bin/env python3
import argparse
import fcntl
import hashlib
import json
import os
from pathlib import Path
import platform
import subprocess
import sys
import tempfile

VERSION = "4.34.1"
RELEASES = {
    "arm64": ("darwin_aarch64", "65f22a4f047738ec742667b3247e836a86ebf06eabc12655c3dee00637e37866"),
    "x86_64": ("darwin", "c2fee70250444e46c1106a27bddfef948d1e563eef431eaac05bb946b2f73d3a"),
}
ROOT = Path(__file__).resolve().parent.parent


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def lean_toolchain():
    if override := os.environ.get("LEAN_TOOLCHAIN"):
        return Path(override).expanduser().resolve()

    elan = Path.home() / f".elan/toolchains/leanprover--lean4---v{VERSION}"
    if (elan / "bin/lean").is_file():
        return elan

    architecture = platform.machine()
    if architecture not in RELEASES:
        raise SystemExit(f"No pinned Lean toolchain for macOS {architecture}")
    platform_name, checksum = RELEASES[architecture]
    release = f"lean-{VERSION}-{platform_name}"
    cache = Path.home() / "Library/Caches/TelegramBuild/Lean"
    cache.mkdir(parents=True, exist_ok=True)
    toolchain = cache / release
    with (cache / "install.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        if not (toolchain / "bin/lean").is_file():
            with tempfile.TemporaryDirectory(dir=cache) as temporary:
                work = Path(temporary)
                archive = f"{release}.tar.zst"
                url = f"https://github.com/leanprover/lean4/releases/download/v{VERSION}/{archive}"
                subprocess.run(
                    ["/usr/bin/curl", "-fL", "--retry", "3", "--connect-timeout", "30", "-o", archive, url],
                    cwd=work,
                    check=True,
                )
                subprocess.run(
                    ["/usr/bin/shasum", "-a", "256", "-c"],
                    input=f"{checksum}  {archive}\n",
                    text=True,
                    cwd=work,
                    check=True,
                )
                subprocess.run(["/usr/bin/tar", "-xf", archive], cwd=work, check=True)
                (work / release).rename(toolchain)
    return toolchain


def output_roots(root):
    core = root / "submodules/telegram-ios/submodules/TelegramCore"
    return (
        core / "SyncCore/SwiftPMGenerated",
        core / "Sources/State/Core/SwiftPMGenerated",
    )


def inputs(root):
    upstream = root / "submodules/telegram-ios"
    core = upstream / "submodules/TelegramCore"
    synccore = core / "SyncCore"
    if not (synccore / "generate-swiftpm.sh").is_file():
        raise RuntimeError("Lean SyncCore sources are missing; initialize the telegram-ios submodule")
    paths = {
        synccore / "generate-swiftpm.sh",
        synccore / "BUILD",
        upstream / "build-system/lean/lean_build.py",
        upstream / "third-party/lean-runtime/runtime_lean_exports.txt",
    }
    for path in synccore.rglob("*"):
        if not path.is_file():
            continue
        relative_parts = path.relative_to(synccore).parts
        if ".swiftpm-work" in relative_parts or "SwiftPMGenerated" in relative_parts:
            continue
        paths.add(path)
    return {
        "version": VERSION,
        "machine": platform.machine(),
        "preparation": digest(Path(__file__)),
        "files": {str(path.relative_to(root)): digest(path) for path in sorted(paths)},
    }


def outputs(root):
    result = {}
    for directory in output_roots(root):
        if not directory.is_dir():
            continue
        for path in sorted(directory.rglob("*")):
            if path.is_file():
                result[str(path.relative_to(root))] = digest(path)
    return result


def validate_outputs(root):
    core = root / "submodules/telegram-ios/submodules/TelegramCore"
    required = [
        core / "SyncCore/SwiftPMGenerated/include/SyncCoreBindings.h",
        core / "SyncCore/SwiftPMGenerated/src/SyncCoreBindings.c",
        core / "Sources/State/Core/SwiftPMGenerated/SyncCoreBindings.swift",
    ]
    for path in required:
        if not path.is_file() or path.stat().st_size == 0:
            raise RuntimeError("Lean generator did not produce " + str(path.relative_to(root)))


def snapshot_output_stats(root):
    stats = {}
    for directory in output_roots(root):
        if not directory.is_dir():
            continue
        for path in directory.rglob("*"):
            if path.is_file():
                st = path.stat()
                stats[str(path.relative_to(root))] = (digest(path), st.st_atime_ns, st.st_mtime_ns)
    return stats


def restore_unchanged_mtimes(root, previous_stats):
    for directory in output_roots(root):
        if not directory.is_dir():
            continue
        for path in directory.rglob("*"):
            if not path.is_file():
                continue
            relative = str(path.relative_to(root))
            previous = previous_stats.get(relative)
            if previous is not None and digest(path) == previous[0]:
                os.utime(path, ns=(previous[1], previous[2]))


def prepare(root, check=False):
    generator = root / "submodules/telegram-ios/submodules/TelegramCore/SyncCore/generate-swiftpm.sh"
    state = root / ".build/lean-sync-core-generation"
    lock_path = state / "lock"
    if check and not lock_path.exists():
        raise RuntimeError("LeanSyncCore generated sources have not been prepared; run python3 scripts/prepare-lean-sync-core.py")
    if not check:
        state.mkdir(parents=True, exist_ok=True)
    with lock_path.open("r" if check else "a") as lock:
        fcntl.flock(lock, fcntl.LOCK_SH if check else fcntl.LOCK_EX)
        current_inputs = inputs(root)
        stamp = state / "state.json"
        try:
            saved = json.loads(stamp.read_text())
        except (OSError, ValueError):
            saved = {}
        current_outputs = outputs(root)
        if saved.get("inputs") == current_inputs and current_outputs and saved.get("outputs") == current_outputs:
            validate_outputs(root)
            print("LeanSyncCore generated sources are up to date.")
            return
        if check:
            raise RuntimeError("LeanSyncCore generated sources are missing or stale; run python3 scripts/prepare-lean-sync-core.py")
        previous_stats = snapshot_output_stats(root)
        environment = dict(os.environ, LEAN_TOOLCHAIN=str(lean_toolchain()))
        subprocess.run(["/bin/bash", str(generator)], env=environment, check=True)
        validate_outputs(root)
        if inputs(root) != current_inputs:
            raise RuntimeError("LeanSyncCore generator inputs changed during generation; retry the build")
        restore_unchanged_mtimes(root, previous_stats)
        generated = outputs(root)
        staged_stamp = state / "state.json.tmp"
        staged_stamp.write_text(json.dumps({"inputs": current_inputs, "outputs": generated}, sort_keys=True) + "\n")
        os.replace(staged_stamp, stamp)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    prepare(ROOT, check=args.check)


if __name__ == "__main__":
    try:
        main()
    except (OSError, RuntimeError, subprocess.CalledProcessError) as error:
        print("error: LeanSyncCore generation: " + str(error), file=sys.stderr)
        sys.exit(1)
