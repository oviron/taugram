import XCTest
@testable import Localization

final class TauBundledLocalizationTests: XCTestCase {
    private func repoCatalog(code: String) throws -> EnglishFallbackCatalog {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("../../../../Telegram-Mac/\(code).lproj")
            .standardizedFileURL
        return EnglishFallbackCatalog(directory: url)
    }

    func testLanguageCodeNormalization() {
        XCTAssertEqual(normalizedBundledLanguageCode("ru"), "ru")
        XCTAssertEqual(normalizedBundledLanguageCode("RU_RU"), "ru")
        XCTAssertEqual(normalizedBundledLanguageCode("ru-BY"), "ru")
        XCTAssertEqual(normalizedBundledLanguageCode("uk"), "uk")
        XCTAssertEqual(normalizedBundledLanguageCode("pt"), "pt-BR")
        XCTAssertEqual(normalizedBundledLanguageCode("pt-br"), "pt-BR")
        XCTAssertNil(normalizedBundledLanguageCode("en"))
        XCTAssertNil(normalizedBundledLanguageCode("en-US"))
        XCTAssertNil(normalizedBundledLanguageCode("zh-hans"))
        XCTAssertNil(normalizedBundledLanguageCode(""))
    }

    func testTauKeyResolutionOrderAndFallback() throws {
        let ruCatalog = EnglishFallbackCatalog.table(LocalizedStringTable([
            "Tau.Test.Title": "Заголовок из бандла",
            "Tau.Test.Format": "%2$@ для %1$@",
            "Tau.Test.Empty": "",
            "NonTau.Key": "Не должно браться",
        ]))
        let lookup: (String, String, UInt64?) -> String? = { key, code, hash in
            guard normalizedBundledLanguageCode(code) == "ru" else {
                return nil
            }
            return ruCatalog.lookup(key, asciiHash: hash)
        }

        let primaryWithOverride = Language(languageCode: "ru", customPluralizationCode: nil, strings: [
            "Tau.Test.Title": "Из языкового пакета",
            "Tau.Test.Empty": "",
        ])
        let primaryWithoutTau = Language(languageCode: "custom-ru", customPluralizationCode: nil, strings: [
            "NonTau.Key": "Из пакета",
        ])
        let secondaryRu = Language(languageCode: "ru", customPluralizationCode: nil, strings: [
            "Tau.Test.FromSecondary": "Из вторичной таблицы",
        ])
        let secondaryWithOverride = Language(languageCode: "ru", customPluralizationCode: nil, strings: [
            "Tau.Test.Title": "Из вторичной таблицы",
        ])

        XCTAssertEqual(
            _LocalizedStringFor("Tau.Test.Title", primary: primaryWithOverride, secondary: nil, bundledLookup: lookup),
            "Из языкового пакета"
        )
        XCTAssertEqual(
            _LocalizedStringFor("Tau.Test.Format", primary: primaryWithOverride, secondary: secondaryRu, bundledLookup: lookup),
            "%2$@ для %1$@"
        )
        XCTAssertEqual(
            _LocalizedStringFor("Tau.Test.Title", primary: Language(languageCode: "ru", customPluralizationCode: nil, strings: [:]), secondary: secondaryWithOverride, bundledLookup: lookup),
            "Заголовок из бандла"
        )
        XCTAssertEqual(
            _LocalizedStringFor("Tau.Test.Title", primary: primaryWithoutTau, secondary: secondaryWithOverride, bundledLookup: lookup),
            "Из вторичной таблицы"
        )
        XCTAssertEqual(
            _LocalizedStringFor("Tau.Test.Title", primary: primaryWithoutTau, secondary: secondaryRu, bundledLookup: lookup),
            "Заголовок из бандла"
        )
        XCTAssertEqual(
            _LocalizedStringFor("Tau.Test.FromSecondary", primary: primaryWithoutTau, secondary: secondaryRu, bundledLookup: lookup),
            "Из вторичной таблицы"
        )
        XCTAssertNil(
            _LocalizedStringFor("Tau.Test.Missing", primary: primaryWithOverride, secondary: nil, returnNilIfMissing: true, bundledLookup: lookup)
        )
        XCTAssertNil(
            _LocalizedStringFor("Tau.Test.Empty", primary: primaryWithOverride, secondary: nil, returnNilIfMissing: true, bundledLookup: lookup)
        )
        XCTAssertEqual(
            _LocalizedStringFor("NonTau.Key", primary: Language(languageCode: "ru", customPluralizationCode: nil, strings: [:]), secondary: nil, returnNilIfMissing: true, bundledLookup: lookup),
            nil
        )
    }

