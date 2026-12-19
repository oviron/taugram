import Cocoa
import TGUIKit
import SwiftSignalKit
import TelegramCore
import TelegramContext
import TelegramTheme
import TelegramUtils
import InputDataUI
import InAppSettings
import LoomCore
import LoomUI
import LoomTelegram
import TauSettings
import TauSpeech
import Localization

private let ghostOptions: [(id: String, keyPath: WritableKeyPath<TauGhostSettings, Bool>)] = [
    ("ghost.read", \.hideReadReceipts),
    ("ghost.online", \.hideOnlineStatus),
    ("ghost.typing", \.hideTyping),
    ("ghost.stories", \.hideStoryViews),
    ("ghost.consume", \.hideContentConsumption),
    ("ghost.views", \.hideChannelViews),
    ("ghost.readAfterSend", \.markReadAfterSend),
]

func tauGhostModeIsOn(_ ghost: TauGhostSettings) -> Bool {
    return ghost.isFullyOn
}

private var appVersion: String {
    let info = Bundle.main.infoDictionary
    let version = info?["CFBundleShortVersionString"] as? String ?? ""
    let build = info?["CFBundleVersion"] as? String ?? ""
    return "\(version) (\(build))"
}

private final class TauSettingsImages: LoomImageSource {
    private static let prefix = "tauIcon:"
    private let fallback: LoomImageSource?
    private var cache: [String: CGImage] = [:]

    init(fallback: LoomImageSource?) {
        self.fallback = fallback
    }

    func handles(_ name: String) -> Bool {
        name.hasPrefix(Self.prefix) || fallback?.handles(name) == true
    }

    func appliesTransforms(_ name: String) -> Bool {
        !name.hasPrefix(Self.prefix) && fallback?.appliesTransforms(name) == true
    }

    func inlineMedia(_ id: String, size: CGSize, tint: CGColor) -> LoomInlineMedia? {
        fallback?.inlineMedia(id, size: size, tint: tint)
    }

    func loadImage(_ name: String, size: CGSize, scale: CGFloat, options: LoomImageOptions, update: @escaping (CGImage?, Bool) -> Void) -> LoomImageRequest? {
        guard !name.hasPrefix(Self.prefix), let fallback else {
            return loadImage(name, size: size, scale: scale, update: update)
        }
        return fallback.appliesTransforms(name) ? fallback.loadImage(name, size: size, scale: scale, options: options, update: update) : fallback.loadImage(name, size: size, scale: scale, update: update)
    }

    func loadImage(_ name: String, size: CGSize, scale: CGFloat, update: @escaping (CGImage?, Bool) -> Void) -> LoomImageRequest? {
        guard name.hasPrefix(Self.prefix) else {
            return fallback?.loadImage(name, size: size, scale: scale, update: update)
        }
        if let cached = cache[name] {
            update(cached, false)
            return nil
        }
        let raw = String(name.dropFirst(Self.prefix.count))
        guard let icon = TauAppIcon(rawValue: raw) else {
            update(nil, false)
            return nil
        }
        let image = upright(generateTauAppIconThumb(icon))
        if let image {
            cache[name] = image
        }
        update(image, false)
        return nil
    }

    private func upright(_ image: CGImage) -> CGImage? {
        guard let ctx = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else {
            return image
        }
        ctx.translateBy(x: 0, y: CGFloat(image.height))
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return ctx.makeImage()
    }
}

private struct SettingsScreenState: Equatable {
    var values: TauSettingsValues
    var chatLockHasPasscode: Bool
    var mcpStatus: TauMCPServerStatus
    var mcpLogCount: Int
    var coreDangerousFeaturesAllowed: Bool
    var canViewPeerId: Bool
    var update: TauUpdateState?
}

private func mcpStatusRecordValues(_ status: TauMCPServerStatus) -> (kind: String, port: Int, detail: String) {
    switch status {
    case .stopped:
        return ("stopped", 0, "")
    case .unavailable:
        return ("unavailable", 0, "")
    case let .listening(port):
        return ("listening", port, "")
    case let .failedPort(port):
        return ("failedPort", port, "")
    case let .failed(reason):
        return ("failed", 0, reason)
    }
}

