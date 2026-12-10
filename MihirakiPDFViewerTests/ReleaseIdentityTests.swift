import Foundation
import Testing
import UIKit
@testable import MihirakiPDFViewer

struct ReleaseIdentityTests {
    private let locales = ["ar", "ca", "cs", "da", "de", "el", "en", "es", "fi", "fil", "fr", "he", "hi", "hr", "hu", "id", "it", "ja", "ko", "ms", "nb", "ne", "nl", "pl", "pt-BR", "ro", "sk", "sv", "th", "tr", "uk", "vi", "zh-Hans", "zh-Hant"]
    // Adopted Android naming policy; expectations are independent of the catalogs.
    private let displayNames = [
        "ar": "Mihiraki: قارئ PDF صفحتين",
        "ca": "Mihiraki: Lector PDF Doble",
        "cs": "Mihiraki: Dvoustránkové PDF",
        "da": "Mihiraki: Tosidet PDF-læser",
        "de": "Mihiraki: Doppelseitiger PDF-Reader",
        "el": "Mihiraki: Δισέλιδο PDF",
        "en": "Mihiraki: Two-Page PDF Reader",
        "es": "Mihiraki: Lector PDF de Doble Página",
        "fi": "Mihiraki: Kaksisivuinen PDF",
        "fr": "Mihiraki : Lecteur PDF Double Page",
        "he": "Mihiraki: קורא PDF כפול",
        "hi": "Mihiraki: दो-पृष्ठ PDF रीडर",
        "hr": "Mihiraki: Dvostrani PDF",
        "hu": "Mihiraki: Kétoldalas PDF",
        "id": "Mihiraki: Pembaca PDF 2 Hal.",
        "it": "Mihiraki: PDF Doppia Pagina",
        "ja": "見開きPDFビューア",
        "ko": "미히라키 PDF 뷰어",
        "ms": "Mihiraki: Pembaca PDF 2 Hal.",
        "nb": "Mihiraki: Tosidig PDF-leser",
        "nl": "Mihiraki: Dubbele PDF-lezer",
        "pl": "Mihiraki: Czytnik PDF 2 str.",
        "pt-BR": "Mihiraki: Leitor PDF Duplo",
        "ro": "Mihiraki: Cititor PDF",
        "sk": "Mihiraki: Dvojstranové PDF",
        "sv": "Mihiraki: Dubbelsidig PDF",
        "th": "Mihiraki: อ่าน PDF สองหน้าคู่",
        "tr": "Mihiraki: Çift Sayfa PDF",
        "uk": "Mihiraki: PDF-читалка",
        "vi": "Mihiraki: Đọc PDF Hai Trang",
        "zh-Hant": "MihirakiPDFViewer: 雙頁 PDF 閱讀器"
    ]

