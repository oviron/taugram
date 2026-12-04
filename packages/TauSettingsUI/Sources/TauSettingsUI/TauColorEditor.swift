import Cocoa
import TGUIKit
import SwiftSignalKit
import TelegramContext
import TelegramTheme
import ThemeSettings
import ColorPalette
import InputDataUI
import LoomCore
import LoomUI
import LoomTelegram
import TauSettings
import TelegramUtils

let tauCustomPaletteName = "Taugram Custom"

public struct TauChatPreviewHook {
    public let update: (TelegramPresentationTheme) -> Void
    public let makeControl: () -> LoomNativeControl?
    public let height: (CGFloat) -> CGFloat

    public init(
        update: @escaping (TelegramPresentationTheme) -> Void,
        makeControl: @escaping () -> LoomNativeControl?,
        height: @escaping (CGFloat) -> CGFloat
    ) {
        self.update = update
        self.makeControl = makeControl
        self.height = height
    }
}

private func tauHex(_ color: NSColor) -> String {
    let color = color.usingColorSpace(.deviceRGB) ?? color
    let r = Int(round(color.redComponent * 255))
    let g = Int(round(color.greenComponent * 255))
    let b = Int(round(color.blueComponent * 255))
    let hex = String(format: "#%02x%02x%02x", r, g, b)
    if color.alphaComponent < 0.999 {
        return hex + ":" + String(format: "%.2f", color.alphaComponent)
    }
    return hex
}

private func tauColor(_ value: String) -> NSColor? {
    let parts = value.components(separatedBy: ":")
    guard let hex = UInt32(String(parts[0].trimmingCharacters(in: .whitespaces).suffix(6)), radix: 16) else {
        return nil
    }
    var alpha: CGFloat = 1
    if parts.count == 2, let value = Double(parts[1].trimmingCharacters(in: .whitespaces)) {
        alpha = CGFloat(max(0, min(1, value)))
    }
    return NSColor(deviceRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255, blue: CGFloat(hex & 0xff) / 255, alpha: alpha)
}

func tauPaletteText(_ palette: ColorPalette) -> String {
    return palette.toString
}

public struct TauSettingsUIHooks {
    public var makeChatPreview: (any AccountContextProtocol) -> TauChatPreviewHook? = { _ in nil }
    public var selectChats: (Window, any AccountContextProtocol, String, [Int64], @escaping ([Int64]) -> Void) -> Void = { _, _, _, _, _ in }

    public init() {
    }

    public private(set) static var shared = TauSettingsUIHooks()

    public static func install(_ hooks: TauSettingsUIHooks) {
        shared = hooks
    }
}

private let gradientKeyPrefix = "gradient#"

private struct PaletteKey: Equatable {
    let key: String
    let value: String
}

private func paletteKeys(_ text: String) -> [PaletteKey] {
    var result: [PaletteKey] = []
    let skip: Set<String> = ["isDark", "tinted", "name", "parent", "copyright", "wallpaper", "bubbleBackground_outgoing"]
    for line in text.components(separatedBy: "\n") {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty || trimmed.hasPrefix("//") {
            continue
        }
        let parts = trimmed.components(separatedBy: " = ")
        guard parts.count == 2, !skip.contains(parts[0]) else {
            continue
        }
        result.append(PaletteKey(key: parts[0], value: parts[1]))
    }
    return result
}

private func gradientValues(_ text: String) -> [String] {
    for line in text.components(separatedBy: "\n") {
        let parts = line.components(separatedBy: " = ")
        if parts.count == 2, parts[0] == "bubbleBackground_outgoing" {
            return parts[1].components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        }
    }
    return []
}

private func paletteText(_ text: String, replacingGradient values: [String]) -> String {
    return paletteText(text, replacing: "bubbleBackground_outgoing", with: values.joined(separator: ","))
}

private func paletteText(_ text: String, replacing key: String, with value: String) -> String {
    var found = false
    var lines: [String] = []
    for line in text.components(separatedBy: "\n") {
        let parts = line.components(separatedBy: " = ")
        if parts.count == 2, parts[0] == key {
            lines.append("\(key) = \(value)")
            found = true
        } else if parts.count == 2, parts[0] == "name" {
            lines.append("name = \(tauCustomPaletteName)")
        } else {
            lines.append(line)
        }
    }
    if !found {
        lines.append("\(key) = \(value)")
    }
    return lines.joined(separator: "\n")
}

private func importPaletteText(_ text: String) -> ColorPalette? {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("taugram-editor-\(arc4random()).palette")
    guard (try? text.write(to: url, atomically: true, encoding: .utf8)) != nil else {
        return nil
    }
    defer {
        try? FileManager.default.removeItem(at: url)
    }
    return importPalette(url.path)
}

private func applyPalette(_ palette: ColorPalette, context: any AccountContextProtocol) {
    _ = updateThemeInteractivetly(accountManager: context.sharedContext.accountManager, f: { settings in
        return settings.withUpdatedPalette(palette).withUpdatedCloudTheme(nil)
    }).start()
}

private enum PaletteGroup: Int, CaseIterable {
    case general
    case incoming
    case outgoing
    case chat
    case other

