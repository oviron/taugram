#if DEBUG
import AssistantStudio
import ChatListUI
import ChatUI
import Cocoa
import TGUIKit
import Colors
import HiddenChats
import LoomUI
import LoomCore
import LoomTelegram
import LoomTools
import LoomStore
import LoomTelegramAPI
import LoomPlugins
import Postbox
import SwiftSignalKit
import TelegramCore
import TelegramTheme
import ColorPalette
import SettingsUI
import InputDataUI
import Localization

enum LoomDebugPreview {
    private static let disposable = MetaDisposable()

    static func canOpen(_ media: Media) -> Bool {
        guard let file = media as? TelegramMediaFile, let name = file.fileName else { return false }
        return LoomFile.canOpen(fileName: name)
    }

    static func open(context: AccountContext, media: Media) {
        guard let file = media as? TelegramMediaFile, let name = file.fileName, LoomFile.canOpen(fileName: name) else { return }
        disposable.set((context.account.postbox.mediaBox.resourceData(file.resource) |> filter { $0.complete } |> take(1) |> deliverOnMainQueue).start(next: { data in
            guard let bytes = MediaBoxContent.read(path: data.storagePath), let source = try? LoomFile.source(bytes, fileName: name) else { return }
            LoomDebugEditor.open(source: source, fileName: name)
        }))
    }
}

enum LoomDebugEditor {
    private static var monitor: Any?

    private static let themeExport = DispatchQueue(label: "loom-theme-export", qos: .utility)

    static func exportTheme(to directory: URL) {
        telegramLoomUI.refresh()
        let themes = LoomEditorTools.themes.map { entry -> (name: String, theme: LoomTheme) in
            var theme = entry.theme
            if let images = theme.images {
                theme.images = { name in
                    Thread.isMainThread ? images(name) : DispatchQueue.main.sync { images(name) }
                }
            }
            return (entry.name, theme)
        }
        let imageNames = LoomEditorTools.imageNames
        themeExport.async {
            LoomTheme.exportThemes(themes, to: directory, imageNames: imageNames)
        }
    }

    static func installLiveReload() {
        LoomScreenSource.developmentResolver = { telegramLoomUI.resolver }
        guard let root = checkoutRoot() else { return }
        let prelude = root.appendingPathComponent(LoomPrelude.repositoryPath)
        let libraries = LoomTelegramLibraries.registry()
        libraries.declare(TelegramReadLibrary.declaration)
        let registry = LoomLiveRegistry(root: root, prelude: LoomPrelude.telegram, preludePath: LoomPrelude.repositoryPath, libraries: libraries, readPrelude: {
            (try? String(contentsOf: prelude, encoding: .utf8)).map(LoomPrelude.expand)
        }, readStrings: {
            checkoutStrings(root.appendingPathComponent("Telegram-Mac"))
        })
        LoomLiveRegistry.shared = registry
        LoomScreenSource.liveDocuments = (registry.revisions, registry.register)
        LoomScreenResolver.developmentPrelude = { registry.prelude }
    }

    private static func checkoutRoot() -> URL? {
        if let path = ProcessInfo.processInfo.environment["TG_LOOM_SOURCE_ROOT"] {
            return path.isEmpty ? nil : URL(fileURLWithPath: path, isDirectory: true)
        }
        for start in [URL(fileURLWithPath: #filePath).deletingLastPathComponent(), URL(fileURLWithPath: FileManager.default.currentDirectoryPath)] {
            var candidate = start
            while candidate.path != "/" {
                if FileManager.default.fileExists(atPath: candidate.appendingPathComponent("packages/Loom/Package.swift").path) {
                    return candidate
                }
                candidate.deleteLastPathComponent()
            }
        }
        return nil
    }

    private static func checkoutStrings(_ root: URL) -> [String: [String: String]]? {
        guard let directories = try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) else { return nil }
        var edited: [String: [String: String]] = [:]
        for directory in directories where directory.pathExtension == "lproj" {
            let language = directory.deletingPathExtension().lastPathComponent
            let url = directory.appendingPathComponent("Localizable.strings")
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            if language == "en" {
                guard let changes = reloadEnglishCatalog(from: url) else { return nil }
                if !changes.isEmpty { edited[language] = changes }
                continue
            }
            let changes: [String: String]? = autoreleasepool {
                guard let table = try? LoomDirectoryHost.loadCheckoutStrings(url) else { return nil }
                let baseline = Bundle.main.url(forResource: "Localizable", withExtension: "strings", subdirectory: nil, localization: language)
                    .map(LoomDirectoryHost.loadStrings) ?? [:]
                return table.filter { baseline[$0.key] != $0.value }
            }
            guard let changes else { continue }
            if !changes.isEmpty { edited[language] = changes }
        }
        return edited
    }

