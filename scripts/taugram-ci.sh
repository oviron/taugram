#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$ROOT_DIR"

usage() {
    cat >&2 <<'EOF'
usage: scripts/taugram-ci.sh <command> [args...]

commands:
  prepare-submodules
  prepare-secrets
  check-static
  check-local-tests
  check-loom
  sign-app <app_path>
  verify-app <app_path> <archs>
  package-dmg <app_path> <out_dir> <arch_slug> [name]
  build-dictator
  local-build [debug|archive]
EOF
    exit 2
}

prepare_submodules() {
    if [ -f tools/loom/require-engine.sh ]; then
        sh tools/loom/require-engine.sh "$ROOT_DIR" --init
    fi
    ABSL_ATTR="submodules/tg_owt/src/third_party/abseil-cpp/absl/base/attributes.h"
    if [ -f "$ABSL_ATTR" ]; then
        /usr/bin/sed -i '' \
            -e 's|^#define ABSL_ATTRIBUTE_LIFETIME_BOUND \[\[clang::lifetimebound\]\]|#define ABSL_ATTRIBUTE_LIFETIME_BOUND|' \
            -e 's|^#define ABSL_ATTRIBUTE_LIFETIME_BOUND __attribute__((lifetimebound))|#define ABSL_ATTRIBUTE_LIFETIME_BOUND|' \
            "$ABSL_ATTR"
    fi
    if [ -f scripts/flatc ]; then
        xattr -d com.apple.quarantine scripts/flatc 2>/dev/null || true
        chmod +x scripts/flatc
    fi
}

xcconfig_value() {
    printf '%s' "$1" | sed 's|/|/$()|g'
}

append_update_settings() {
    local repo="${TAU_UPDATE_REPO:-}" tag="${TAU_RELEASE_TAG:-}" key="${TAU_UPDATE_PUBLIC_KEY:-}" variant="${TAU_BUILD_VARIANT:-}"
    if [ -n "$variant" ] && { ! [[ "$variant" =~ ^[a-z0-9]([a-z0-9-]{0,30}[a-z0-9])?$ ]] || [[ "-$variant-" == *--* || "-$variant-" == *-arm64-* || "-$variant-" == *-universal-* ]]; }; then
        echo "error: TAU_BUILD_VARIANT must be lowercase letters, digits and dashes" >&2
        exit 1
    fi
    if [ -z "$repo$tag$key$variant" ]; then
        return
    fi
    if [ -n "$repo" ] && ! [[ "$repo" =~ ^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$ ]]; then
        echo "error: TAU_UPDATE_REPO must be owner/repo" >&2
        exit 1
    fi
    if [ -n "$tag" ] && ! [[ "$tag" =~ ^v[0-9]{1,9}(\.[0-9]{1,9}){0,3}-[0-9]{1,9}(-r[0-9]{1,9})?$ ]]; then
        echo "error: TAU_RELEASE_TAG must be v<version>-<build>[-rN]" >&2
        exit 1
    fi
    if [ -n "$key" ] && ! [[ "$key" =~ ^[A-Za-z0-9+/]{43}=$ ]]; then
        echo "error: TAU_UPDATE_PUBLIC_KEY must be a base64 Ed25519 public key" >&2
        exit 1
    fi
    {
        printf 'TAU_UPDATE_REPO = %s\n' "$repo"
        printf 'TAU_RELEASE_TAG = %s\n' "$tag"
        printf 'TAU_UPDATE_PUBLIC_KEY = %s\n' "$(xcconfig_value "$key")"
        if [ -n "$variant" ]; then
            printf 'TAU_BUILD_VARIANT = %s\n' "$variant"
        fi
    } >> Telegram-Mac/secrets.xcconfig
}

