import Cocoa
import SwiftSignalKit
import TauSettings
import ApiCredentials

public enum TauUpdatePrompt {
    public private(set) static var isEnabled = false

    public static func start(sparkle: Bool) {
        assert(Thread.isMainThread)
        guard !isEnabled, TauUpdater.isActive(sparkle: sparkle) else {
            return
        }
        isEnabled = true
        TauUpdater.shared.onAutoCheckFound = { release in
            offer(release)
        }
        TauUpdater.shared.start()
    }

    public static func applicationWillTerminate() {
        guard isEnabled else {
            return
        }
        TauUpdater.shared.commitPendingSwap()
    }

    public static func checkNow() {
        assert(Thread.isMainThread)
        guard isEnabled else {
            return
        }
        TauUpdater.shared.check { result in
            switch result {
            case .upToDate:
                show(title: L.tau.updateUpToDateTitle, text: L.tau.updateUpToDateText(TauUpdater.shared.state.current), buttons: [L.tau.updateOK])
            case let .available(release):
                offer(release)
            case .failed(.busy):
                break
            case .failed:
                show(title: L.tau.updateCheckFailedTitle, text: L.tau.updateCheckFailedText, buttons: [L.tau.updateOK])
            }
        }
    }

    static func offer(_ release: TauUpdateRelease) {
        let state = TauUpdater.shared.state
        let title = L.tau.updateAvailableTitle(release.tagName)
        if state.canInstall {
            let choice = show(title: title, text: L.tau.updateAvailableText(state.current), buttons: [L.tau.updateInstall, L.tau.updateOpenPage, L.tau.updateLater])
            switch choice {
            case 0:
                install(release)
            case 1:
                NSWorkspace.shared.open(release.page)
            default:
                break
            }
        } else {
            let reason = reasonText(state.installBlocker ?? .location(.notBundle))
            let choice = show(title: title, text: reason + "\n\n" + L.tau.updateManualText, buttons: [L.tau.updateOpenPage, L.tau.updateLater])
            if choice == 0 {
                NSWorkspace.shared.open(release.page)
            }
        }
    }

    private static func install(_ release: TauUpdateRelease) {
        TauUpdater.shared.install(release) { error in
            guard let error = error else {
                NSApp.terminate(nil)
                return
            }
            if case .busy = error {
                return
            }
            let choice = show(title: L.tau.updateInstallFailedTitle, text: reasonText(error), buttons: [L.tau.updateOpenPage, L.tau.updateOK])
            if choice == 0 {
                NSWorkspace.shared.open(release.page)
            }
        }
    }

    static func reasonText(_ error: TauUpdateError) -> String {
        switch error {
        case .location(.diskImage):
            return L.tau.updateReasonDiskImage
        case .location(.translocated):
            return L.tau.updateReasonTranslocated
        case .location(.notWritable):
            return L.tau.updateReasonNotWritable
        case .location(.sharedFolder):
            return L.tau.updateReasonSharedFolder
        case .untrusted:
            return L.tau.updateReasonUnsigned
        case .location(.notBundle), .location(.ok):
            return L.tau.updateReasonLocalBuild
        case .unsupportedSystem:
            return L.tau.updateReasonSystem
        case .network, .badResponse, .noAsset:
            return L.tau.updateReasonNetwork
        case .signature, .checksum, .codesign, .version:
            return L.tau.updateReasonVerification
        case let .unpack(detail):
            return L.tau.updateReasonOther(detail)
        case .launch, .busy:
            return L.tau.updateReasonOther("")
        }
    }

    @discardableResult
    private static func show(title: String, text: String, buttons: [String]) -> Int {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        for button in buttons {
            alert.addButton(withTitle: button)
        }
        let response = alert.runModal()
        return response.rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
    }
}

func tauUpdaterStateSignal() -> Signal<TauUpdateState, NoError> {
    return Signal { subscriber in
        let updater = TauUpdater.shared
        subscriber.putNext(updater.state)
        let id = updater.addObserver {
            subscriber.putNext(updater.state)
        }
        return ActionDisposable {
            Queue.mainQueue().async {
                updater.removeObserver(id)
            }
        }
    } |> runOn(Queue.mainQueue())
}
