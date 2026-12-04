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
        title: "Agent Activity",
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
    //TODOLANG
    let info = "AI agents such as Claude Code or Cursor will be able to read your chats through a server on this Mac (127.0.0.1 only, with a secret token).\n\nMessages from other people can contain instructions aimed at the agent. Only connect agents you trust, keep sending off or confirm every message, and revoke the token if it leaks.\n\nLocked and secret chats are never shared, and you can limit agents to chats you pick."
    //TODOLANG
    verifyAlert(for: window, header: "Allow Agent Access?", information: info, ok: "Allow", successHandler: { _ in
        apply(true)
    })
}

func chooseTauMCPSharedChats(window: Window, context: any AccountContextProtocol) {
    let current = TauSettings.shared.current.mcpSelectedChats
    //TODOLANG
    TauSettingsUIHooks.shared.selectChats(window, context, "Chats Shared with Agents", current) { selected in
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
