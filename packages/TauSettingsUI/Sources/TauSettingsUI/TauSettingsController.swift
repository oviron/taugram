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

private let ghostOptions: [(id: String, title: String, keyPath: WritableKeyPath<TauGhostSettings, Bool>)] = [
    //TODOLANG
    ("ghost.read", "Don't Send Read Receipts", \.hideReadReceipts),
    //TODOLANG
    ("ghost.online", "Don't Show Online", \.hideOnlineStatus),
    //TODOLANG
    ("ghost.typing", "Don't Send Typing", \.hideTyping),
    //TODOLANG
    ("ghost.stories", "Don't Mark Stories Seen", \.hideStoryViews),
    //TODOLANG
    ("ghost.consume", "Don't Mark Voice and Mentions Seen", \.hideContentConsumption),
    //TODOLANG
    ("ghost.views", "Don't Count Channel Views", \.hideChannelViews),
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
    var mcpState: String
    var mcpLogCount: Int
    var coreDangerousFeaturesAllowed: Bool
    var canViewPeerId: Bool
}

private func settingsRecord(_ state: SettingsScreenState) -> Value {
    let values = state.values
    let selectedIcon = (values.appIcon.flatMap(TauAppIcon.init(rawValue:)) ?? .classic).rawValue
    let icons: [Value] = TauAppIcon.allCases.map { icon in
        .record([
            "id": .string(icon.rawValue),
            "title": .string(icon.title),
        ])
    }
    let menuSummary = values.hiddenMenuItems.isEmpty ? "" : "\(TauMessageMenuItem.allCases.count - values.hiddenMenuItems.count)/\(TauMessageMenuItem.allCases.count)"
    let swipeAction = values.forceSwipeAction.flatMap(TauSwipeAction.init(rawValue:))
    var swipeMenu: [Value] = [
        .record([
            "title": .string("Off"),
            "id": .string("off"),
            "icon": .string(swipeAction == nil ? "menu_check_selected" : ""),
        ]),
        .record(["separator": .bool(true)]),
    ]
    for action in TauSwipeAction.allCases {
        swipeMenu.append(.record([
            "title": .string(action.title),
            "id": .string(action.rawValue),
            "icon": .string(swipeAction == action ? "menu_check_selected" : ""),
        ]))
    }
    let translatorMenu: [Value] = [
        .record([
            "title": .string("Telegram"),
            "id": .string("telegram"),
            "icon": .string(values.googleTranslation ? "" : "menu_check_selected"),
        ]),
        .record([
            "title": .string("Google"),
            "id": .string("google"),
            "icon": .string(values.googleTranslation ? "menu_check_selected" : ""),
        ]),
    ]
    let model = TauSpeechModel(rawValue: values.transcriptionModel) ?? .system
    let ghostList: [Value] = ghostOptions.map { option in
        .record([
            "id": .string(option.id),
            "title": .string(option.title),
            "on": .bool(values.ghost[keyPath: option.keyPath]),
        ])
    }
    return .record([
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
        "swipeTitle": .string(swipeAction?.title ?? "Off"),
        "swipeMenu": .list(swipeMenu),
        "translator": .string(values.googleTranslation ? "Google" : "Telegram"),
        "translatorMenu": .list(translatorMenu),
        "localTranscription": .bool(values.localTranscription),
        "speechModelTitle": .string(model == .system ? "macOS" : model.title),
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
        "mcpState": .string(state.mcpState),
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
    ])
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
        let signal = combineLatest(
            TauSettings.shared.signal,
            canViewPeerId.get(),
            chatLockChanges,
            TauMCPServer.shared.state,
            TauMCPServer.shared.log |> map { $0.count }
        ) |> map { values, canViewPeerId, _, mcpState, mcpLogCount in
            SettingsScreenState(
                values: values,
                chatLockHasPasscode: TauChatLock.shared.hasPasscode,
                mcpState: mcpState,
                mcpLogCount: mcpLogCount,
                coreDangerousFeaturesAllowed: TauCoreSettings.shared.dangerousFeaturesAllowed,
                canViewPeerId: canViewPeerId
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
            //TODOLANG
            showModalText(for: window, text: "Config copied. Paste it into your MCP client settings.")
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
            TauMCPServer.shared.regenerateToken()
            //TODOLANG
            showModalText(for: window, text: "Token revoked. Copy the config again to reconnect agents.")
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
        title: "Taugram",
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