private func settingsRecord(_ state: SettingsScreenState) -> Value {
    let values = state.values
    let selectedIcon = (values.appIcon.flatMap(TauAppIcon.init(rawValue:)) ?? .classic).rawValue
    let icons: [Value] = TauAppIcon.allCases.map { .string($0.rawValue) }
    let menuSummary = values.hiddenMenuItems.isEmpty ? "" : "\(TauMessageMenuItem.allCases.count - values.hiddenMenuItems.count)/\(TauMessageMenuItem.allCases.count)"
    let swipeAction = values.forceSwipeAction.flatMap(TauSwipeAction.init(rawValue:))
    let model = TauSpeechModel(rawValue: values.transcriptionModel) ?? .system
    let ghostList: [Value] = ghostOptions.map { option in
        .record([
            "id": .string(option.id),
            "on": .bool(values.ghost[keyPath: option.keyPath]),
        ])
    }
    let mcpStatus = mcpStatusRecordValues(state.mcpStatus)
    var fields: [String: Value] = [
        "ready": .bool(true),
        "version": .string(appVersion),
        "oledMode": .bool(values.oledMode),
        "icons": .list(icons),
        "selectedIcon": .string(selectedIcon),
        "showMessageSeconds": .bool(values.showMessageSeconds),
        "hideStoriesInChatList": .bool(values.hideStoriesInChatList),
        "hideNews": .bool(values.hideNews),
        "hideBlockedInGroups": .bool(values.hideBlockedInGroups),
        "menuSummary": .string(menuSummary),
        "swipeAction": .string(swipeAction?.rawValue ?? "off"),
        "googleTranslation": .bool(values.googleTranslation),
        "localTranscription": .bool(values.localTranscription),
        "speechModel": .string(model.rawValue),
        "fasterTransfers": .bool(values.fasterTransfers),
        "accountsLimit": .int(TauSettings.accountsLimit),
        "canViewPeerId": .bool(state.canViewPeerId),
        "chatLockHasPasscode": .bool(state.chatLockHasPasscode),
        "lockedCount": .int(values.lockedChats.count),
        "mcpEnabled": .bool(values.mcpEnabled),
        "mcpOnlySelectedChats": .bool(values.mcpOnlySelectedChats),
        "mcpSharedCount": .int(values.mcpSelectedChats.count),
        "mcpAllowSending": .bool(values.mcpAllowSending),
        "mcpAllowManaging": .bool(values.mcpAllowManaging),
        "mcpConfirmSending": .bool(values.mcpConfirmSending),
        "mcpTrustedCount": .int(values.mcpTrustedChats.count),
        "mcpLogCount": .int(state.mcpLogCount),
        "mcpStatusKind": .string(mcpStatus.kind),
        "mcpStatusPort": .int(mcpStatus.port),
        "mcpStatusDetail": .string(mcpStatus.detail),
        "mcpPort": .int(values.mcpPort),
        "hasValidDangerousConsent": .bool(values.hasValidDangerousConsent),
        "dangerousFeaturesEnabled": .bool(values.dangerousFeaturesEnabled),
        "ghostAll": .bool(tauGhostModeIsOn(values.ghost)),
        "ghostOptions": .list(ghostList),
        "keepDeletedMessages": .bool(values.keepDeletedMessages),
        "keepEditHistory": .bool(values.keepEditHistory),
        "trackHiddenLastSeen": .bool(values.trackHiddenLastSeen),
        "bypassContentProtection": .bool(values.bypassContentProtection),
        "showSelfDestructingOnMac": .bool(values.showSelfDestructingOnMac),
        "viewOnceWithoutMarking": .bool(values.viewOnceWithoutMarking),
        "viewOnceInSecretChats": .bool(values.viewOnceInSecretChats),
        "coreDangerousFeaturesAllowed": .bool(state.coreDangerousFeaturesAllowed),
    ]
    fields.merge(updaterRecord(state.update)) { _, new in new }
    return .record(fields)
}