    @Test
    func builtIdentityResourcesAgreeAcrossLanguages() throws {
        #expect(Bundle.main.infoDictionary?["CFBundleName"] as? String == "MihirakiPDF")
        #expect(Bundle.main.bundleIdentifier == "com.takumayamada22.PDFViewer")
        #expect(Bundle.main.infoDictionary?["CFBundleExecutable"] as? String == "MihirakiPDFViewer")
        #expect(Bundle.main.developmentLocalization == "en")
        for locale in locales {
            let path = try #require(Bundle.main.path(forResource: locale, ofType: "lproj"))
            let bundle = try #require(Bundle(path: path))
            let displayName = displayNames[locale] ?? "MihirakiPDFViewer"
            #expect(bundle.localizedString(forKey: "CFBundleDisplayName", value: nil, table: "InfoPlist") == displayName)
            #expect(bundle.localizedString(forKey: "CFBundleName", value: nil, table: "InfoPlist") == "MihirakiPDF")
            #expect(bundle.localizedString(forKey: "app_name", value: nil, table: nil) == displayName)
            let badge = bundle.localizedString(forKey: "koyomi_v2_badge_name", value: nil, table: nil)
            #expect(badge != "koyomi_v2_badge_name")
            #expect(!badge.contains("2.0"))
            if locale == "ja" { #expect(badge == "リリース記念こよみバッジ") }
            if locale == "en" { #expect(badge == "Release Commemorative Koyomi Badge") }
        }
    }

    @Test
    func languagePreferencesSelectFirstSupportedLanguage() {
        #expect(Bundle.preferredLocalizations(from: locales, forPreferences: ["nl", "ja", "en"]).first == "nl")
        #expect(Bundle.preferredLocalizations(from: locales, forPreferences: ["pl", "ja", "en"]).first == "pl")
        #expect(Bundle.preferredLocalizations(from: locales, forPreferences: ["sv", "ja", "en"]).first == "sv")
        #expect(Bundle.preferredLocalizations(from: locales, forPreferences: ["tr", "ja", "en"]).first == "tr")
        #expect(Bundle.preferredLocalizations(from: locales, forPreferences: ["nb", "ja", "en"]).first == "nb")
        #expect(Bundle.preferredLocalizations(from: locales, forPreferences: ["da", "ja", "en"]).first == "da")
        #expect(Bundle.preferredLocalizations(from: locales, forPreferences: ["fi", "ja", "en"]).first == "fi")
        #expect(Bundle.preferredLocalizations(from: locales, forPreferences: ["hi", "ja", "en"]).first == "hi")
        #expect(Bundle.preferredLocalizations(from: locales, forPreferences: ["cs", "ja", "en"]).first == "cs")
        #expect(Bundle.preferredLocalizations(from: locales, forPreferences: ["el", "ja", "en"]).first == "el")
        #expect(Bundle.preferredLocalizations(from: locales, forPreferences: ["ro", "ja", "en"]).first == "ro")
        #expect(Bundle.preferredLocalizations(from: locales, forPreferences: ["hu", "ja", "en"]).first == "hu")
        #expect(Bundle.preferredLocalizations(from: locales, forPreferences: ["uk", "ja", "en"]).first == "uk")
        #expect(Bundle.preferredLocalizations(from: locales, forPreferences: ["ms", "ja", "en"]).first == "ms")
        #expect(Bundle.preferredLocalizations(from: locales, forPreferences: ["he", "ja", "en"]).first == "he")
        #expect(Bundle.preferredLocalizations(from: locales, forPreferences: ["sk", "ja", "en"]).first == "sk")
        #expect(Bundle.preferredLocalizations(from: locales, forPreferences: ["hr", "ja", "en"]).first == "hr")
        #expect(Bundle.preferredLocalizations(from: locales, forPreferences: ["ca", "ja", "en"]).first == "ca")
        #expect(Bundle.preferredLocalizations(from: locales, forPreferences: ["bg", "ja", "en"]).first == "ja")
        #expect(Bundle.preferredLocalizations(from: locales, forPreferences: ["it", "ja", "en"]).first == "it")
        #expect(Bundle.preferredLocalizations(from: locales, forPreferences: ["de", "ja", "en"]).first == "de")
        #expect(Bundle.preferredLocalizations(from: locales, forPreferences: ["en-US"]).first == "en")
        #expect(Bundle.preferredLocalizations(from: locales, forPreferences: ["ja-JP"]).first == "ja")
        #expect(Bundle.preferredLocalizations(from: locales, forPreferences: ["ko-KR"]).first == "ko")
        #expect(Bundle.preferredLocalizations(from: locales, forPreferences: ["ar-SA", "ja-JP"]).first == "ar")
    }

    @MainActor @Test
    func badgeIdentityAndResourcesRemainAvailable() {
        #expect(SupporterTier.koyomi.rawValue == "supporter_badge_koyomi_v2")
        #expect(TipManager.productIDs.contains(SupporterTier.koyomi.rawValue))
        #expect(TipManager.appIconName(for: SupporterTier.koyomi.rawValue) == nil)
        #expect(UIImage(named: SupporterTier.koyomi.imageName) != nil)
        #expect(!FileManager.default.fileExists(atPath: Bundle.main.bundleURL.appendingPathComponent("Products.storekit").path))
    }
}