    var id: String {
        switch self {
        case .general: return "general"
        case .incoming: return "incoming"
        case .outgoing: return "outgoing"
        case .chat: return "chat"
        case .other: return "other"
        }
    }

    //TODOLANG
    var title: String {
        switch self {
        case .general: return "GENERAL"
        case .incoming: return "INCOMING MESSAGES"
        case .outgoing: return "OUTGOING MESSAGES"
        case .chat: return "CHAT"
        case .other: return "OTHER"
        }
    }

    static func of(_ key: String) -> PaletteGroup {
        if key.hasSuffix("_incoming") {
            return .incoming
        }
        if key.hasSuffix("_outgoing") {
            return .outgoing
        }
        if key.hasPrefix("chat") || key.hasPrefix("bubble") || key.hasPrefix("selectMessage") {
            return .chat
        }
        let general: Set<String> = ["basicAccent", "background", "text", "grayText", "link", "accent", "redUI", "greenUI", "border", "grayBackground", "grayForeground", "listBackground", "listGrayText", "grayIcon", "accentIcon", "accentSelect", "selectText"]
        if general.contains(key) {
            return .general
        }
        return .other
    }
}

private final class ColorPanelTarget: NSObject {
    var onChange: ((NSColor) -> Void)?

    @objc func colorChanged(_ sender: NSColorPanel) {
        onChange?(sender.color)
    }
}

private struct EditorState: Equatable {
    var keys: [PaletteKey]
    var gradient: [String]
    var text: String
    var paletteName: String
    var parentName: String
    var editing: String?
    var oledMode: Bool
    var bubbleRadius: Int
    var bubbled: Bool
    var backdrop: String
}

private func colorEditorRecord(_ state: EditorState, previewRevision: Int) -> Value {
    let radiusMenu: [Value] = [0, 4, 8, 12, 16, 20, 24].map { value in
        let title = value == 16 ? "\(value) (Default)" : "\(value)"
        return .record([
            "title": .string(title),
            "id": .string("\(value)"),
            "icon": .string(value == state.bubbleRadius ? "menu_check_selected" : ""),
        ])
    }
    let gradient: [Value] = state.gradient.enumerated().map { i, value in
        let colorHex = (tauColor(value) ?? .clear).loomSRGBHex
        return .record([
            "key": .string("\(gradientKeyPrefix)\(i)"),
            "title": .string("Point \(i + 1)"),
            "value": .string(value),
            "color": .string(colorHex),
        ])
    }
    let groups: [Value] = PaletteGroup.allCases.compactMap { group in
        let keys = state.keys.filter { PaletteGroup.of($0.key) == group }
        guard !keys.isEmpty else { return nil }
        let items: [Value] = keys.map { key in
            let colorHex = (tauColor(key.value) ?? .clear).loomSRGBHex
            return .record([
                "key": .string(key.key),
                "value": .string(key.value),
                "color": .string(colorHex),
            ])
        }
        return .record([
            "id": .string(group.id),
            "title": .string(group.title),
            "keys": .list(items),
        ])
    }
    return .record([
        "ready": .bool(true),
        "preview": .string("\(previewRevision)"),
        "bubbled": .bool(state.bubbled),
        "backdrop": .string(state.backdrop),
        "bubbleRadius": .int(state.bubbleRadius),
        "radiusMenu": .list(radiusMenu),
        "oledMode": .bool(state.oledMode),
        "paletteName": .string(state.paletteName),
        "parentName": .string(state.parentName),
        "editing": .string(state.editing ?? ""),
        "gradient": .list(gradient),
        "groups": .list(groups),
    ])
}