private func updaterRecord(_ update: TauUpdateState?) -> [String: Value] {
    guard let update = update else {
        return ["updateEnabled": .bool(false)]
    }
    var fields: [String: Value] = [:]
    fields["updateEnabled"] = .bool(true)
    fields["updateRelease"] = .bool(update.isRelease)
    fields["updateAuto"] = .bool(update.auto)
    fields["updateChecking"] = .bool(update.checking)
    fields["updateInstalling"] = .bool(update.installing)
    fields["updateCurrent"] = .string(update.current)
    fields["updateLatest"] = .string(update.latest ?? "")
    fields["updateRepository"] = .string(update.repository)
    return fields
}

public func TauSettingsController(context: any AccountContextProtocol) -> ViewController {
    guard let environment = (context as? LoomUIContextProviding)?.loomUI else {
        return ViewController()
    }
    var getController: (() -> ViewController?)? = nil
    var window: Window {
        return bestWindow(context, getController?())
    }
    let canViewPeerId = ValuePromise(FastSettings.canViewPeerId, ignoreRepeated: true)

    let libraries = LoomLibraries([LoomTelegramLibraries.taugram])
    libraries.implementSource("taugram.settings") { _, _, push in
        let chatLockChanges = Signal<Void, NoError>.single(Void()) |> then(TauChatLock.shared.changes)
        let base = combineLatest(
            TauSettings.shared.signal,
            canViewPeerId.get(),
            chatLockChanges,
            TauMCPServer.shared.status,
            TauMCPServer.shared.log |> map { $0.count }
        )
        let updates: Signal<TauUpdateState?, NoError> = TauUpdatePrompt.isEnabled ? tauUpdaterStateSignal() |> map(Optional.init) : .single(nil)
        let signal = combineLatest(base, updates) |> map { first, update -> SettingsScreenState in
            let (values, canViewPeerId, _, mcpStatus, mcpLogCount) = first
            return SettingsScreenState(
                values: values,
                chatLockHasPasscode: TauChatLock.shared.hasPasscode,
                mcpStatus: mcpStatus,
                mcpLogCount: mcpLogCount,
                coreDangerousFeaturesAllowed: TauCoreSettings.shared.dangerousFeaturesAllowed,
                canViewPeerId: canViewPeerId,
                update: update
            )
        } |> distinctUntilChanged |> deliverOnMainQueue
        let disposable = signal.start(next: { state in
            push(settingsRecord(state))
        })
        return { disposable.dispose() }
    }

    libraries.implementAction("taugram.action") { args, _ in
        guard let id = args.first?.text else { return }
        let value = args.count > 1 ? args[1].text : nil
        switch id {
        case "oled":
            setTauOLEDMode(!TauSettings.shared.current.oledMode, context: context)
        case "colorEditor":
            getController?()?.navigationController?.push(TauColorEditorController(context: context))
        case "appIcon":
            if let value, let icon = TauAppIcon(rawValue: value) {
                TauSettings.shared.update { current in
                    var current = current
                    current.appIcon = icon == .classic ? nil : icon.rawValue
                    return current
                }
                TauAppIconManager.applyStored()
            }
        case "updateAuto":
            if TauUpdatePrompt.isEnabled {
                TauUpdater.shared.setAuto(!TauUpdater.shared.state.auto)
            }
        case "updateCheck":
            if TauUpdatePrompt.isEnabled {
                TauUpdatePrompt.checkNow()
            }
        case "messageSeconds":
            TauSettings.shared.update { $0.withToggled(\.showMessageSeconds) }
        case "hideStories":
            TauSettings.shared.update { $0.withToggled(\.hideStoriesInChatList) }
        case "hideNews":
            TauSettings.shared.update { $0.withToggled(\.hideNews) }
        case "hideBlocked":
            TauSettings.shared.update { $0.withToggled(\.hideBlockedInGroups) }
        case "messageMenu":
            getController?()?.navigationController?.push(TauMessageMenuController(context: context))
        case "forceSwipe":
            TauSettings.shared.update { current in
                var current = current
                current.forceSwipeAction = value == "off" ? nil : value
                return current
            }
        case "translator":
            TauSettings.shared.update { current in
                var current = current
                current.googleTranslation = value == "google"
                return current
            }
        case "localTranscription":
            TauSettings.shared.update { $0.withToggled(\.localTranscription) }
        case "speechModels":
            getController?()?.navigationController?.push(TauSpeechModelsController(context: context))
        case "fasterTransfers":
            TauSettings.shared.update { $0.withToggled(\.fasterTransfers) }
        case "peerId":
            FastSettings.canViewPeerId = !FastSettings.canViewPeerId
            canViewPeerId.set(FastSettings.canViewPeerId)
        case "chatLockSet":
            showTauChatLockSetup(for: window)
        case "chatLockChange":
            showTauChatLockVerify(for: window) {
                showTauChatLockSetup(for: window)
            }
        case "chatLockRemove":
            showTauChatLockVerify(for: window) {
                TauChatLock.shared.removePasscode()
            }
        case "mcpToggle":
            toggleTauMCP(window: window)
        case "mcpCopy":
            copyTauMCPConfig()
            showModalText(for: window, text: L.tau.settingsMCPConfigCopied)
        case "mcpSharedOnly":
            TauSettings.shared.update { $0.withToggled(\.mcpOnlySelectedChats) }
            if TauSettings.shared.current.mcpOnlySelectedChats && TauSettings.shared.current.mcpSelectedChats.isEmpty {
                chooseTauMCPSharedChats(window: window, context: context)
            }
        case "mcpSharedChoose":
            chooseTauMCPSharedChats(window: window, context: context)
        case "mcpSending":
            TauSettings.shared.update { $0.withToggled(\.mcpAllowSending) }
        case "mcpManaging":
            TauSettings.shared.update { $0.withToggled(\.mcpAllowManaging) }
        case "mcpConfirm":
            TauSettings.shared.update { $0.withToggled(\.mcpConfirmSending) }
        case "mcpTrusted":
            TauSettings.shared.update { current in
                var current = current
                current.mcpTrustedChats = []
                return current
            }
        case "mcpLog":
            getController?()?.navigationController?.push(TauMCPLogController(context: context))
        case "mcpToken":
            if TauMCPServer.shared.regenerateToken() {
                showModalText(for: window, text: L.tau.settingsMCPTokenRevoked)
            } else {
                showModalText(for: window, text: L.tau.mcpStatusFailed("Keychain"))
            }
        case "dangerousEnabled":
            TauSettings.shared.update { $0.withToggled(\.dangerousFeaturesEnabled) }
        case "dangerousReview":
            showTauConsent(for: window)
        case "ghostAll":
            toggleTauGhostMode()
        case "keepDeleted":
            TauSettings.shared.update { $0.withToggled(\.keepDeletedMessages) }
        case "keepEdits":
            TauSettings.shared.update { $0.withToggled(\.keepEditHistory) }
        case "hiddenLastSeen":
            TauSettings.shared.update { $0.withToggled(\.trackHiddenLastSeen) }
        case "bypassProtection":
            TauSettings.shared.update { $0.withToggled(\.bypassContentProtection) }
        case "showSelfDestructing":
            TauSettings.shared.update { $0.withToggled(\.showSelfDestructingOnMac) }
        case "viewOnce":
            TauSettings.shared.update { $0.withToggled(\.viewOnceWithoutMarking) }
        case "viewOnceSecret":
            TauSettings.shared.update { $0.withToggled(\.viewOnceInSecretChats) }
        default:
            if let option = ghostOptions.first(where: { $0.id == id }) {
                TauSettings.shared.update { current in
                    var current = current
                    current.ghost[keyPath: option.keyPath] = !current.ghost[keyPath: option.keyPath]
                    return current
                }
            }
        }
    }

    let images = TauSettingsImages(fallback: (context as? LoomUIContextProviding)?.loomImages)
    let controller = LoomScreens.make(
        .bundled(id: "tau.settings", bundle: .module),
        environment: environment,
        account: context,
        libraries: libraries,
        images: images
    ) ?? ViewController()
    getController = { [weak controller] in controller }
    return controller
}

private extension TauSettingsValues {
    func withToggled(_ keyPath: WritableKeyPath<TauSettingsValues, Bool>) -> TauSettingsValues {
        var copy = self
        copy[keyPath: keyPath] = !copy[keyPath: keyPath]
        return copy
    }
}