prepare_secrets() {
    if [ -n "${TELEGRAM_API_ID:-}" ] && [ -n "${TELEGRAM_API_HASH:-}" ]; then
        printf 'TAU_API_ID = %s\nTAU_API_HASH = %s\n' "$TELEGRAM_API_ID" "$TELEGRAM_API_HASH" > Telegram-Mac/secrets.xcconfig
        append_update_settings
        return
    fi
    if [ "${CI:-false}" != "true" ] && [ -s Telegram-Mac/secrets.xcconfig ]; then
        return
    fi
    if [ "${REQUIRE_REAL_SECRETS:-0}" = "1" ]; then
        echo "error: TELEGRAM_API_ID / TELEGRAM_API_HASH must be set" >&2
        exit 1
    fi
    if [ "${CI:-false}" = "true" ]; then
        echo "::warning::TELEGRAM_API_ID / TELEGRAM_API_HASH secrets are not configured; using compile-only placeholders (the resulting app will abort at launch until secrets are set)."
    else
        echo "warning: TELEGRAM_API_ID / TELEGRAM_API_HASH are not set; writing compile-only placeholders to Telegram-Mac/secrets.xcconfig." >&2
    fi
    printf 'TAU_API_ID = 1\nTAU_API_HASH = 00000000000000000000000000000000\n' > Telegram-Mac/secrets.xcconfig
    append_update_settings
}

check_static() {
    if [ -f scripts/prepare-telegram-ios.sh ]; then
        sh scripts/prepare-telegram-ios.sh
    else
        sh scripts/taugram-core-patch.sh apply
    fi
    if [ -s scripts/telegram-ios-taugram.patch ]; then
        git -C submodules/telegram-ios apply --reverse --check "$ROOT_DIR/scripts/telegram-ios-taugram.patch"
    fi
    if [ -f scripts/taugram-dictator-patch.sh ]; then
        sh scripts/taugram-dictator-patch.sh apply
    fi
    if [ -s scripts/dictator-taugram.patch ]; then
        git -C tools/agent-harness apply --reverse --check "$ROOT_DIR/scripts/dictator-taugram.patch"
    fi
    if [ -x tools/l10n ]; then
        python3 -B tools/l10n gen --check --check-translations
    fi
    if [ -x tools/lint-deps ]; then
        python3 -B tools/lint-deps
    fi
    plutil -lint Telegram.xcodeproj/project.pbxproj
}

check_local_tests() {
    swift test --package-path packages/ApiCredentials
    python3 -B -m unittest buildbox/test_local_build.py
}

check_loom() {
    swift build --package-path packages/LoomTelegram --product loom-screens
    LOOM_BIN="$(find packages/LoomTelegram/.build -name loom-screens -type f -perm +111 | head -n 1)"
    test -x "$LOOM_BIN"
    LOOM_TMP="$(mktemp -d "${TMPDIR:-/tmp}/loom-preflight.XXXXXX")"
    trap 'rm -rf "$LOOM_TMP"' RETURN
    mkdir -p "$LOOM_TMP/out" "$LOOM_TMP/cache"
    failed=0
    for dir in packages/*/Sources/*/Loom; do
        [ -d "$dir" ] || continue
        if ! "$LOOM_BIN" "$dir" "$LOOM_TMP/out" "$LOOM_TMP/cache"; then
            failed=1
        fi
    done
    return "$failed"
}

resolve_sign_identity() {
    SIGN_IDENTITY="${TAUGRAM_SIGN_IDENTITY:-}"
    if [ -z "$SIGN_IDENTITY" ]; then
        if [ "${CI:-false}" != "true" ] && security find-identity -v -p codesigning 2>/dev/null | grep -q '"Taugram Local Signing"'; then
            SIGN_IDENTITY="Taugram Local Signing"
        else
            SIGN_IDENTITY="-"
        fi
    fi
}

