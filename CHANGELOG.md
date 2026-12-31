# Changelog

Releases of this fork (`v<Telegram version>-<build>-rN`). The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). Changes that come with a new Telegram for macOS release are not repeated here. Revision numbers that are missing were not published.

## [Unreleased]

### Fixed

- Sounds with a fixed level, such as notifications, keep that level instead of following the volume curve.
- Messages from senders whose name is made of invisible characters are drawn in the list view.

## [13.5.0-283726-r12] - 2026-12-21

### Fixed

- Proxy links from Mini Apps open the proxy instead of the `@proxy` username.
- History from before the upgrade shows in groups that became supergroups.
- Bot keyboards with blank button titles are drawn.
- Comments open from round video and music posts.
- 3D model files that have a preview are shown as file rows.
- The notice about the account speed limit respects its interval across chats.
- Search results inside a chat stay in place while more messages load.
- ZIP attachments follow the selection in the preview, caption edits survive removing the last attachment, and temporary ZIP folders are removed when the preview closes.

## [13.5.0-283726-r11] - 2026-12-21

### Fixed

- The reaction search field takes keyboard focus only in the popup picker.

## [13.5.0-283726-r10] - 2026-12-19

### Added

- **Mark Read When I Send or React** in Ghost Mode: with read receipts off, sending a message or reacting marks that chat read up to it. On by default.

### Changed

- Builds without an Apple team identifier keep the database key, passcode data, chat lock and MCP token in private local files, so macOS stops asking for the Keychain password after every update.

## [13.5.0-283726-r9] - 2026-12-18

### Fixed

- Code in backticks is recognized around pasted formatting.

## [13.5.0-283726-r8] - 2026-12-18

### Fixed

- The updater removes the quarantine mark from the new version and recovers from an update that was left unfinished.

## [13.5.0-283726-r5] - 2026-12-18

### Fixed

- Topics read on another device are marked read here, in forums and in bot forums.

## [13.5.0-283726-r4] - 2026-12-17

### Fixed

- Messages drawn in the simplified fallback style no longer slide under the vertical sidebar in channel direct messages.

## [13.5.0-283726-r3] - 2026-12-17

### Changed

- Releases are published only without Dictator.

### Fixed

- Edit History no longer crashes when opened.
- Dragging the window by the chat header does not select messages.
- The Ghost Mode button stays clear of the window controls.

## [13.5.0-283726-r1] - 2026-12-11

### Added

- A build without Dictator next to the standard one.

### Changed

- Updated to Telegram for macOS 13.5.0 (283726).

## [13.4.0-283670-r5] - 2026-12-11

### Changed

- Updates keep the signing certificate and the build variant of the installed copy.

## [13.4.0-283670-r4] - 2026-12-10

### Fixed

- The reaction bar no longer overflows, scrolls correctly and opens the full picker, also in channels.
- The search field in the reaction picker accepts typing.

## [13.4.0-283670-r3] - 2026-12-10

### Added

- Updates from this repository's signed GitHub releases, checked once a day or by hand.

### Fixed

- The volume slider follows a perceptual curve.

## [13.4.0-283670-r2] - 2026-12-05

### Added

- Russian translation of the Taugram settings.

### Fixed

- Dictator works in local builds and builds signed by this fork.

## [13.4.0-283670-r1] - 2026-12-05

### Fixed

- A disabled wallet is no longer polled every 5 seconds.
- Updates of chat folders are requested only for shared folders.
- The tail of the reaction bar stays inside the context menu.

Earlier builds are described on the [releases page](https://github.com/oviron/taugram/releases).

[Unreleased]: https://github.com/oviron/taugram/compare/v13.5.0-283726-r12...no-dictator
[13.5.0-283726-r12]: https://github.com/oviron/taugram/compare/v13.5.0-283726-r11...v13.5.0-283726-r12
[13.5.0-283726-r11]: https://github.com/oviron/taugram/compare/v13.5.0-283726-r10...v13.5.0-283726-r11
[13.5.0-283726-r10]: https://github.com/oviron/taugram/compare/v13.5.0-283726-r9...v13.5.0-283726-r10
[13.5.0-283726-r9]: https://github.com/oviron/taugram/compare/v13.5.0-283726-r8...v13.5.0-283726-r9
[13.5.0-283726-r8]: https://github.com/oviron/taugram/compare/v13.5.0-283726-r5...v13.5.0-283726-r8
[13.5.0-283726-r5]: https://github.com/oviron/taugram/compare/v13.5.0-283726-r4...v13.5.0-283726-r5
[13.5.0-283726-r4]: https://github.com/oviron/taugram/compare/v13.5.0-283726-r3...v13.5.0-283726-r4
[13.5.0-283726-r3]: https://github.com/oviron/taugram/compare/v13.5.0-283726-r1...v13.5.0-283726-r3
[13.5.0-283726-r1]: https://github.com/oviron/taugram/compare/v13.4.0-283670-r5...v13.5.0-283726-r1
[13.4.0-283670-r5]: https://github.com/oviron/taugram/compare/v13.4.0-283670-r4...v13.4.0-283670-r5
[13.4.0-283670-r4]: https://github.com/oviron/taugram/compare/v13.4.0-283670-r3...v13.4.0-283670-r4
[13.4.0-283670-r3]: https://github.com/oviron/taugram/compare/v13.4.0-283670-r2...v13.4.0-283670-r3
[13.4.0-283670-r2]: https://github.com/oviron/taugram/compare/v13.4.0-283670-r1...v13.4.0-283670-r2
[13.4.0-283670-r1]: https://github.com/oviron/taugram/compare/v13.4.0-283670...v13.4.0-283670-r1
