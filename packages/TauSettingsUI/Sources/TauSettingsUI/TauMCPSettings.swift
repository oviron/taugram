import Cocoa
import TGUIKit
import SwiftSignalKit
import TelegramContext
import TelegramTheme
import InputDataUI
import LoomCore
import LoomUI
import LoomTelegram
import TauSettings
import AlertsUI
import Localization

func TauMCPLogController(context: any AccountContextProtocol) -> ViewController {
    guard let environment = (context as? LoomUIContextProviding)?.loomUI else {
        return ViewController()
    }
    let formatter = DateFormatter()
    formatter.dateStyle = .short
    formatter.timeStyle = .medium

    let libraries = LoomLibraries([LoomTelegramLibraries.taugram])
    libraries.implementSource("taugram.mcpLog") { _, _, push in
        let disposable = (TauMCPServer.shared.log |> deliverOnMainQueue).start(next: { log in
            let entries: [Value] = log.enumerated().map { index, entry in
                let mark = entry.ok ? "✓" : "✕"
                let text = "\(mark) \(formatter.string(from: entry.date)) — \(entry.method)\n\(entry.detail)"
                return .record([
                    "id": .string("\(index)"),
                    "text": .string(text),
                    "ok": .bool(entry.ok),
                ])
            }
            push(.record(["ready": .bool(true), "entries": .list(entries)]))
        })
        return { disposable.dispose() }
    }
    libraries.implementAction("taugram.mcpClear") { _, _ in
        TauMCPServer.shared.clearLog()
    }

    return LoomScreens.make(
        .bundled(id: "tau.mcplog", bundle: .module),
        environment: environment,
        account: context,
        libraries: libraries
    ) ?? ViewController()
}

func toggleTauMCP(window: Window) {
    let enabled = TauSettings.shared.current.mcpEnabled
    let apply: (Bool) -> Void = { value in
        TauSettings.shared.update { current in
            var current = current
            current.mcpEnabled = value
            return current
        }
    }
    if enabled {
        apply(false)
        return
    }
    verifyAlert(for: window, header: L.tau.mcpEnableHeader, information: L.tau.mcpEnableInfo, ok: L.tau.mcpEnableAllow, successHandler: { _ in
        apply(true)
    })
}

func chooseTauMCPSharedChats(window: Window, context: any AccountContextProtocol) {
    let current = TauSettings.shared.current.mcpSelectedChats
    TauSettingsUIHooks.shared.selectChats(window, context, L.tau.mcpEnableSharedChatsTitle, current) { selected in
        TauSettings.shared.update { values in
            var values = values
            values.mcpSelectedChats = selected
            return values
        }
    }
}

func copyTauMCPConfig() {
    let config = TauMCPServer.shared.configJSON(port: TauSettings.shared.current.mcpPort)
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(config, forType: .string)
}