    static func checkoutLocalization(_ key: String) -> String? {
        guard let registry = LoomLiveRegistry.shared else { return nil }
        let language = appCurrentLanguage
        if let edited = registry.localized(key, language: language.primaryLanguage.languageCode) { return edited }
        if let secondary = language.secondaryLanguage, let edited = registry.localized(key, language: secondary.languageCode) { return edited }
        return nil
    }

    static func install() {
        LoomDemoBrowser.extendConfiguration = { config in
            config.demoTools?.agent = { agentTools }
        }
        LoomDemoBrowser.checkoutSource = { LoomLiveRegistry.shared?.checkoutSource(for: $0) }
        DeveloperLoomTools.resetOverrides = { resetOverrides() }
        if let overrides = telegramLoomUI.resolver.directory {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { exportTheme(to: overrides.appendingPathComponent("theme")) }
        }
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            guard flags == [.command, .option], event.charactersIgnoringModifiers?.lowercased() == "l" || event.keyCode == 37 else { return event }
            openFront()
            return nil
        }
    }

    static func openFront() {
        guard let account = appDelegate?.activeContext(for: nil) else { return }
        let id = LoomScreenController.front?.screenId
        LoomDeveloperWindow.openScreen(context: account, id: id == "developer.workspace" ? nil : id)
    }

    static func resetOverrides() {
        guard let directory = telegramLoomUI.resolver.directory else { return }
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.lastPathComponent != "theme" {
            try? FileManager.default.removeItem(at: file)
        }
    }

    static var bundledScreens: [String: URL] {
        Dictionary(LoomScreenCatalog.bundledScreens().map { ($0.id, $0.url) }, uniquingKeysWith: { a, _ in a })
    }

    static func open(source: String, fileName: String) {
        LoomEditorWindow.present(LoomEditorConfiguration.chatFile(name: fileName, source: source, bundledScreens: bundledScreens, resolver: telegramLoomUI.resolver, context: telegramLoomUI.refresh(), completion: LoomEditorTools.completion, themes: LoomEditorTools.themes))
    }

    static let agentTools: LoomAgentTools? = {
        guard let overrides = telegramLoomUI.resolver.directory else { return nil }
        let host = LoomDirectoryHost(
            bundled: { bundledScreens },
            overrides: overrides,
            renderDirectory: FileManager.default.temporaryDirectory.appendingPathComponent("loom-renders"),
            prelude: LoomPrelude.telegram,
            vocabulary: LoomDocs.HostVocabulary(colors: telegramLoomUI.context.theme.colors.keys.sorted(), fonts: telegramLoomUI.context.theme.fontSizes.keys.sorted(), images: LoomEditorTools.imageNames),
            context: { telegramLoomUI.refresh() },
            themes: { LoomEditorTools.themes },
            strings: { LoomEditorTools.englishStrings },
            signer: telegramLoomUI.resolver.signer,
            requireSignatures: telegramLoomUI.resolver.requireSignatures
        )
        host.onDemo = { source, title, id in
            if let id = id, let bundled = LoomScreenCatalog.bundledScreens().first(where: { $0.id == id }),
               var config = LoomScreenCatalog.editorConfiguration(id: id, bundledURL: bundled.url, environment: telegramLoomUI, completion: LoomEditorTools.completion, themes: LoomEditorTools.themes) {
                config.source = source
                config.title = title
                LoomEditorWindow.present(config)
            } else {
                let page = LoomGalleryPage(id: id ?? title, section: "", title: title, summary: "", source: source)
                if page.isMessageFinder {
                    LoomEditorWindow.present(LoomGallery.configuration(page, context: telegramLoomUI.refresh(), prelude: telegramLoomUI.resolver.effectivePrelude, completion: LoomEditorTools.completion, themes: LoomEditorTools.themes))
                } else {
                    LoomEditorWindow.present(LoomEditorConfiguration(title: title, source: source, context: telegramLoomUI.refresh(), prelude: telegramLoomUI.resolver.effectivePrelude, completion: LoomEditorTools.completion, themes: LoomEditorTools.themes))
                }
            }
        }
        return LoomAgentTools(host: host)
    }()
}

#endif
