import Combine
import Foundation

enum LanguageRegion: String, CaseIterable, Identifiable {
    case southAsian = "South Asian"
    case eastAsian = "East Asian"
    case middleEastern = "Middle Eastern"
    case european = "European & Cyrillic"
    case african = "African"
    case global = "English & Global"

    var id: String { rawValue }
}

struct LanguageExample: Hashable {
    let roman: String
    let native: String
}

struct Language: Identifiable, Hashable {
    let id: String
    let name: String
    let nativeName: String
    let shortCode: String
    let region: LanguageRegion
    let inputToolCode: String?
    let speechCode: String
    let usesDanda: Bool
    let examples: [LanguageExample]

    var supportsTyping: Bool { inputToolCode != nil }

    var displayLabel: String {
        if nativeName.isEmpty || nativeName.caseInsensitiveCompare(name) == .orderedSame || nativeName == "English" {
            return name
        }
        return "\(name) · \(nativeName)"
    }
}

enum LanguageCatalog {

    static let all: [Language] = [
        // MARK: South Asian typing languages

        Language(id: "ne-NP", name: "Nepali", nativeName: "नेपाली", shortCode: "NE", region: .southAsian,
                 inputToolCode: "ne-t-i0-und", speechCode: "ne-NP", usesDanda: true, examples: [
                    LanguageExample(roman: "namaste", native: "नमस्ते"),
                    LanguageExample(roman: "nepal", native: "नेपाल"),
                    LanguageExample(roman: "dhanyabad", native: "धन्यवाद"),
                    LanguageExample(roman: "kasto cha", native: "कस्तो छ"),
                 ]),
        Language(id: "hi-IN", name: "Hindi", nativeName: "हिन्दी", shortCode: "HI", region: .southAsian,
                 inputToolCode: "hi-t-i0-und", speechCode: "hi-IN", usesDanda: true, examples: [
                    LanguageExample(roman: "namaste", native: "नमस्ते"),
                    LanguageExample(roman: "bharat", native: "भारत"),
                    LanguageExample(roman: "dhanyawad", native: "धन्यवाद"),
                    LanguageExample(roman: "shubh prabhat", native: "शुभ प्रभात"),
                 ]),
        Language(id: "bn-BD", name: "Bengali", nativeName: "বাংলা", shortCode: "BN", region: .southAsian,
                 inputToolCode: "bn-t-i0-und", speechCode: "bn-IN", usesDanda: true, examples: [
                    LanguageExample(roman: "namaskar", native: "নমস্কার"),
                    LanguageExample(roman: "bangladesh", native: "বাংলাদেশ"),
                    LanguageExample(roman: "dhonnobad", native: "ধন্যবাদ"),
                    LanguageExample(roman: "kemon acho", native: "কেমন আছো"),
                 ]),
        Language(id: "mr-IN", name: "Marathi", nativeName: "मराठी", shortCode: "MR", region: .southAsian,
                 inputToolCode: "mr-t-i0-und", speechCode: "mr-IN", usesDanda: true, examples: [
                    LanguageExample(roman: "namaskar", native: "नमस्कार"),
                    LanguageExample(roman: "marathi", native: "मराठी"),
                    LanguageExample(roman: "dhanyavad", native: "धन्यवाद"),
                    LanguageExample(roman: "kasa aahes", native: "कसा आहेस"),
                 ]),
        Language(id: "gu-IN", name: "Gujarati", nativeName: "ગુજરાતી", shortCode: "GU", region: .southAsian,
                 inputToolCode: "gu-t-i0-und", speechCode: "gu-IN", usesDanda: false, examples: [
                    LanguageExample(roman: "namaste", native: "નમસ્તે"),
                    LanguageExample(roman: "gujarat", native: "ગુજરાત"),
                    LanguageExample(roman: "aabhar", native: "આભાર"),
                    LanguageExample(roman: "kem cho", native: "કેમ છો"),
                 ]),
        Language(id: "pa-IN", name: "Punjabi", nativeName: "ਪੰਜਾਬੀ", shortCode: "PA", region: .southAsian,
                 inputToolCode: "pa-t-i0-und", speechCode: "pa-Guru-IN", usesDanda: false, examples: [
                    LanguageExample(roman: "sat sri akaal", native: "ਸਤਿ ਸ੍ਰੀ ਅਕਾਲ"),
                    LanguageExample(roman: "punjab", native: "ਪੰਜਾਬ"),
                    LanguageExample(roman: "dhannvad", native: "ਧੰਨਵਾਦ"),
                    LanguageExample(roman: "tusi kiven ho", native: "ਤੁਸੀਂ ਕਿਵੇਂ ਹੋ"),
                 ]),
        Language(id: "ta-IN", name: "Tamil", nativeName: "தமிழ்", shortCode: "TA", region: .southAsian,
                 inputToolCode: "ta-t-i0-und", speechCode: "ta-IN", usesDanda: false, examples: [
                    LanguageExample(roman: "vanakkam", native: "வணக்கம்"),
                    LanguageExample(roman: "tamil", native: "தமிழ்"),
                    LanguageExample(roman: "nandri", native: "நன்றி"),
                    LanguageExample(roman: "kaalai vanakkam", native: "காலை வணக்கம்"),
                 ]),
        Language(id: "te-IN", name: "Telugu", nativeName: "తెలుగు", shortCode: "TE", region: .southAsian,
                 inputToolCode: "te-t-i0-und", speechCode: "te-IN", usesDanda: false, examples: [
                    LanguageExample(roman: "namaskaram", native: "నమస్కారం"),
                    LanguageExample(roman: "telangana", native: "తెలంగాణ"),
                    LanguageExample(roman: "dhanyavadalu", native: "ధన్యవాదాలు"),
                    LanguageExample(roman: "ela unnaru", native: "ఎలా ఉన్నారు"),
                 ]),
        Language(id: "kn-IN", name: "Kannada", nativeName: "ಕನ್ನಡ", shortCode: "KN", region: .southAsian,
                 inputToolCode: "kn-t-i0-und", speechCode: "kn-IN", usesDanda: false, examples: [
                    LanguageExample(roman: "namaskara", native: "ನಮಸ್ಕಾರ"),
                    LanguageExample(roman: "karnataka", native: "ಕರ್ನಾಟಕ"),
                    LanguageExample(roman: "dhanyavadagalu", native: "ಧನ್ಯವಾದಗಳು"),
                    LanguageExample(roman: "hegiddiri", native: "ಹೇಗಿದ್ದೀರಿ"),
                 ]),
        Language(id: "ml-IN", name: "Malayalam", nativeName: "മലയാളം", shortCode: "ML", region: .southAsian,
                 inputToolCode: "ml-t-i0-und", speechCode: "ml-IN", usesDanda: false, examples: [
                    LanguageExample(roman: "namaskaram", native: "നമസ്കാരം"),
                    LanguageExample(roman: "keralam", native: "കേരളം"),
                    LanguageExample(roman: "nandhi", native: "നന്ദി"),
                    LanguageExample(roman: "sukhamano", native: "സുഖമാണോ"),
                 ]),
        Language(id: "or-IN", name: "Odia", nativeName: "ଓଡ଼ିଆ", shortCode: "OR", region: .southAsian,
                 inputToolCode: "or-t-i0-und", speechCode: "or-IN", usesDanda: true, examples: [
                    LanguageExample(roman: "namaskar", native: "ନମସ୍କାର"),
                    LanguageExample(roman: "odisha", native: "ଓଡ଼ିଶା"),
                    LanguageExample(roman: "dhanyabad", native: "ଧନ୍ୟବାଦ"),
                    LanguageExample(roman: "kemiti achhanti", native: "କେମିତି ଅଛନ୍ତି"),
                 ]),
        Language(id: "sa-IN", name: "Sanskrit", nativeName: "संस्कृतम्", shortCode: "SA", region: .southAsian,
                 inputToolCode: "sa-t-i0-und", speechCode: "hi-IN", usesDanda: true, examples: [
                    LanguageExample(roman: "namaste", native: "नमस्ते"),
                    LanguageExample(roman: "bharatam", native: "भारतम्"),
                    LanguageExample(roman: "dhanyavadah", native: "धन्यवादः"),
                    LanguageExample(roman: "shubham", native: "शुभम्"),
                 ]),
        Language(id: "ur-PK", name: "Urdu", nativeName: "اردو", shortCode: "UR", region: .southAsian,
                 inputToolCode: "ur-t-i0-und", speechCode: "ur-PK", usesDanda: false, examples: [
                    LanguageExample(roman: "assalam alaikum", native: "السلام علیکم"),
                    LanguageExample(roman: "pakistan", native: "پاکستان"),
                    LanguageExample(roman: "shukriya", native: "شکریہ"),
                    LanguageExample(roman: "aap kaise hain", native: "آپ کیسے ہیں"),
                 ]),
        Language(id: "si-LK", name: "Sinhala", nativeName: "සිංහල", shortCode: "SI", region: .southAsian,
                 inputToolCode: "si-t-i0-und", speechCode: "si-LK", usesDanda: false, examples: [
                    LanguageExample(roman: "ayubowan", native: "ආයුබෝවන්"),
                    LanguageExample(roman: "lanka", native: "ලංකා"),
                    LanguageExample(roman: "sthuthiyai", native: "ස්තූතියි"),
                    LanguageExample(roman: "kohomada", native: "කොහොමද"),
                 ]),

        // MARK: Middle Eastern typing languages

        Language(id: "ar-SA", name: "Arabic", nativeName: "العربية", shortCode: "AR", region: .middleEastern,
                 inputToolCode: "ar-t-i0-und", speechCode: "ar-SA", usesDanda: false, examples: [
                    LanguageExample(roman: "salam", native: "سلام"),
                    LanguageExample(roman: "shukran", native: "شكرا"),
                    LanguageExample(roman: "ahlan", native: "اهلا"),
                    LanguageExample(roman: "kaifa haluk", native: "كيف حالك"),
                 ]),
        Language(id: "fa-IR", name: "Persian", nativeName: "فارسی", shortCode: "FA", region: .middleEastern,
                 inputToolCode: "fa-t-i0-und", speechCode: "fa-IR", usesDanda: false, examples: [
                    LanguageExample(roman: "salam", native: "سلام"),
                    LanguageExample(roman: "tehran", native: "تهران"),
                    LanguageExample(roman: "iran", native: "ایران"),
                    LanguageExample(roman: "mamnun", native: "ممنون"),
                 ]),
        Language(id: "he-IL", name: "Hebrew", nativeName: "עברית", shortCode: "HE", region: .middleEastern,
                 inputToolCode: "he-t-i0-und", speechCode: "he-IL", usesDanda: false, examples: [
                    LanguageExample(roman: "shalom", native: "שלום"),
                    LanguageExample(roman: "todah", native: "תודה"),
                    LanguageExample(roman: "boker tov", native: "בוקר טוב"),
                    LanguageExample(roman: "yerushalayim", native: "ירושלים"),
                 ]),

        // MARK: European & Cyrillic typing languages

        Language(id: "ru-RU", name: "Russian", nativeName: "Русский", shortCode: "RU", region: .european,
                 inputToolCode: "ru-t-i0-und", speechCode: "ru-RU", usesDanda: false, examples: [
                    LanguageExample(roman: "privet", native: "привет"),
                    LanguageExample(roman: "spasibo", native: "спасибо"),
                    LanguageExample(roman: "moskva", native: "москва"),
                    LanguageExample(roman: "kak dela", native: "как дела"),
                 ]),
        Language(id: "uk-UA", name: "Ukrainian", nativeName: "Українська", shortCode: "UK", region: .european,
                 inputToolCode: "uk-t-i0-und", speechCode: "uk-UA", usesDanda: false, examples: [
                    LanguageExample(roman: "pryvit", native: "привіт"),
                    LanguageExample(roman: "diakuiu", native: "дякую"),
                    LanguageExample(roman: "kyiv", native: "Київ"),
                    LanguageExample(roman: "yak spravy", native: "як справи"),
                 ]),
        Language(id: "sr-RS", name: "Serbian", nativeName: "Српски", shortCode: "SR", region: .european,
                 inputToolCode: "sr-t-i0-und", speechCode: "sr-RS", usesDanda: false, examples: [
                    LanguageExample(roman: "zdravo", native: "здраво"),
                    LanguageExample(roman: "hvala", native: "хвала"),
                    LanguageExample(roman: "beograd", native: "Београд"),
                    LanguageExample(roman: "kako si", native: "како си"),
                 ]),
        Language(id: "be-BY", name: "Belarusian", nativeName: "Беларуская", shortCode: "BE", region: .european,
                 inputToolCode: "be-t-i0-und", speechCode: "be-BY", usesDanda: false, examples: [
                    LanguageExample(roman: "pryvitanne", native: "прывітанне"),
                    LanguageExample(roman: "dziakui", native: "дзякуй"),
                    LanguageExample(roman: "minsk", native: "Мінск"),
                    LanguageExample(roman: "yak sprawy", native: "як справы"),
                 ]),
        Language(id: "bg-BG", name: "Bulgarian", nativeName: "Български", shortCode: "BG", region: .european,
                 inputToolCode: "bg-t-i0-und", speechCode: "bg-BG", usesDanda: false, examples: [
                    LanguageExample(roman: "zdravei", native: "здравей"),
                    LanguageExample(roman: "blagodaria", native: "благодаря"),
                    LanguageExample(roman: "sofia", native: "София"),
                    LanguageExample(roman: "kak si", native: "как си"),
                 ]),
        Language(id: "el-GR", name: "Greek", nativeName: "Ελληνικά", shortCode: "EL", region: .european,
                 inputToolCode: "el-t-i0-und", speechCode: "el-GR", usesDanda: false, examples: [
                    LanguageExample(roman: "yasas", native: "γειά σας"),
                    LanguageExample(roman: "efcharisto", native: "ευχαριστώ"),
                    LanguageExample(roman: "athina", native: "Αθήνα"),
                    LanguageExample(roman: "ti kanis", native: "τι κάνεις"),
                 ]),

        // MARK: East Asian typing languages

        Language(id: "ja-JP", name: "Japanese", nativeName: "日本語", shortCode: "JA", region: .eastAsian,
                 inputToolCode: "ja-t-i0-und", speechCode: "ja-JP", usesDanda: false, examples: [
                    LanguageExample(roman: "konnichiwa", native: "こんにちは"),
                    LanguageExample(roman: "arigato", native: "ありがとう"),
                    LanguageExample(roman: "tokyo", native: "東京"),
                    LanguageExample(roman: "ogenki desu ka", native: "お元気ですか"),
                 ]),
        Language(id: "zh-CN", name: "Chinese (Simplified)", nativeName: "简体中文", shortCode: "ZH", region: .eastAsian,
                 inputToolCode: "zh-t-i0-pinyin", speechCode: "zh-CN", usesDanda: false, examples: [
                    LanguageExample(roman: "ni hao", native: "你好"),
                    LanguageExample(roman: "xie xie", native: "谢谢"),
                    LanguageExample(roman: "beijing", native: "北京"),
                    LanguageExample(roman: "wo hen hao", native: "我很好"),
                 ]),
        Language(id: "zh-TW", name: "Chinese (Traditional)", nativeName: "繁體中文", shortCode: "ZHT", region: .eastAsian,
                 inputToolCode: "zh-hant-t-i0-pinyin", speechCode: "zh-TW", usesDanda: false, examples: [
                    LanguageExample(roman: "ni hao", native: "你好"),
                    LanguageExample(roman: "xie xie", native: "謝謝"),
                    LanguageExample(roman: "taipei", native: "台北"),
                    LanguageExample(roman: "zhongguo", native: "中國"),
                 ]),
        Language(id: "yue-Hant-HK", name: "Cantonese", nativeName: "粵語", shortCode: "YUE", region: .eastAsian,
                 inputToolCode: "yue-hant-t-i0-und", speechCode: "yue-Hant-HK", usesDanda: false, examples: [
                    LanguageExample(roman: "nei hou", native: "你好"),
                    LanguageExample(roman: "m goi", native: "唔該"),
                    LanguageExample(roman: "heung gong", native: "香港"),
                    LanguageExample(roman: "nei hai bin dou", native: "你喺邊度"),
                 ]),
        Language(id: "th-TH", name: "Thai", nativeName: "ไทย", shortCode: "TH", region: .eastAsian,
                 inputToolCode: "th-t-i0-und", speechCode: "th-TH", usesDanda: false, examples: [
                    LanguageExample(roman: "sawadee", native: "สวัสดี"),
                    LanguageExample(roman: "khop khun", native: "ขอบคุณ"),
                    LanguageExample(roman: "krungthep", native: "กรุงเทพฯ"),
                    LanguageExample(roman: "sabai di mai", native: "สบายดีไหม"),
                 ]),

        // MARK: African typing languages

        Language(id: "am-ET", name: "Amharic", nativeName: "አማርኛ", shortCode: "AM", region: .african,
                 inputToolCode: "am-t-i0-und", speechCode: "am-ET", usesDanda: false, examples: [
                    LanguageExample(roman: "selam", native: "ሰላም"),
                    LanguageExample(roman: "ameseginalehu", native: "አመሰግናለሁ"),
                    LanguageExample(roman: "addis ababa", native: "አዲስ አበባ"),
                    LanguageExample(roman: "dehna neh", native: "ደህና ነህ"),
                 ]),
        Language(id: "ti-ET", name: "Tigrinya", nativeName: "ትግርኛ", shortCode: "TI", region: .african,
                 inputToolCode: "ti-t-i0-und", speechCode: "ti-ET", usesDanda: false, examples: [
                    LanguageExample(roman: "selam", native: "ሰላም"),
                    LanguageExample(roman: "yeqeniyeley", native: "የቀንየለይ"),
                    LanguageExample(roman: "asmara", native: "አስመራ"),
                    LanguageExample(roman: "kemey alekha", native: "ከመይ ኣለኻ"),
                 ]),

        // MARK: Speech-only languages (no Google Input Tools transliteration)

        Language(id: "en-US", name: "English (US)", nativeName: "English", shortCode: "EN", region: .global,
                 inputToolCode: nil, speechCode: "en-US", usesDanda: false, examples: []),
        Language(id: "en-GB", name: "English (UK)", nativeName: "English", shortCode: "EN", region: .global,
                 inputToolCode: nil, speechCode: "en-GB", usesDanda: false, examples: []),
        Language(id: "en-IN", name: "English (India)", nativeName: "English", shortCode: "EN", region: .global,
                 inputToolCode: nil, speechCode: "en-IN", usesDanda: false, examples: []),
        Language(id: "en-AU", name: "English (Australia)", nativeName: "English", shortCode: "EN", region: .global,
                 inputToolCode: nil, speechCode: "en-AU", usesDanda: false, examples: []),
        Language(id: "es-ES", name: "Spanish (Spain)", nativeName: "Español", shortCode: "ES", region: .european,
                 inputToolCode: nil, speechCode: "es-ES", usesDanda: false, examples: []),
        Language(id: "es-MX", name: "Spanish (Mexico)", nativeName: "Español", shortCode: "ES", region: .european,
                 inputToolCode: nil, speechCode: "es-MX", usesDanda: false, examples: []),
        Language(id: "fr-FR", name: "French", nativeName: "Français", shortCode: "FR", region: .european,
                 inputToolCode: nil, speechCode: "fr-FR", usesDanda: false, examples: []),
        Language(id: "de-DE", name: "German", nativeName: "Deutsch", shortCode: "DE", region: .european,
                 inputToolCode: nil, speechCode: "de-DE", usesDanda: false, examples: []),
        Language(id: "it-IT", name: "Italian", nativeName: "Italiano", shortCode: "IT", region: .european,
                 inputToolCode: nil, speechCode: "it-IT", usesDanda: false, examples: []),
        Language(id: "pt-BR", name: "Portuguese (Brazil)", nativeName: "Português", shortCode: "PT", region: .european,
                 inputToolCode: nil, speechCode: "pt-BR", usesDanda: false, examples: []),
        Language(id: "pt-PT", name: "Portuguese (Portugal)", nativeName: "Português", shortCode: "PT", region: .european,
                 inputToolCode: nil, speechCode: "pt-PT", usesDanda: false, examples: []),
        Language(id: "nl-NL", name: "Dutch", nativeName: "Nederlands", shortCode: "NL", region: .european,
                 inputToolCode: nil, speechCode: "nl-NL", usesDanda: false, examples: []),
        Language(id: "pl-PL", name: "Polish", nativeName: "Polski", shortCode: "PL", region: .european,
                 inputToolCode: nil, speechCode: "pl-PL", usesDanda: false, examples: []),
        Language(id: "tr-TR", name: "Turkish", nativeName: "Türkçe", shortCode: "TR", region: .middleEastern,
                 inputToolCode: nil, speechCode: "tr-TR", usesDanda: false, examples: []),
        Language(id: "sv-SE", name: "Swedish", nativeName: "Svenska", shortCode: "SV", region: .european,
                 inputToolCode: nil, speechCode: "sv-SE", usesDanda: false, examples: []),
        Language(id: "nb-NO", name: "Norwegian", nativeName: "Norsk", shortCode: "NB", region: .european,
                 inputToolCode: nil, speechCode: "nb-NO", usesDanda: false, examples: []),
        Language(id: "da-DK", name: "Danish", nativeName: "Dansk", shortCode: "DA", region: .european,
                 inputToolCode: nil, speechCode: "da-DK", usesDanda: false, examples: []),
        Language(id: "fi-FI", name: "Finnish", nativeName: "Suomi", shortCode: "FI", region: .european,
                 inputToolCode: nil, speechCode: "fi-FI", usesDanda: false, examples: []),
        Language(id: "cs-CZ", name: "Czech", nativeName: "Čeština", shortCode: "CS", region: .european,
                 inputToolCode: nil, speechCode: "cs-CZ", usesDanda: false, examples: []),
        Language(id: "ro-RO", name: "Romanian", nativeName: "Română", shortCode: "RO", region: .european,
                 inputToolCode: nil, speechCode: "ro-RO", usesDanda: false, examples: []),
        Language(id: "hu-HU", name: "Hungarian", nativeName: "Magyar", shortCode: "HU", region: .european,
                 inputToolCode: nil, speechCode: "hu-HU", usesDanda: false, examples: []),
        Language(id: "ko-KR", name: "Korean", nativeName: "한국어", shortCode: "KO", region: .eastAsian,
                 inputToolCode: nil, speechCode: "ko-KR", usesDanda: false, examples: []),
        Language(id: "vi-VN", name: "Vietnamese", nativeName: "Tiếng Việt", shortCode: "VI", region: .eastAsian,
                 inputToolCode: nil, speechCode: "vi-VN", usesDanda: false, examples: []),
        Language(id: "id-ID", name: "Indonesian", nativeName: "Bahasa Indonesia", shortCode: "ID", region: .eastAsian,
                 inputToolCode: nil, speechCode: "id-ID", usesDanda: false, examples: []),
        Language(id: "ms-MY", name: "Malay", nativeName: "Bahasa Melayu", shortCode: "MS", region: .eastAsian,
                 inputToolCode: nil, speechCode: "ms-MY", usesDanda: false, examples: []),
        Language(id: "fil-PH", name: "Filipino", nativeName: "Filipino", shortCode: "FIL", region: .eastAsian,
                 inputToolCode: nil, speechCode: "fil-PH", usesDanda: false, examples: []),
        Language(id: "sw-KE", name: "Swahili", nativeName: "Kiswahili", shortCode: "SW", region: .african,
                 inputToolCode: nil, speechCode: "sw-KE", usesDanda: false, examples: []),
    ]