sign_app() {
    APP="$1"
    resolve_sign_identity
    echo "Signing $APP with identity: $SIGN_IDENTITY"

    if [ -d "$APP/Contents/Frameworks/Sparkle.framework" ]; then
        if [ -x "$APP/Contents/Frameworks/Sparkle.framework/Versions/B/Autoupdate" ]; then
            codesign --force --sign "$SIGN_IDENTITY" --timestamp=none "$APP/Contents/Frameworks/Sparkle.framework/Versions/B/Autoupdate"
        fi
        if [ -d "$APP/Contents/Frameworks/Sparkle.framework/Versions/B/Updater.app" ]; then
            codesign --force --sign "$SIGN_IDENTITY" --timestamp=none "$APP/Contents/Frameworks/Sparkle.framework/Versions/B/Updater.app"
        fi
    fi

    find "$APP" -depth \( -name "*.framework" -o -name "*.dylib" \) | while IFS= read -r item; do
        codesign --force --sign "$SIGN_IDENTITY" --timestamp=none "$item"
    done

    find "$APP" -path "*/Contents/XPCServices/*.xpc" -maxdepth 6 | while IFS= read -r xpc; do
        name="$(basename "$xpc" .xpc)"
        ent="Telegram-Mac/$name/$name.entitlements"
        if [ -f "$ent" ]; then
            codesign --force --options runtime --sign "$SIGN_IDENTITY" --timestamp=none --entitlements "$ent" "$xpc"
        else
            codesign --force --options runtime --sign "$SIGN_IDENTITY" --timestamp=none "$xpc"
        fi
    done

    if [ -d "$APP/Contents/PlugIns/TelegramShare.appex" ]; then
        codesign --force --sign "$SIGN_IDENTITY" --timestamp=none --entitlements "TelegramShare/TelegramShare.entitlements" "$APP/Contents/PlugIns/TelegramShare.appex"
    fi

    codesign --force --sign "$SIGN_IDENTITY" --timestamp=none --entitlements "Telegram-Mac/Telegram-Mac.entitlements" "$APP"
    codesign --verify --deep --strict "$APP"
}

verify_app() {
    APP="$1"
    ARCHS_LIST="$2"
    if [ -f buildbox/verify-no-labs.py ]; then
        python3 buildbox/verify-no-labs.py "$APP"
    fi
    if [ -f buildbox/loom-strip-sources.py ]; then
        python3 -I buildbox/loom-strip-sources.py --check "$APP"
    fi
    case " $ARCHS_LIST " in
        *" x86_64 "*)
            if [ -f buildbox/verify-build.sh ]; then
                sh buildbox/verify-build.sh "$(dirname "$APP")" "$ROOT_DIR"
            fi
            ;;
        *)
            expected_version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "Telegram-Mac/Info.plist")
            built_version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$APP/Contents/Info.plist")
            [ "$built_version" = "$expected_version" ]
            executable=$(/usr/libexec/PlistBuddy -c "Print :CFBundleExecutable" "$APP/Contents/Info.plist")
            main_binaries=$(find "$APP" -type f -path "*/MacOS/$executable" | wc -l | tr -d ' ')
            [ "$main_binaries" = "1" ]
            ;;
    esac
}

package_dmg() {
    APP="$1"
    OUT_DIR="$2"
    ARCH_SLUG="$3"
    VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Contents/Info.plist")
    BUILD=$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$APP/Contents/Info.plist")
    NAME="${4:-Taugram-${VERSION}-${BUILD}-${ARCH_SLUG}}"
    if ! [[ "$NAME" =~ ^[A-Za-z0-9][A-Za-z0-9._+-]*$ ]]; then
        echo "error: invalid package name $NAME" >&2
        exit 1
    fi
    STAGING="$(mktemp -d "${TMPDIR:-/tmp}/taugram-dmg.XXXXXX")"
    trap 'rm -rf "$STAGING"' RETURN
    mkdir -p "$OUT_DIR"
    cp -R "$APP" "$STAGING/Taugram.app"
    ln -s /Applications "$STAGING/Applications"
    hdiutil create -volname "Taugram" -srcfolder "$STAGING" -ov -format UDZO "$OUT_DIR/${NAME}.dmg"
    if [ -n "${GITHUB_OUTPUT:-}" ]; then
        echo "name=$NAME" >> "$GITHUB_OUTPUT"
    fi
    echo "$OUT_DIR/${NAME}.dmg"
}

