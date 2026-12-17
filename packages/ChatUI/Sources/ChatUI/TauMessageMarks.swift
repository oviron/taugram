import Cocoa
import TGUIKit
import TelegramCore
import Postbox
import SwiftSignalKit
import TelegramTheme
import TelegramContext
import TelegramUtils
import Localization
import MessageUtils

func tauDeletedLabel(edited: TextViewLayout?, color: NSColor, font: NSFont) -> TextViewLayout {
    //TODOLANG
    var string = "deleted"
    if let edited {
        string += " · " + edited.attributedString.string
    }
    let layout = TextViewLayout(.initialize(string: string, color: color, font: font), maximumNumberOfLines: 1)
    layout.measure(width: .greatestFiniteMagnitude)
    return layout
}

func tauDeletedFullDate(_ fullDate: String, attribute: TauDeletedMessageAttribute) -> String {
    let date = DateSelectorUtil.chatFullDateFormatter.string(from: Date(timeIntervalSince1970: TimeInterval(attribute.date)))
    //TODOLANG
    return "\(fullDate)\nDeleted: \(date)"
}

private func editHistoryVersions(message: Message, history: TauEditHistoryMessageAttribute) -> [(title: String, text: String)] {
    var versions: [(title: String, text: String)] = []
    for (i, version) in history.versions.enumerated() {
        let date = DateSelectorUtil.chatFullDateFormatter.string(from: Date(timeIntervalSince1970: TimeInterval(version.date)))
        //TODOLANG
        let title = i == 0 ? "ORIGINAL · \(date)" : "VERSION \(i + 1) · \(date)"
        versions.append((title.uppercased(), version.text))
    }
    var currentDate = message.timestamp
    for attribute in message.attributes {
        if let attribute = attribute as? EditedMessageAttribute {
            currentDate = attribute.date
        }
    }
    let date = DateSelectorUtil.chatFullDateFormatter.string(from: Date(timeIntervalSince1970: TimeInterval(currentDate)))
    //TODOLANG
    versions.append(("CURRENT · \(date)".uppercased(), message.text))
    return versions
}

final class TauEditHistoryModalController: ModalViewController {
    private let versions: [(title: String, text: String)]

    init(versions: [(title: String, text: String)]) {
        self.versions = versions
        super.init(frame: NSMakeRect(0, 0, 380, 420))
        self.bar = .init(height: 0)
    }

    override var modalHeader: (left: ModalHeaderData?, center: ModalHeaderData?, right: ModalHeaderData?)? {
        let left = ModalHeaderData(image: theme.icons.modalClose, handler: { [weak self] in
            self?.close()
        })
        //TODOLANG
        return (left, ModalHeaderData(title: "Edit History"), nil)
    }

    override var dynamicSize: Bool {
        return false
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        let scrollView = ScrollView(frame: self.bounds)
        scrollView.autoresizingMask = [.width, .height]
        scrollView.backgroundColor = theme.colors.listBackground

        let contentWidth: CGFloat = 380
        let horizontalInset: CGFloat = 16
        let cardWidth = contentWidth - horizontalInset * 2
        let textInset: CGFloat = 14
        let innerWidth = cardWidth - textInset * 2

        let documentView = View(frame: NSMakeRect(0, 0, contentWidth, 0))
        documentView.backgroundColor = theme.colors.listBackground

        let modalHeaderHeight: CGFloat = 56
        var y: CGFloat = modalHeaderHeight + 16
        for version in self.versions {
            let headerLayout = TextViewLayout(.initialize(string: version.title, color: theme.colors.listGrayText, font: .normal(.small)), maximumNumberOfLines: 2)
            headerLayout.measure(width: innerWidth)
            let headerView = TextView(frame: NSMakeRect(horizontalInset + textInset, y, headerLayout.layoutSize.width, headerLayout.layoutSize.height))
            headerView.backgroundColor = theme.colors.listBackground
            headerView.isSelectable = false
            headerView.update(headerLayout)
            documentView.addSubview(headerView)
            y += headerLayout.layoutSize.height + 6

            let text = version.text.isEmpty ? " " : version.text
            let bodyLayout = TextViewLayout(.initialize(string: text, color: theme.colors.text, font: .normal(.text)))
            bodyLayout.measure(width: innerWidth)
            let cardHeight = bodyLayout.layoutSize.height + 20
            let card = View(frame: NSMakeRect(horizontalInset, y, cardWidth, cardHeight))
            card.backgroundColor = theme.colors.background
            card.layer?.cornerRadius = 10

            let bodyView = TextView(frame: NSMakeRect(textInset, 10, bodyLayout.layoutSize.width, bodyLayout.layoutSize.height))
            bodyView.backgroundColor = theme.colors.background
            bodyView.isSelectable = true
            bodyView.update(bodyLayout)
            card.addSubview(bodyView)

            documentView.addSubview(card)
            y += cardHeight + 16
        }

        documentView.setFrameSize(NSMakeSize(contentWidth, max(y, 420)))
        scrollView.documentView = documentView
        self.view.addSubview(scrollView)
        self.readyOnce()
    }
}

func showTauEditHistory(context: any AccountContextProtocol, message: Message) {
    guard let history = message.tauEditHistoryAttribute else {
        return
    }
    let modalController = TauEditHistoryModalController(versions: editHistoryVersions(message: message, history: history))
    showModal(with: modalController, for: context.window)
}