    static let typingLanguages: [Language] = all.filter { $0.supportsTyping }

    /// Every catalog language has a Google Speech code, so every language can be dictated.
    static let speechLanguages: [Language] = all

    static let defaultTyping: Language = all.first { $0.id == "ne-NP" }!
    static let defaultDictation: Language = all.first { $0.id == "ne-NP" }!

    static func language(for id: String) -> Language? {
        if let exact = all.first(where: { $0.id == id }) {
            return exact
        }
        return all.first { $0.id.caseInsensitiveCompare(id) == .orderedSame }
    }

    static func speechLanguage(for code: String) -> Language? {
        if let exact = all.first(where: { $0.speechCode == code }) {
            return exact
        }
        if let byID = language(for: code) {
            return byID
        }
        let lowered = code.lowercased()
        return all.first {
            $0.speechCode.lowercased().hasPrefix(lowered) || $0.id.lowercased().hasPrefix(lowered)
        }
    }
}

final class LanguagePreferences: ObservableObject {

    static let shared = LanguagePreferences()

    private enum DefaultsKey {
        static let syncLanguages = "syncLanguages"
        static let typingLanguage = "typingLanguage"
        static let dictationLanguage = "dictationLanguage"
        static let favoriteLanguages = "favoriteLanguages"
    }