local_build() {
    MODE="${1:-debug}"
    if [ -d "$HOME/.cargo/bin" ]; then
        export PATH="$HOME/.cargo/bin:$PATH"
    fi
    if [ "$(uname -m)" = "arm64" ] && ! /usr/bin/arch -x86_64 /usr/bin/true 2>/dev/null; then
        softwareupdate --install-rosetta --agree-to-license || true
    fi
    XCODE_INFO="$(xcodebuild -version 2>/dev/null || true)"
    if [ -z "$XCODE_INFO" ]; then
        echo "error: Xcode is not active. Install Xcode and run:" >&2
        echo "  sudo xcode-select -s /Applications/Xcode.app/Contents/Developer && sudo xcodebuild -license accept" >&2
        exit 1
    fi

    export TELEGRAM_CACHE_ROOT="${TELEGRAM_CACHE_ROOT:-$HOME/Library/Caches/TaugramBuild}"
    export TELEGRAM_CACHE_NAMESPACE="${TELEGRAM_CACHE_NAMESPACE:-local}"
    export TELEGRAM_DERIVED_DATA_PATH="$TELEGRAM_CACHE_ROOT/$TELEGRAM_CACHE_NAMESPACE/DerivedData-${MODE}"
    export TELEGRAM_FRAMEWORK_DERIVED_DATA_PATH="$TELEGRAM_CACHE_ROOT/$TELEGRAM_CACHE_NAMESPACE/FrameworkDerivedData"
    export TELEGRAM_SWIFTPM_CACHE_PATH="$TELEGRAM_CACHE_ROOT/$TELEGRAM_CACHE_NAMESPACE/SourcePackages"
    export TELEGRAM_CARGO_CACHE_PATH="$TELEGRAM_CACHE_ROOT/$TELEGRAM_CACHE_NAMESPACE/Cargo"
    export TELEGRAM_CAS_PATH="$TELEGRAM_CACHE_ROOT/$TELEGRAM_CACHE_NAMESPACE/CAS-${MODE}"
    mkdir -p "$TELEGRAM_DERIVED_DATA_PATH" "$TELEGRAM_FRAMEWORK_DERIVED_DATA_PATH" \
        "$TELEGRAM_SWIFTPM_CACHE_PATH" "$TELEGRAM_CARGO_CACHE_PATH" "$TELEGRAM_CAS_PATH"

    prepare_submodules
    prepare_secrets

    if [ -f scripts/prepare-telegram-ios.sh ]; then
        sh scripts/prepare-telegram-ios.sh
    else
        sh scripts/taugram-core-patch.sh apply
    fi
    if [ -f scripts/taugram-dictator-patch.sh ]; then
        sh scripts/taugram-dictator-patch.sh apply
    fi

    XCODE_MAJOR="$(printf '%s\n' "$XCODE_INFO" | awk '/^Xcode /{split($2,a,"."); print a[1]}')"
    if [ -n "$XCODE_MAJOR" ] && [ "$XCODE_MAJOR" -ge 27 ] && [ -x scripts/xcode27.sh ]; then
        sh scripts/xcode27.sh apply
        echo "note: scripts/xcode27.sh apply is active; run 'sh scripts/xcode27.sh revert' before committing or exporting patches."
    fi

    CMAKE_POLICY_VERSION_MINIMUM=3.5 sh scripts/configure_frameworks.sh

    case "$MODE" in
        debug)
            xcodebuild build \
                -workspace Telegram-Mac.xcworkspace \
                -scheme Telegram \
                -configuration Debug \
                -destination 'platform=macOS,arch=arm64' \
                -skipPackagePluginValidation \
                -derivedDataPath "$TELEGRAM_DERIVED_DATA_PATH" \
                -clonedSourcePackagesDirPath "$TELEGRAM_SWIFTPM_CACHE_PATH" \
                ARCHS=arm64 \
                ONLY_ACTIVE_ARCH=YES \
                CODE_SIGNING_ALLOWED=NO \
                CODE_SIGNING_REQUIRED=NO \
                CODE_SIGN_IDENTITY= \
                DEVELOPMENT_TEAM= \
                PROVISIONING_PROFILE_SPECIFIER=
            echo "export TGCHECK_DD=\"$TELEGRAM_DERIVED_DATA_PATH/Build\""
            ;;
        archive)
            CONFIG_NAME="${BUILD_CONFIGURATION:-Beta}"
            cp "configurations/${CONFIG_NAME}.xcconfig" "Telegram-Mac/Release.xcconfig"
            case "$CONFIG_NAME" in
                Beta) CHANNEL_CONDITION="BETA" ;;
                Stable) CHANNEL_CONDITION="STABLE" ;;
                *) echo "error: unsupported BUILD_CONFIGURATION=$CONFIG_NAME" >&2; exit 1 ;;
            esac
            TARGET_ARCHS="${ARCHS:-arm64}"
            ARCH_SLUG="$(printf '%s' "$TARGET_ARCHS" | tr ' ' '-')"
            mkdir -p .local-output
            ARCHIVE_PATH="$ROOT_DIR/.local-output/Taugram.xcarchive"
            LOG_FILE="$ROOT_DIR/.local-output/xcodebuild.log"
            export TELEGRAM_COMPILATION_CACHE="${TELEGRAM_COMPILATION_CACHE:-YES}"
            export SHAREDCORE_ARCHS="$TARGET_ARCHS"
            PATH_PREFIX_MAP="-fmacro-prefix-map=$ROOT_DIR=telegrammacos -fmacro-prefix-map=$HOME=~"
            bash buildbox/archive-release.sh \
                "$LOG_FILE" \
                "$CHANNEL_CONDITION" \
                "$ARCHIVE_PATH" \
                "$ROOT_DIR/.local-output/sharedcore-exports" \
                "SWIFT_UPCOMING_FEATURE_CONCISE_MAGIC_FILE=YES" \
                "OTHER_CFLAGS=\$(inherited) $PATH_PREFIX_MAP" \
                "ARCHS=$TARGET_ARCHS" \
                "ONLY_ACTIVE_ARCH=NO" \
                "CODE_SIGNING_ALLOWED=NO" \
                "CODE_SIGNING_REQUIRED=NO" \
                "CODE_SIGN_IDENTITY=" \
                "DEVELOPMENT_TEAM=" \
                "PROVISIONING_PROFILE_SPECIFIER="
            rm -rf .local-output/Taugram.app
            cp -R "$ARCHIVE_PATH/Products/Applications/Taugram.app" .local-output/Taugram.app
            if [ -f buildbox/loom-strip-sources.py ]; then
                python3 -I buildbox/loom-strip-sources.py .local-output/Taugram.app
            fi
            sign_app .local-output/Taugram.app
            verify_app .local-output/Taugram.app "$TARGET_ARCHS"
            package_dmg .local-output/Taugram.app .local-output "$ARCH_SLUG"
            ;;
        *)
            echo "error: unknown local-build mode '$MODE' (expected debug or archive)" >&2
            exit 1
            ;;
    esac
}

