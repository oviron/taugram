import Cocoa
import TGUIKit
import SwiftSignalKit
import TelegramContext
import InputDataUI
import LoomCore
import LoomUI
import LoomTelegram
import TauSettings

func TauMessageMenuController(context: any AccountContextProtocol) -> ViewController {
    guard let environment = (context as? LoomUIContextProviding)?.loomUI else {
        return ViewController()
    }
    let libraries = LoomLibraries([LoomTelegramLibraries.taugram])
    libraries.implementSource("taugram.messageMenu") { _, _, push in
        let signal = TauSettings.shared.signal |> map { $0.hiddenMenuItems } |> distinctUntilChanged |> deliverOnMainQueue
        let disposable = signal.start(next: { hidden in
            let items: [Value] = TauMessageMenuItem.allCases.map { item in
                .record([
                    "id": .string(item.rawValue),
                    "title": .string(item.title),
                    "on": .bool(!hidden.contains(item.rawValue)),
                ])
            }
            push(.record(["ready": .bool(true), "items": .list(items)]))
        })
        return { disposable.dispose() }
    }
    libraries.implementAction("taugram.menuToggle") { args, _ in
        guard let raw = args.first?.text, let item = TauMessageMenuItem(rawValue: raw) else { return }
        TauSettings.shared.update { current in
            var current = current
            if let index = current.hiddenMenuItems.firstIndex(of: item.rawValue) {
                current.hiddenMenuItems.remove(at: index)
            } else {
                current.hiddenMenuItems.append(item.rawValue)
            }
            return current
        }
    }
    return LoomScreens.make(
        .bundled(id: "tau.messagemenu", bundle: .module),
        environment: environment,
        account: context,
        title: "Message Menu",
        libraries: libraries
    ) ?? ViewController()
}