    func testBundledCatalogLookupReturnsNilOnMissAcrossFormats() throws {
        let strings = [
            "Tau.Sample": "Пример",
            "Tau.Empty": "",
        ]
        let packedData = try PropertyListSerialization.data(fromPropertyList: strings, format: .binary, options: 0)
        let packed = EnglishFallbackCatalog.packed(try XCTUnwrap(BinaryPlistStringTable(data: packedData as NSData)))
        let table = EnglishFallbackCatalog.table(LocalizedStringTable(strings))

        for catalog in [packed, table] {
            XCTAssertEqual(catalog.lookup("Tau.Sample"), "Пример")
            XCTAssertNil(catalog.lookup("Tau.Empty"))
            XCTAssertNil(catalog.lookup("Tau.Missing"))
        }

        let ru = try repoCatalog(code: "ru")
        XCTAssertEqual(ru.lookup("Plugins.Title"), "Плагины")
        XCTAssertNil(ru.lookup("Tau.NonExistent.TestKey"))
    }

    func testRussianAndEnglishTauKeysMatch() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("../../../../Telegram-Mac")
            .standardizedFileURL
        let enData = try Data(contentsOf: root.appendingPathComponent("en.lproj/Localizable.strings"))
        let ruData = try Data(contentsOf: root.appendingPathComponent("ru.lproj/Localizable.strings"))
        let enDict = try XCTUnwrap(PropertyListSerialization.propertyList(from: enData, options: [], format: nil) as? [String: String])
        let ruDict = try XCTUnwrap(PropertyListSerialization.propertyList(from: ruData, options: [], format: nil) as? [String: String])
        let enTau = Set(enDict.keys.filter { $0.hasPrefix("Tau.") })
        let ruTau = Set(ruDict.keys.filter { $0.hasPrefix("Tau.") })
        XCTAssertFalse(enTau.isEmpty)
        XCTAssertEqual(enTau, ruTau)
        let allowedIdenticalKeys: Set<String> = [
            "Tau.Settings.Title",
            "Tau.Settings.TranslatorTelegram",
            "Tau.Settings.TranslatorGoogle",
            "Tau.Settings.SpeechModelSystemShort",
            "Tau.AppIcon.TauCeti",
            "Tau.AppIcon.OG",
            "Tau.AppIcon.Synthwave",
            "Tau.AppIcon.LiquidGlass",
            "Tau.SpeechModels.ParakeetV3.Title",
            "Tau.SpeechModels.WhisperLargeV3Turbo.Title",
        ]
        for key in ruTau {
            let enValue = try XCTUnwrap(enDict[key])
            let ruValue = try XCTUnwrap(ruDict[key])
            XCTAssertFalse(ruValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, key)
            if !allowedIdenticalKeys.contains(key) {
                XCTAssertNotEqual(ruValue, enValue, "Untranslated Russian value for \(key)")
            }
            let enPlaceholders = scanArgumentRanges(enValue).map(\.2)
            let ruPlaceholders = scanArgumentRanges(ruValue).map(\.2)
            XCTAssertEqual(enPlaceholders.sorted(), ruPlaceholders.sorted(), "Placeholder mismatch for \(key)")
        }
    }

    func testBundleFallbackAndInvalidBundledDirectory() throws {
        let missingDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        XCTAssertNil(EnglishFallbackCatalog(bundledDirectory: missingDir))

        let bundleDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: bundleDir, withIntermediateDirectories: true)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: bundleDir)
        }
        let bundle = try XCTUnwrap(Bundle(url: bundleDir))
        let catalog = EnglishFallbackCatalog.bundle(bundle)
        XCTAssertNil(catalog.lookup("Tau.Missing.Key"))
        XCTAssertEqual(catalog.resolve("Tau.Missing.Key"), "Tau.Missing.Key")
    }

    func testPositionalArgumentFormattingWithRussianString() {
        let format = "%2$@ -> %1$@"
        XCTAssertEqual(applyArguments(format, ["первый", "второй"]), "второй -> первый")
        XCTAssertEqual(applyArguments("Чатов: %d", [7]), "Чатов: 7")
    }
}