    private static let defaultFavoriteIDs = ["ne-NP", "hi-IN", "en-US", "ar-SA", "ja-JP", "zh-CN"]

    private let defaults = UserDefaults.standard

    /// Set while `reload()` re-reads UserDefaults, so the observers below do not
    /// re-persist, re-sync or re-post notifications for the values being loaded.
    private var isReloading = false

    /// Set while a select method (or a didSet sync) assigns the paired property, so the
    /// nested assignment only persists and does not sync back or post a second time.
    private var isApplyingChange = false

    @Published var syncLanguages: Bool {
        didSet {
            guard !isReloading else { return }
            defaults.set(syncLanguages, forKey: DefaultsKey.syncLanguages)
            guard !isApplyingChange else { return }
            if syncLanguages, !oldValue,
               dictationLanguage.supportsTyping,
               dictationLanguageID != typingLanguageID {
                isApplyingChange = true
                dictationLanguageID = typingLanguageID
                isApplyingChange = false
            }
            postChangeNotifications()
        }
    }

    @Published var typingLanguageID: String {
        didSet {
            guard !isReloading else { return }
            defaults.set(typingLanguageID, forKey: DefaultsKey.typingLanguage)
            guard !isApplyingChange else { return }
            if syncLanguages, oldValue != typingLanguageID,
               typingLanguage.supportsTyping,
               dictationLanguageID != typingLanguageID {
                isApplyingChange = true
                dictationLanguageID = typingLanguageID
                isApplyingChange = false
            }
            postChangeNotifications()
        }
    }

