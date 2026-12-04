import Foundation
import TGUIKit
import Localization
import TauSettings

func tauMenuTitles(_ item: TauMessageMenuItem) -> [String] {
    switch item {
    case .reply:
        return [L.message.contextReply1, L.chatMenu.replyToOption]
    case .quote:
        return [L.chat.messageContextQuote]
    case .copy:
        return [L.chat.contextCopyText, L.chat.copySelectedText]
    case .copyLink:
        return [L.messageContext.copyMessageLink1]
    case .translate:
        return [L.chat.contextTranslate]
    case .summarize:
        return [L.chat.contextSummarize]
    case .edit:
        return [L.message.contextEdit]
    case .pin:
        return [L.message.contextPin, L.message.contextUnpin]
    case .forward:
        return [L.message.contextForward]
    case .share:
        return [L.message.contextShare]
    case .select:
        return [L.message.contextSelect]
    case .saveMedia:
        return [L.chat.contextSaveMedia, L.chat.contextSaveAllPhotos, L.chat.contextSaveSelectedPhotos]
    case .copyMedia:
        return [L.chat.contextCopyMedia]
    case .saveGif:
        return [L.message.contextSaveGif, L.message.contextRemoveGif]
    case .report:
        return [L.message.contextReport]
    case .delete:
        return [L.message.contextDelete]
    }
}

func tauFilterMessageMenu(enabled: Bool, _ blocks: [[ContextMenuItem]]) -> [[ContextMenuItem]] {
    guard enabled else {
        return blocks
    }
    let hidden = TauSettings.shared.current.hiddenMenuItems.compactMap(TauMessageMenuItem.init(rawValue:))
    guard !hidden.isEmpty else {
        return blocks
    }
    let titles = Set(hidden.flatMap(tauMenuTitles))
    return blocks.map { block in
        block.filter { !titles.contains($0.title) }
    }
}
