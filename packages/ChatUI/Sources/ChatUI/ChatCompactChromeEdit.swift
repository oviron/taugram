import Cocoa
import TelegramUtils
import DateUtils
import Localization
import Postbox
import TelegramCore
import TelegramTheme
import TelegramContext
import TGUIKit

extension ChatCompactChrome {
    struct Edit {
        let label: ChatHostSelectableText?
        let frame: CGRect?
        let lead: CGFloat
        let fullDateSuffix: String
    }

    static func supportsEdit(_ message: Message, interaction: ChatInteraction) -> Bool {
        true
    }

    static func edit(_ message: Message, interaction: ChatInteraction, presentation: TelegramPresentationTheme, isIncoming: Bool, lead: CGFloat, isList: Bool = false,
                     color: NSColor? = nil, group: [Message] = []) -> Edit?? {
        let attribute = group.compactMap(\.editedAttribute).min(by: { $0.date < $1.date }) ?? message.editedAttribute
        let deleted = message.tauDeletedAttribute
        guard attribute != nil || deleted != nil else { return .some(nil) }
        guard attribute == nil || supportsEdit(message, interaction: interaction) else { return nil }
        let context = interaction.interactionContext
        var suffix = attribute.map { " (\(DateSelectorUtil.chatFullDateFormatter.string(from: Date(timeIntervalSince1970: TimeInterval($0.date)))))" } ?? ""
        if let deleted {
            suffix = tauDeletedFullDate(suffix, attribute: deleted)
        }
        let editedVisible = attribute.map { !$0.isHidden && !interaction.isLogInteraction && !message.isScheduledMessage && message.id.peerId != context.peerId } ?? false
        guard editedVisible || deleted != nil else { return Edit(label: nil, frame: nil, lead: lead, fullDateSuffix: suffix) }
        let textColor = deleted != nil ? (color ?? ((isList || isIncoming) ? presentation.colors.redUI : presentation.chat.grayText(isIncoming, true))) : (color ?? (isList ? presentation.colors.grayText : presentation.chat.grayText(isIncoming, true)))
        let textFont: NSFont = isList ? .normal(.short) : .normal(.small)
        let editedString: String? = editedVisible ? (primaryEdit(message, interaction: interaction, group: group)?.label ?? L.chat.messageEdited) : nil
        let labelString: NSAttributedString
        if deleted != nil {
            let editedLayout = editedString.map { s -> TextViewLayout in
                let l = TextViewLayout(.initialize(string: s, color: textColor, font: textFont), maximumNumberOfLines: 1)
                l.measure(width: .greatestFiniteMagnitude)
                return l
            }
            labelString = tauDeletedLabel(edited: editedLayout, color: textColor, font: textFont).attributedString
        } else {
            labelString = NSAttributedString.initialize(string: editedString ?? L.chat.messageEdited, color: textColor, font: textFont)
        }
        guard let label = line(labelString, interactions: TextViewInteractions()) else { return nil }
        var rect = NSMakeSize(.greatestFiniteMagnitude, ChatCompactRowGeometry.rightHeight).bounds.focus(label.layoutSize)
        rect.origin.x = lead + 2
        return Edit(label: label, frame: rect, lead: rect.maxX, fullDateSuffix: suffix)
    }

    static func primaryEdit(_ message: Message, interaction: ChatInteraction, group: [Message] = []) -> (label: String, time: String)? {
        let context = interaction.interactionContext
        guard let attribute = group.compactMap(\.editedAttribute).min(by: { $0.date < $1.date }) ?? message.editedAttribute,
              !attribute.isHidden, !interaction.isLogInteraction, !message.isScheduledMessage, message.id.peerId != context.peerId,
              primaryEditedDate(context) else { return nil }
        let date = Date(timeIntervalSince1970: TimeInterval(attribute.date))
        if Calendar.current.isDateInToday(date) {
            return (L.chatRow.edited("\(L.time.today) \(L.time.at)"), tauChatTimeFormatter.string(from: date))
        } else if Calendar.current.isDateInYesterday(date) {
            return (L.chatRow.edited("\(L.time.yesterday) \(L.time.at)"), tauChatTimeFormatter.string(from: date))
        }
        return (L.chat.messageEdited, DateUtils.string(forLastSeen: attribute.date))
    }

    private static func primaryEditedDate(_ context: any AccountContextProtocol) -> Bool {
        #if LOOM_BENCH
        if ProcessInfo.processInfo.environment["SCREENLAB_PRIMARY_EDITED_DATE"] == "1" { return true }
        #endif
        return context.appConfiguration.getBoolValue("message_primary_edited_date", orElse: false)
    }

    static func stampTime(_ message: Message, group: [Message] = [], interaction: ChatInteraction, date: Date) -> String {
        if message.timestamp == scheduleWhenOnlineTimestamp { return L.chat.dateScheduledUntilOnline }
        return primaryEdit(message, interaction: interaction, group: group)?.time
            ?? ChatCompactTextItem.repeatPrefix(message) + (interaction.mode == .scheduled ? botPrefix(message) : "") + tauChatTimeFormatter.string(from: date)
    }

    static func supportsEdit(_ messages: [Message], interaction: ChatInteraction) -> Bool {
        messages.allSatisfy { supportsEdit($0, interaction: interaction) }
    }

    static func addEdit(_ edit: Edit, stamp: CGRect) -> ChatLoomTextBubble.Text?? {
        guard let label = edit.label, let rect = edit.frame else { return .some(nil) }
        let origin = rect.offsetBy(dx: stamp.minX, dy: stamp.minY)
        guard ChatLoomTextBubble.valid(origin) else { return nil }
        return ChatLoomTextBubble.Text(label, drawingSize: label.host.size, origin: origin.origin)
    }
}