    @Published var dictationLanguageID: String {
        didSet {
            guard !isReloading else { return }
            defaults.set(dictationLanguageID, forKey: DefaultsKey.dictationLanguage)
            guard !isApplyingChange else { return }
            if syncLanguages, oldValue != dictationLanguageID,
               dictationLanguage.supportsTyping,
               typingLanguageID != dictationLanguageID {
                isApplyingChange = true
                typingLanguageID = dictationLanguageID
                isApplyingChange = false
            }
            postChangeNotifications()
        }
    }

    @Published var favoriteIDs: [String] {
        didSet {
            guard !isReloading else { return }
            defaults.set(favoriteIDs, forKey: DefaultsKey.favoriteLanguages)
        }
    }

    var typingLanguage: Language {
        LanguageCatalog.language(for: typingLanguageID).flatMap { $0.supportsTyping ? $0 : nil }
            ?? LanguageCatalog.defaultTyping
    }

    var dictationLanguage: Language {
        LanguageCatalog.language(for: dictationLanguageID) ?? LanguageCatalog.defaultDictation
    }

    var favorites: [Language] {
        favoriteIDs.compactMap { LanguageCatalog.language(for: $0) }
    }

    private init() {
        let resolved = Self.resolvedInitialValues(defaults: defaults)
        syncLanguages = resolved.sync
        typingLanguageID = resolved.typingID
        // Same defaults key the pre-Kalam build wrote, so existing choices carry over.
        dictationLanguageID = resolved.dictationID
        favoriteIDs = resolved.favoriteIDs
    }