build_dictator() {
    prepare_submodules
    if [ -f scripts/taugram-dictator-patch.sh ]; then
        sh scripts/taugram-dictator-patch.sh apply
    fi
    resolve_sign_identity
    if [ -d "$HOME/.cargo/bin" ]; then
        export PATH="$HOME/.cargo/bin:$PATH"
    fi
    CODESIGN_IDENTITY="$SIGN_IDENTITY" "$ROOT_DIR/tools/agent-harness/build.sh"
}

CMD="${1:-}"
[ -n "$CMD" ] || usage
shift || true

case "$CMD" in
    prepare-submodules) prepare_submodules "$@" ;;
    prepare-secrets) prepare_secrets "$@" ;;
    check-static) check_static "$@" ;;
    check-local-tests) check_local_tests "$@" ;;
    check-loom) check_loom "$@" ;;
    sign-app) [ "$#" -eq 1 ] || usage; sign_app "$1" ;;
    verify-app) [ "$#" -eq 2 ] || usage; verify_app "$1" "$2" ;;
    package-dmg) [ "$#" -eq 3 ] || [ "$#" -eq 4 ] || usage; package_dmg "$@" ;;
    build-dictator) build_dictator "$@" ;;
    local-build) local_build "$@" ;;
    *) usage ;;
esac
