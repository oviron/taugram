import Cocoa
import SwiftSignalKit
import TauSettings
import Localization

public func toggleTauGhostMode() {
    TauSettings.shared.toggleGhostMode()
}

private final class TauGhostMenuTarget: NSObject {
    @objc func toggle(_ sender: Any?) {
        toggleTauGhostMode()
    }
}

private let ghostMenuTarget = TauGhostMenuTarget()
private let ghostMenuDisposable = MetaDisposable()

public func installTauGhostMenuItem() {
    guard let menu = NSApp.mainMenu?.item(at: 0)?.submenu else {
        return
    }
    let item = NSMenuItem(title: L.tau.ghostMenuTitle, action: #selector(TauGhostMenuTarget.toggle(_:)), keyEquivalent: "g")
    item.keyEquivalentModifierMask = [.command, .option]
    item.target = ghostMenuTarget
    menu.insertItem(item, at: min(2, menu.numberOfItems))
    ghostMenuDisposable.set((combineLatest(TauSettings.shared.signal, languageSignal) |> deliverOnMainQueue).start(next: { values, _ in
        item.title = L.tau.ghostMenuTitle
        item.isHidden = !values.dangerousFeaturesAllowed
        item.state = tauGhostModeIsOn(values.ghost) ? .on : .off
    }))
}