    func selectTypingLanguage(_ language: Language) {
        guard language.supportsTyping else { return }
        isApplyingChange = true
        typingLanguageID = language.id
        if syncLanguages {
            dictationLanguageID = language.id
        }
        isApplyingChange = false
        postChangeNotifications()
    }

    func selectDictationLanguage(_ language: Language) {
        isApplyingChange = true
        dictationLanguageID = language.id
        if syncLanguages && language.supportsTyping {
            typingLanguageID = language.id
        }
        isApplyingChange = false
        postChangeNotifications()
    }

    func selectLanguage(_ language: Language) {
        isApplyingChange = true
        dictationLanguageID = language.id
        if language.supportsTyping {
            typingLanguageID = language.id
        }
        isApplyingChange = false
        postChangeNotifications()
    }

    func isFavorite(_ id: String) -> Bool {
        guard let language = LanguageCatalog.language(for: id) else { return false }
        return favoriteIDs.contains(language.id)
    }

    func toggleFavorite(_ id: String) {
        guard let language = LanguageCatalog.language(for: id) else { return }
        if isFavorite(language.id) {
            favoriteIDs.removeAll { $0 == language.id }
        } else {
            favoriteIDs.append(language.id)
        }
    }

    func reload() {
        isReloading = true
        let resolved = Self.resolvedInitialValues(defaults: defaults)
        syncLanguages = resolved.sync
        typingLanguageID = resolved.typingID
        dictationLanguageID = resolved.dictationID
        favoriteIDs = resolved.favoriteIDs
        isReloading = false
    }

