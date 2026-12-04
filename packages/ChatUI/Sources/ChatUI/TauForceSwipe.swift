import Cocoa
import TGUIKit
import SwiftSignalKit
import Localization
import TauSettings

final class TauForceSwipe {
    private weak var item: (any ChatHistoryMessageRow)?
    private var completeReveal: (() -> Void)?
    private let disposable = MetaDisposable()

    deinit {
        self.disposable.dispose()
    }

    private var action: TauSwipeAction? {
        return TauSettings.shared.current.forceSwipeAction.flatMap(TauSwipeAction.init(rawValue:))
    }

    func begin(_ item: any ChatHistoryMessageRow, completeReveal: @escaping () -> Void) {
        self.item = item
        self.completeReveal = completeReveal
    }

    func handlePress(window: Window) -> Bool {
        guard window.inLiveSwiping, let item = self.item, let action = self.action else {
            return false
        }
        let finish = self.completeReveal
        self.item = nil
        self.completeReveal = nil
        finish?()
        window.abortSwiping()
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        self.perform(action, item: item)
        return true
    }

    private func perform(_ action: TauSwipeAction, item: any ChatHistoryMessageRow) {
        switch action {
        case .forward:
            _ = item.historyRowActions.forward()
        case .edit:
            _ = item.historyRowActions.edit()
        case .react:
            _ = item.historyRowActions.react()
        case .copy:
            self.invokeMenu(item, titles: tauMenuTitles(.copy))
        case .pin:
            self.invokeMenu(item, titles: tauMenuTitles(.pin))
        case .select:
            self.invokeMenu(item, titles: tauMenuTitles(.select))
        case .delete:
            self.invokeMenu(item, titles: tauMenuTitles(.delete))
        case .saveToSaved:
            self.invokeMenu(item, titles: tauMenuTitles(.forward), submenuTitle: L.peer.savedMessages)
        }
    }

    private func invokeMenu(_ item: any ChatHistoryMessageRow, titles: [String], submenuTitle: String? = nil) {
        guard let message = item.message else {
            return
        }
        let signal = chatMenuItems(for: message, entry: item.entry, textLayout: nil, chatInteraction: item.chatInteraction, tauUnfiltered: true) |> take(1) |> deliverOnMainQueue
        self.disposable.set(signal.start(next: { items in
            guard let found = items.first(where: { titles.contains($0.title) }) else {
                return
            }
            if let submenuTitle {
                let target = found.submenu?.items.compactMap { $0 as? ContextMenuItem }.first(where: { $0.title == submenuTitle })
                target?.handler?()
            } else {
                found.handler?()
            }
        }))
    }
}
