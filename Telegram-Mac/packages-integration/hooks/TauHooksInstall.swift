import Cocoa
import TGUIKit
import ChatUI
import SettingsUI
import TauSettingsUI
import ThemeSettings
import ChatHistoryModel
import InAppSettings
import Localization
import TelegramTheme
import TelegramContext
import Postbox
import TelegramCore
import TelegramUtils
import TauSettings
import AlertsUI
import SwiftSignalKit
import Translate
import SelectPeersUI

private let tauSettingsIcon = generateTauSettingsIcon()

private final class TauGoogleTranslationService: ExperimentalInternalTranslationService {
    func translate(texts: [AnyHashable: String], fromLang: String, toLang: String) -> Signal<[AnyHashable: String]?, NoError> {
        var signal: Signal<[AnyHashable: String], NoError> = .single([:])
        for (key, text) in texts {
            signal = signal |> mapToSignal { current -> Signal<[AnyHashable: String], NoError> in
                if text.isEmpty {
                    return .single(current)
                }
                return Translate.translateText(text: text, from: fromLang == "auto" ? nil : fromLang, to: toLang)
                |> map { value -> [AnyHashable: String] in
                    var current = current
                    current[key] = value.result
                    return current
                }
                |> `catch` { _ -> Signal<[AnyHashable: String], NoError> in
                    return .single(current)
                }
            }
        }
        return signal |> map { Optional($0) }
    }
}

func installTaugramSettingsHooks(_ hooks: inout SettingsNavigationHooks) {
    var tauHooks = TauSettingsUIHooks()
    tauHooks.makeChatPreview = { context in
        return makeTauChatPreview(context: context)
    }
    tauHooks.selectChats = { window, context, title, selected, completion in
        let selectedIds = Set(selected.map { PeerId($0) })
        _ = selectModalPeers(window: window, context: context, title: title, behavior: SelectChatsBehavior(settings: [.contacts, .remote, .groups, .channels, .bots]), selectedPeerIds: selectedIds).start(next: { peerIds in
            completion(peerIds.map { $0.toInt64() })
        })
    }
    TauSettingsUIHooks.install(tauHooks)
    engineExperimentalInternalTranslationService = TauGoogleTranslationService()
    themeSettingsUpdateGuard = { current, updated in
        return tauOLEDThemeGuard(current: current, updated: updated)
    }
    DispatchQueue.main.async {
        TauAppIconManager.applyStored()
        installTauGhostMenuItem()
    }
    hooks.taugram = SettingsTaugramEntry(icon: {
        return tauSettingsIcon
    }, makeController: { context in
        return TauSettingsController(context: context)
    })
}

func presentTaugramConsentIfNeeded(window: Window) {
    DispatchQueue.main.async {
        installTauChatLock(window: window)
        showTauConsentIfNeeded(for: window)
    }
}

private func makeTauChatPreview(context: any AccountContextProtocol) -> TauChatPreviewHook? {
    guard let context = context as? AccountContext else {
        return nil
    }
    let chatInteraction = ChatInteraction(chatLocation: .peer(PeerId(0)), context: context, isLogInteraction: false, disableSelectAbility: true)
    let preview = ChatLoomAppearancePreview(interaction: chatInteraction, layout: .editor)
    let user1 = TelegramUser(id: PeerId(1), accessHash: nil, firstName: L.appearanceSettings.chatPreviewUserName1, lastName: "", username: nil, phone: nil, photo: [], botInfo: nil, restrictionInfo: nil, flags: [], emojiStatus: nil, usernames: [], storiesHidden: nil, nameColor: nil, backgroundEmojiId: nil, profileColor: nil, profileBackgroundEmojiId: nil, subscriberCount: nil, verificationIconFileId: nil)
    let user2 = TelegramUser(id: PeerId(2), accessHash: nil, firstName: L.appearanceSettings.chatPreviewUserName2, lastName: "", username: nil, phone: nil, photo: [], botInfo: nil, restrictionInfo: nil, flags: [], emojiStatus: nil, usernames: [], storiesHidden: nil, nameColor: nil, backgroundEmojiId: nil, profileColor: nil, profileBackgroundEmojiId: nil, subscriberCount: nil, verificationIconFileId: nil)
    let peers = SimpleDictionary<PeerId, Peer>([user1.id: user1, user2.id: user2])
    let first = Message(stableId: 0, stableVersion: 0, id: MessageId(peerId: user1.id, namespace: 0, id: 1), globallyUniqueId: 0, groupingKey: nil, groupInfo: nil, threadId: nil, timestamp: 60 * 18 + 60 * 60 * 18, flags: [], tags: [], globalTags: [], localTags: [], customTags: [], forwardInfo: nil, author: user1, text: L.appearanceSettings.chatPreview1, attributes: [], media: [], peers: peers, associatedMessages: SimpleDictionary(), associatedMessageIds: [], associatedMedia: [:], associatedThreadInfo: nil, associatedStories: [:])
    let second = Message(stableId: 1, stableVersion: 0, id: MessageId(peerId: user1.id, namespace: 0, id: 0), globallyUniqueId: 0, groupingKey: nil, groupInfo: nil, threadId: nil, timestamp: 60 * 20 + 60 * 60 * 18, flags: [.Incoming], tags: [], globalTags: [], localTags: [], customTags: [], forwardInfo: nil, author: user2, text: L.appearanceSettings.chatPreview2, attributes: [ReplyMessageAttribute(messageId: first.id, threadMessageId: nil, quote: nil, isQuote: false, innerSubject: nil)], media: [], peers: peers, associatedMessages: SimpleDictionary([first.id: first]), associatedMessageIds: [], associatedMedia: [:], associatedThreadInfo: nil, associatedStories: [:])
    let third = Message(stableId: 2, stableVersion: 0, id: MessageId(peerId: user1.id, namespace: 0, id: 1), globallyUniqueId: 0, groupingKey: nil, groupInfo: nil, threadId: nil, timestamp: 60 * 22 + 60 * 60 * 18, flags: [], tags: [], globalTags: [], localTags: [], customTags: [], forwardInfo: nil, author: user1, text: L.appearanceSettings.chatPreview3, attributes: [], media: [], peers: peers, associatedMessages: SimpleDictionary(), associatedMessageIds: [], associatedMedia: [:], associatedThreadInfo: nil, associatedStories: [:])
    return TauChatPreviewHook(
        update: { presentation in
            let entries: [ChatHistoryEntry] = [first, second, third].map { message in
                .MessageEntry(message, MessageIndex(message), true, presentation.bubbled ? .bubble : .list, .Full(rank: nil, rankType: .none, header: .normal), nil, ChatHistoryEntryData(nil, MessageEntryAdditionalData(), AutoplayMediaPreferences.defaultSettings))
            }
            preview.update(entries: entries, presentation: presentation)
        },
        makeControl: {
            preview.makeControl()
        },
        height: { width in
            preview.height(width: width)
        }
    )
}