public func TauColorEditorController(context: any AccountContextProtocol) -> ViewController {
    guard let environment = (context as? LoomUIContextProviding)?.loomUI else {
        return ViewController()
    }
    let applyDisposable = MetaDisposable()
    var getController: (() -> ViewController?)? = nil
    var window: Window {
        return bestWindow(context, getController?())
    }

    let preview = TauSettingsUIHooks.shared.makeChatPreview(context)
    var previewRevision = 0

    let editing = ValuePromise<String?>(nil, ignoreRepeated: true)
    let editingValue = Atomic<String?>(value: nil)
    let latestState = Atomic<EditorState?>(value: nil)
    let panelTarget = ColorPanelTarget()

    let apply: (ColorPalette) -> Void = { palette in
        applyPalette(palette, context: context)
    }

    let applyKey: (String, NSColor) -> Void = { key, color in
        let current = tauPaletteText(theme.colors)
        let text: String
        if key.hasPrefix(gradientKeyPrefix), let i = Int(key.dropFirst(gradientKeyPrefix.count)) {
            var values = gradientValues(current)
            guard i < values.count else {
                return
            }
            values[i] = tauHex(color)
            text = paletteText(current, replacingGradient: values)
        } else {
            text = paletteText(current, replacing: key, with: tauHex(color))
        }
        applyDisposable.set((Signal<Void, NoError>.single(Void()) |> delay(0.12, queue: .mainQueue())).start(completed: {
            if let palette = importPaletteText(text) {
                apply(palette)
            }
        }))
    }

    let libraries = LoomLibraries([LoomTelegramLibraries.taugram])
    libraries.implementSource("taugram.colorEditor") { _, _, push in
        let paletteSignal = appearanceSignal |> map { _ in tauPaletteText(theme.colors) } |> distinctUntilChanged
        let settings = TauSettings.shared.signal |> map { ($0.oledMode, $0.bubbleRadius) } |> distinctUntilChanged(isEqual: { $0 == $1 })
        let signal = combineLatest(paletteSignal, editing.get(), settings) |> map { text, editing, settings in
            return EditorState(
                keys: paletteKeys(text),
                gradient: gradientValues(text),
                text: text,
                paletteName: theme.colors.name,
                parentName: theme.colors.parent.palette.name,
                editing: editing,
                oledMode: settings.0,
                bubbleRadius: settings.1,
                bubbled: theme.bubbled,
                backdrop: theme.colors.chatBackground.loomSRGBHex
            )
        } |> distinctUntilChanged |> deliverOnMainQueue
        let disposable = signal.start(next: { state in
            _ = latestState.swap(state)
            previewRevision &+= 1
            preview?.update(theme)
            push(colorEditorRecord(state, previewRevision: previewRevision))
        })
        return {
            disposable.dispose()
            applyDisposable.dispose()
            panelTarget.onChange = nil
            if NSColorPanel.shared.isVisible {
                NSColorPanel.shared.setTarget(nil)
                NSColorPanel.shared.setAction(nil)
                NSColorPanel.shared.orderOut(nil)
            }
        }
    }

    libraries.implementAction("taugram.colorEdit") { args, _ in
        guard let key = args.first?.text, let state = latestState.with({ $0 }) else { return }
        let value: String?
        if key.hasPrefix(gradientKeyPrefix), let i = Int(key.dropFirst(gradientKeyPrefix.count)), state.gradient.indices.contains(i) {
            value = state.gradient[i]
        } else {
            value = state.keys.first(where: { $0.key == key })?.value
        }
        guard let value, let color = tauColor(value) else { return }
        _ = editingValue.swap(key)
        editing.set(key)
        let panel = NSColorPanel.shared
        panel.showsAlpha = true
        panel.isContinuous = true
        panelTarget.onChange = { color in
            if let key = editingValue.with({ $0 }) {
                applyKey(key, color)
            }
        }
        panel.setTarget(nil)
        panel.setAction(nil)
        panel.color = color
        panel.setTarget(panelTarget)
        panel.setAction(#selector(ColorPanelTarget.colorChanged(_:)))
        panel.title = key
        panel.makeKeyAndOrderFront(nil)
    }

    libraries.implementAction("taugram.colorRadius") { args, _ in
        guard let value = args.first?.asInt else { return }
        TauSettings.shared.update { current in
            var current = current
            current.bubbleRadius = value
            return current
        }
    }

    libraries.implementAction("taugram.colorAction") { args, _ in
        guard let name = args.first?.text else { return }
        switch name {
        case "addPoint":
            let current = tauPaletteText(theme.colors)
            var values = gradientValues(current)
            guard let last = values.last, values.count < 4 else { return }
            values.append(last)
            if let palette = importPaletteText(paletteText(current, replacingGradient: values)) {
                apply(palette)
            }
        case "removePoint":
            let current = tauPaletteText(theme.colors)
            var values = gradientValues(current)
            guard values.count > 1 else { return }
            values.removeLast()
            if let palette = importPaletteText(paletteText(current, replacingGradient: values)) {
                apply(palette)
            }
        case "export":
            let text = tauPaletteText(theme.colors)
            let panel = NSSavePanel()
            panel.nameFieldStringValue = "\(theme.colors.name).palette"
            panel.allowedFileTypes = ["palette"]
            panel.beginSheetModal(for: window, completionHandler: { response in
                if response == .OK, let url = panel.url {
                    try? text.write(to: url, atomically: true, encoding: .utf8)
                }
            })
        case "import":
            let panel = NSOpenPanel()
            panel.allowedFileTypes = ["palette"]
            panel.allowsMultipleSelection = false
            panel.beginSheetModal(for: window, completionHandler: { response in
                if response == .OK, let url = panel.url, let palette = importPalette(url.path) {
                    apply(palette)
                }
            })
        case "reset":
            apply(theme.colors.parent.palette)
        default:
            break
        }
    }

    let media: LoomNativeControlFactory = { element, _ in
        guard element.style.image.hasPrefix("taugram:preview:") else { return nil }
        return preview?.makeControl()
    }
    let mediaMeasure: LoomNativeControlMeasure = { element, width in
        guard element.style.image.hasPrefix("taugram:preview:"), let preview else { return nil }
        return CGSize(width: width, height: preview.height(width))
    }

    let controller = LoomScreens.make(
        .bundled(id: "tau.coloreditor", bundle: .module),
        environment: environment,
        account: context,
        title: "Theme Editor",
        libraries: libraries,
        media: media,
        mediaMeasure: mediaMeasure
    ) ?? ViewController()
    getController = { [weak controller] in controller }
    return controller
}
