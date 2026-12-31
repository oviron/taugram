<div align="center">

<a href="https://github.com/oviron/taugram"><img src="https://raw.githubusercontent.com/oviron/oviron/main/brand/banner-taugram.jpg" alt="Taugram: Telegram for macOS with ghost mode" width="100%"></a>

**English** · [Русский](README.ru.md)

<p>
  <a href="https://github.com/oviron/taugram/releases/latest"><img src="https://img.shields.io/github/v/release/oviron/taugram?style=flat-square&color=5CB3FF" alt="Release"></a>
  <a href="https://github.com/oviron/taugram/actions/workflows/check.yml"><img src="https://img.shields.io/github/actions/workflow/status/oviron/taugram/check.yml?branch=master&style=flat-square&label=checks" alt="Checks"></a>
  <img src="https://img.shields.io/badge/macOS_11%2B-Apple_Silicon-162B3D?style=flat-square" alt="macOS 11 or newer, Apple Silicon">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL--2.0-2B6CB0?style=flat-square" alt="License: GPL-2.0"></a>
</p>

</div>

# Taugram

Taugram is a fork of [Telegram for macOS](https://github.com/macosswift/telegram) in the spirit of AyuGram and exteraGram. It does everything the official app does and adds its own settings screen: **Settings → Taugram**.

Taugram is not affiliated with Telegram.

## This fork

**Status:** maintained fork of [kidzyaka/taugram](https://github.com/kidzyaka/taugram), rebuilt on every stable Telegram for macOS release. Published builds run on Apple Silicon Macs with macOS 11 or newer; there is no Intel build.

What differs from kidzyaka/taugram:

- Releases are built **without Dictator**, Telegram's built-in AI agent (`LocalAgent` and `AIAssistantUI`). They come from the [`no-dictator`](https://github.com/oviron/taugram/tree/no-dictator) branch; `master` still contains Dictator. For builds with Dictator, see upstream.
- Ready-made builds that update themselves from this repository's releases.
- Fixes that are not in upstream yet. [CHANGELOG.md](CHANGELOG.md) lists them by release.

### Install

1. Download `Taugram-<version>-<build>-arm64-no-dictator.dmg` from the [latest release](https://github.com/oviron/taugram/releases/latest), open it and drag `Taugram.app` to `/Applications`.
2. The builds are signed with this fork's own certificate and are not notarized by Apple, so macOS blocks the first launch. Remove the quarantine mark:
   ```bash
   xattr -dr com.apple.quarantine /Applications/Taugram.app
   ```

<details>
<summary>Optional: verify the download</summary>

Before opening the DMG, download `SHA256SUMS` and `SHA256SUMS.sig` from the same release into the same folder. The commands check the Ed25519 signature with this fork's public key, the one built into the app, and then the checksum. The OpenSSL that comes with macOS does not support this signature, so install another one first: `brew install openssl`.

```bash
cd ~/Downloads
printf -- '-----BEGIN PUBLIC KEY-----\nMCowBQYDK2VwAyEA4aR8GHDObX5D4gQrHCd+0w8qsWkuxlWs/xImpf9iRV8=\n-----END PUBLIC KEY-----\n' > taugram.pem
base64 -d -i SHA256SUMS.sig -o SHA256SUMS.bin
"$(brew --prefix openssl)/bin/openssl" pkeyutl -verify -pubin -inkey taugram.pem -rawin -in SHA256SUMS -sigfile SHA256SUMS.bin &&
  shasum -a 256 --ignore-missing -c SHA256SUMS
```

Expected output: `Signature Verified Successfully` and `OK` next to the DMG name.

</details>

### Update and uninstall

Release builds check this repository once a day and offer to install a new version. Before replacing the app, they verify the signature of `SHA256SUMS`, the checksum and the code signature. Turn the daily check off or run it by hand in **Settings → Taugram → Updates**. The app has to be in `/Applications` or another folder you can write to.

To uninstall, end the session in **Settings → Devices** on another device or log out in Taugram, then delete `Taugram.app`. Local data stays in `~/Library/Application Support/com.kidzyaka.taugram` until you delete that folder. The builds have no Apple team identifier, so they keep the database key and the passcode data in files readable only by your user account inside that folder, not in the Keychain.

Report problems with these builds in [this repository's issues](https://github.com/oviron/taugram/issues).

## Features

### Everyday

These are always available.

| Feature | What it does |
|---|---|
| **OLED mode** | True black backgrounds with no blur. The theme stays locked until you turn the mode off, then your previous theme comes back. |
| **Color editor** | Change every color of the current theme and see the result across the whole app as you pick. Import and export `.palette` files. |
| **App icons** | Classic, Ocean, Midnight, Synthwave, Terminal and more, without Telegram Premium. |
| **Chat lock** | Hide chosen chats behind a passcode, with Touch ID per chat if you want it. Locked chats show no previews in the chat list or in notifications. |
| **ID and data center** | Profiles show the ID in Bot API format and the data center. Click the ID to copy it. |
| **Seconds in message time** | Message timestamps show seconds. |
| **Hide stories** | Removes stories from the chat list. |
| **Hide news** | Removes the News tab, channel News bar, background News preloading and News AI actions, restoring the Contacts tab. |

Chat lock protects the interface, not the disk. The local database is encrypted only when the app passcode is on.

### Dangerous

These are hidden until you accept the risk. See [Risks](#risks).

| Feature | What it does |
|---|---|
| **Ghost mode** | Stops sending read receipts, online status and typing. Stories, voice messages and mentions aren't marked as seen, and channel views aren't counted. Each part has its own switch; ⌥⌘G toggles them all. By default, sending a message or reacting still marks the chat read up to that point; to prevent this, turn off **Mark Read When I Send or React**. |
| **Deleted messages** | Messages that others delete stay in the chat, marked as deleted with the time of deletion. |
| **Edit history** | Keeps up to 50 earlier versions of an edited message. Open them from the message menu. |
| **Protected content** | Copy and save from chats that restrict it. Forwarding a protected message sends a copy instead. |
| **Self-destructing media** | View self-destructing photos and videos on the Mac, and open them without telling the sender. Secret chats have a separate switch. |

### In progress

- An MCP server so that AI agents can read your chats and send messages. It is local; both the server and sending are off by default. Once you allow sending, each message needs your confirmation, unless you turn confirmations off or mark the chat as trusted.
- A mark for Taugram's creator and contributors.

The full plan is in [docs/taugram/ROADMAP.md](docs/taugram/ROADMAP.md) (in Russian).

## Risks

The dangerous features break the [Telegram API Terms of Service](https://core.telegram.org/api/terms). Telegram can restrict or ban an account that uses them. You use them at your own risk.

Taugram asks about this once, on first launch. **Enable** stays inactive for 10 seconds, and the dialog can't be dismissed without choosing. If you choose **Disable**, the dangerous features stay hidden.

You can change the decision later in **Settings → Taugram → Dangerous Features**. That switch also turns off every dangerous feature at once.

## Privacy

- Taugram has no servers of its own.
- Taugram adds no analytics or crash reporting. The AppCenter and Firebase keys of the official app are removed.
- Builds from source do not update themselves: pull and rebuild. Release builds from this fork check its GitHub releases, see [Update and uninstall](#update-and-uninstall).

## Working on the code

- [docs/START_HERE.md](docs/START_HERE.md) explains the architecture: the app's UI is written in Loom, a declarative UI language and engine (`packages/Loom`), and almost every feature lives in a Swift package under `packages/`.
- [docs/HOW_TO.md](docs/HOW_TO.md) has step-by-step recipes (add a screen, a setting, a string, an XPC service; fix a crash from a report; port a feature from telegram-ios).
- `tools/tgdocs/tgdocs` searches all of it from the terminal: `tgdocs search "<words>"`, `tgdocs module <Package>`, `tgdocs where "<UI text, screen id or type>"`. [AGENTS.md](AGENTS.md) holds the rules for coding agents and humans alike.

## How to Build

Full details, requirements and troubleshooting are in [INSTALL.md](INSTALL.md).

1. Install Xcode 16 or newer, Homebrew and a Rust toolchain (rustup). On Xcode 27, read [XCODE27.md](XCODE27.md) first.
2. Clone with submodules. The `no-dictator` branch is the one releases are built from; use `master` for a build with Dictator:
   ```bash
   git clone --recurse-submodules --branch no-dictator https://github.com/oviron/taugram.git
   cd taugram
   ```
3. Get your own `api_id` and `api_hash` at [my.telegram.org/apps](https://my.telegram.org/apps). The repository ships none, and the app stops at launch without them. Copy the template and fill them in:
   ```bash
   cp Telegram-Mac/secrets.xcconfig.example Telegram-Mac/secrets.xcconfig
   ```
4. Prepare the machine and build the native libraries once:
   ```bash
   sh scripts/setup_build_env.sh --build
   ```
5. Open `Telegram-Mac.xcworkspace` in Xcode, select your own team for signing and build the `Telegram` scheme.

## How the Fork Is Organized

Taugram keeps its diff from upstream small, so that upstream updates merge cheaply.

- Taugram's own code lives in `packages/TauSettings` and `packages/TauSettingsUI`.
- Changes to TelegramCore and Postbox are kept as a patch, [scripts/telegram-ios-taugram.patch](scripts/telegram-ios-taugram.patch). The `telegram-ios` submodule always points to an upstream commit.
- Every edit in an upstream core file is marked with `// Taugram`.

Conventions for working in this repository are in [AGENTS.md](AGENTS.md).

## Contributing

Report bugs and suggest features in [GitHub Issues](https://github.com/kidzyaka/taugram/issues). Please don't report Taugram bugs to Telegram.

Pull requests follow [CONTRIBUTING.md](CONTRIBUTING.md).

## Related projects

- [regram](https://github.com/oviron/regram): Telegram for Windows 11 with ghost mode, a fork of Unigram
- [AyuGramDesktop](https://github.com/oviron/AyuGramDesktop): AyuGram builds on current Telegram Desktop, for Windows and macOS
- [NagramXF-personal](https://github.com/oviron/NagramXF-personal): Nagram XF for Android with fixes that are still waiting upstream

## License

Taugram is licensed under the GNU General Public License, version 2.0. See [LICENSE](LICENSE).

It is built on [Telegram for macOS](https://github.com/macosswift/telegram) by the Telegram team.