    private func postChangeNotifications() {
        NotificationCenter.default.post(name: .kalamLanguageChanged, object: nil)
        NotificationCenter.default.post(name: .dictationSettingsChanged, object: nil)
    }

    private static func validatedTypingID(_ raw: String?) -> String {
        guard let raw, let language = LanguageCatalog.language(for: raw), language.supportsTyping else {
            return LanguageCatalog.defaultTyping.id
        }
        return language.id
    }

    private static func validatedDictationID(_ raw: String?) -> String {
        guard let raw, let language = LanguageCatalog.language(for: raw) else {
            return LanguageCatalog.defaultDictation.id
        }
        return language.id
    }

    private static func validatedFavoriteIDs(_ raw: [String]?) -> [String] {
        var seen = Set<String>()
        return (raw ?? defaultFavoriteIDs).compactMap { rawID in
            guard let language = LanguageCatalog.language(for: rawID), seen.insert(language.id).inserted else {
                return nil
            }
            return language.id
        }
    }

    /// Initial values for first launch and `reload()`. A value already saved in
    /// UserDefaults always wins; only a key that has never been set falls back
    /// to the smart on-device suggestion (system region, preferred languages,
    /// enabled keyboards). Existing choices are never overwritten, and seeded
    /// defaults are not persisted — matching how the catalog fallbacks behave —
    /// so they recompute until the user picks a language of their own.
    private static func resolvedInitialValues(
        defaults: UserDefaults
    ) -> (sync: Bool, typingID: String, dictationID: String, favoriteIDs: [String]) {
        let sync = defaults.object(forKey: DefaultsKey.syncLanguages) as? Bool ?? true
        let typingRaw = defaults.string(forKey: DefaultsKey.typingLanguage)
        let dictationRaw = defaults.string(forKey: DefaultsKey.dictationLanguage)
        let favoritesRaw = defaults.stringArray(forKey: DefaultsKey.favoriteLanguages)
        let smart: LanguageSuggestions? = (typingRaw == nil || dictationRaw == nil || favoritesRaw == nil)
            ? SmartLanguageSuggester.detect()
            : nil

        let typingID = typingRaw.map { validatedTypingID($0) }
            ?? smart?.recommendedTyping.id
            ?? LanguageCatalog.defaultTyping.id
        let dictationID = dictationRaw.map { validatedDictationID($0) }
            ?? smart.map { sync ? $0.recommendedTyping.id : $0.recommendedDictation.id }
            ?? LanguageCatalog.defaultDictation.id
        let favoriteIDs = favoritesRaw.map { validatedFavoriteIDs($0) }
            ?? seededFavoriteIDs(smart)
        return (sync, typingID, dictationID, favoriteIDs)
    }

    /// Smart suggestions become the first-run favorites, padded with the
    /// classic fallbacks when there are fewer than four of them.
    private static func seededFavoriteIDs(_ smart: LanguageSuggestions?) -> [String] {
        var ids = smart?.suggested.map(\.id) ?? []
        if ids.count < 4 {
            for fallbackID in defaultFavoriteIDs where !ids.contains(fallbackID) {
                ids.append(fallbackID)
                if ids.count >= 6 { break }
            }
        }
        return ids.isEmpty ? defaultFavoriteIDs : ids
    }
}

extension Notification.Name {
    static let kalamLanguageChanged = Notification.Name("kalamLanguageChanged")
}
