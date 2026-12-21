import Carbon.HIToolbox
import Foundation

/// Region- and keyboard-aware language suggestions, derived entirely on-device
/// from zero-permission macOS signals (enabled keyboards, preferred languages,
/// system region). Nothing is logged or leaves the Mac.
struct LanguageSuggestions {
    let regionCode: String?
    let regionName: String?
    /// Top ranked, deduplicated suggestions (up to 5, always including a typing language).
    let suggested: [Language]
    /// Best typing-capable language across all signals.
    let recommendedTyping: Language
    /// Best dictation language: the top signal overall (keyboard → preferred → region).
    let recommendedDictation: Language

    var headerTitle: String {
        if let regionName, !regionName.isEmpty {
            return "Suggested for \(regionName)"
        }
        return "Suggested for your Mac"
    }
}

enum SmartLanguageSuggester {

    /// Ranks the three on-device signals, in order:
    /// 1. enabled macOS keyboard languages, 2. preferred languages, 3. system region.
    /// The region's primary typing language is promoted ahead of speech-only
    /// entries (e.g. a generic English UI on a Mac in Nepal still surfaces
    /// Nepali first), without ever overtaking a typing language from an
    /// earlier signal.
    static func detect(
        preferredLanguages: [String] = Locale.preferredLanguages,
        regionCode: String? = currentRegionCode(),
        enabledKeyboardLanguages: [String] = installedKeyboardLanguages()
    ) -> LanguageSuggestions {
        let normalizedRegion: String? = {
            guard let regionCode else { return nil }
            let trimmed = regionCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            return trimmed.isEmpty ? nil : trimmed
        }()
        let regionName = normalizedRegion
            .flatMap { Locale.current.localizedString(forRegionCode: $0) }
            .flatMap { $0.isEmpty ? nil : $0 }

        let keyboardMatches = enabledKeyboardLanguages.compactMap { matchKeyboardTag($0) }
        let preferredMatches = preferredLanguages.compactMap { matchPreferredTag($0) }
        let regionMatches = (normalizedRegion.flatMap { regionLanguages[$0] } ?? [])
            .compactMap { LanguageCatalog.language(for: $0) }

        var ordered: [Language] = []
        var seen = Set<String>()
        for language in keyboardMatches + preferredMatches + regionMatches
        where seen.insert(language.id).inserted {
            ordered.append(language)
        }
        if ordered.isEmpty {
            ordered = fallbackLanguages
        }

        let promoted = promotedOrder(
            regionLeader: regionMatches.first(where: { $0.supportsTyping }),
            in: ordered
        )
        let recommendedTyping = promoted.first(where: { $0.supportsTyping }) ?? LanguageCatalog.defaultTyping
        let recommendedDictation = ordered.first ?? LanguageCatalog.defaultDictation

        var suggested = Array(promoted.prefix(5))
        if !suggested.contains(where: { $0.supportsTyping }),
           !suggested.contains(recommendedTyping) {
            suggested.append(recommendedTyping)
            if suggested.count > 5 {
                suggested.remove(at: suggested.count - 2)
            }
        }

        return LanguageSuggestions(
            regionCode: normalizedRegion,
            regionName: regionName,
            suggested: suggested,
            recommendedTyping: recommendedTyping,
            recommendedDictation: recommendedDictation
        )
    }

    static func currentRegionCode() -> String? {
        Locale.current.region?.identifier
    }

    /// Primary BCP-47 tag of every enabled keyboard input source except our
    /// own, in Text Input Source order (deduplicated, order preserved).
    ///
    /// Only the first language per source counts: base layouts such as ABC /
    /// U.S. report every Latin-script language they can type (`en`, `da`,
    /// `de`, `es`, …), which would otherwise flood suggestions with unrelated
    /// languages. The generic base-layout `en` tag is skipped entirely when
    /// a source lists more than five languages.
    static func installedKeyboardLanguages() -> [String] {
        let filter = [
            kTISPropertyInputSourceCategory: kTISCategoryKeyboardInputSource as CFString,
            kTISPropertyInputSourceIsEnabled: true,
        ] as CFDictionary
        guard let list = TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource] else {
            return []
        }
        let ownBundleID = Bundle.main.bundleIdentifier
        var tags: [String] = []
        var seen = Set<String>()
        for source in list {
            if let ownBundleID, stringProperty(source, kTISPropertyBundleID) == ownBundleID {
                continue
            }
            let languages = languagesProperty(source)
            guard let primary = languages.first else { continue }
            if languages.count > 5, primary.lowercased() == "en" { continue }
            if seen.insert(primary.lowercased()).inserted {
                tags.append(primary)
            }
        }
        return tags
    }

    // MARK: - Ranking

    /// Moves the region's primary typing language ahead of any speech-only
    /// entries that precede it (typically generic English from an English UI),
    /// while keeping earlier typing languages (e.g. an enabled Japanese
    /// keyboard) ahead of it.
    private static func promotedOrder(regionLeader: Language?, in ordered: [Language]) -> [Language] {
        guard let regionLeader,
              let leaderIndex = ordered.firstIndex(where: { $0.id == regionLeader.id }),
              leaderIndex > 0,
              let speechIndex = ordered.firstIndex(where: { !$0.supportsTyping }),
              speechIndex < leaderIndex else {
            return ordered
        }
        var result = ordered
        result.remove(at: leaderIndex)
        result.insert(regionLeader, at: speechIndex)
        return result
    }

    private static var fallbackLanguages: [Language] {
        [LanguageCatalog.defaultTyping,
         LanguageCatalog.language(for: "hi-IN"),
         LanguageCatalog.language(for: "en-US")].compactMap { $0 }
    }

    // MARK: - Tag matching

    private static func matchKeyboardTag(_ rawTag: String) -> Language? {
        matchTag(rawTag, preferTyping: true)
    }

    private static func matchPreferredTag(_ rawTag: String) -> Language? {
        matchTag(rawTag, preferTyping: false)
    }

    private static func matchTag(_ rawTag: String, preferTyping: Bool) -> Language? {
        let tag = rawTag.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "_", with: "-")
        guard !tag.isEmpty else { return nil }
        let prefix = languagePrefix(tag)

        if let alias = legacyLanguageAliases[prefix] {
            return LanguageCatalog.language(for: alias)
        }

        // Chinese script/region forms.
        if tag.hasPrefix("zh-hant-hk") {
            return LanguageCatalog.language(for: "yue-Hant-HK") ?? LanguageCatalog.language(for: "zh-TW")
        }
        if tag.hasPrefix("zh-hant") {
            return LanguageCatalog.language(for: "zh-TW")
        }
        if tag.hasPrefix("zh-hans") {
            return LanguageCatalog.language(for: "zh-CN")
        }
        if tag == "zh-hk" || tag == "zh-mo" {
            return LanguageCatalog.language(for: "zh-TW")
        }
        if tag == "zh-sg" {
            return LanguageCatalog.language(for: "zh-CN")
        }
        if tag.hasPrefix("yue") {
            return LanguageCatalog.language(for: "yue-Hant-HK")
        }

        // English variants, then generic English.
        if tag.hasPrefix("en-in") {
            return LanguageCatalog.language(for: "en-IN")
        }
        if tag.hasPrefix("en-gb") {
            return LanguageCatalog.language(for: "en-GB")
        }
        if tag.hasPrefix("en-au") {
            return LanguageCatalog.language(for: "en-AU")
        }
        if prefix == "en" {
            return LanguageCatalog.language(for: "en-US")
        }

        // Latin-American Spanish.
        if tag == "es-419" || tag.hasPrefix("es-mx") {
            return LanguageCatalog.language(for: "es-MX")
        }

        if let exact = LanguageCatalog.all.first(where: { $0.id.lowercased() == tag }) {
            return exact
        }
        if let bySpeechCode = LanguageCatalog.all.first(where: { $0.speechCode.lowercased() == tag }) {
            return bySpeechCode
        }

        let candidates = LanguageCatalog.all.filter {
            languagePrefix($0.id.lowercased()) == prefix
                || languagePrefix($0.speechCode.lowercased()) == prefix
        }
        guard !candidates.isEmpty else { return nil }
        return preferTyping
            ? (candidates.first(where: { $0.supportsTyping }) ?? candidates.first)
            : candidates.first
    }

    private static func languagePrefix(_ tag: String) -> String {
        tag.split(separator: "-", maxSplits: 1).first.map(String.init) ?? tag
    }

    /// Legacy ISO codes and common aliases macOS may still report.
    private static let legacyLanguageAliases: [String: String] = [
        "tl": "fil-PH",
        "no": "nb-NO",
        "nn": "nb-NO",
        "iw": "he-IL",
        "in": "id-ID",
    ]

    // MARK: - System region

    /// Primary languages per system region code, most relevant first. Only
    /// catalog IDs; Latin-alphabet regions point at their speech languages,
    /// script regions lead with a typing-capable language.
    private static let regionLanguages: [String: [String]] = [
        "NP": ["ne-NP", "hi-IN", "en-US"],
        "IN": ["hi-IN", "en-IN", "bn-BD", "mr-IN", "ta-IN", "te-IN"],
        "BD": ["bn-BD", "en-GB", "hi-IN", "ur-PK"],
        "PK": ["ur-PK", "pa-IN", "hi-IN", "en-GB"],
        "LK": ["si-LK", "ta-IN", "en-GB"],
        "JP": ["ja-JP", "en-US"],
        "CN": ["zh-CN", "en-US"],
        "TW": ["zh-TW", "en-US"],
        "HK": ["yue-Hant-HK", "zh-TW", "en-GB", "zh-CN"],
        "MO": ["yue-Hant-HK", "zh-TW", "pt-PT", "en-US"],
        "SA": ["ar-SA", "en-US", "ur-PK", "hi-IN"],
        "AE": ["ar-SA", "en-US", "hi-IN", "ur-PK"],
        "EG": ["ar-SA", "en-US"],
        "QA": ["ar-SA", "en-US", "hi-IN", "ur-PK"],
        "KW": ["ar-SA", "en-US", "fa-IR", "hi-IN"],
        "BH": ["ar-SA", "en-US", "hi-IN"],
        "OM": ["ar-SA", "en-US", "fa-IR"],
        "JO": ["ar-SA", "en-US"],
        "LB": ["ar-SA", "fr-FR", "en-US"],
        "MA": ["ar-SA", "fr-FR", "en-US"],
        "DZ": ["ar-SA", "fr-FR", "en-US"],
        "TN": ["ar-SA", "fr-FR", "en-US"],
        "IQ": ["ar-SA", "fa-IR", "en-US"],
        "IR": ["fa-IR", "ar-SA", "en-US"],
        "AF": ["fa-IR", "ur-PK", "en-US"],
        "IL": ["he-IL", "ar-SA", "en-US"],
        "RU": ["ru-RU", "uk-UA", "en-US"],
        "UA": ["uk-UA", "ru-RU", "en-US"],
        "RS": ["sr-RS", "en-US"],
        "BY": ["be-BY", "ru-RU", "en-US"],
        "BG": ["bg-BG", "ru-RU", "en-US"],
        "GR": ["el-GR", "en-US"],
        "CY": ["el-GR", "en-GB"],
        "TH": ["th-TH", "en-US"],
        "ET": ["am-ET", "ti-ET", "en-US"],
        "ER": ["ti-ET", "am-ET", "en-US"],
        "KR": ["ko-KR", "en-US"],
        "VN": ["vi-VN", "en-US"],
        "ID": ["id-ID", "ms-MY", "en-US"],
        "MY": ["ms-MY", "zh-CN", "ta-IN", "en-US"],
        "SG": ["en-GB", "zh-CN", "ms-MY", "ta-IN"],
        "PH": ["fil-PH", "en-US"],
        "KE": ["sw-KE", "en-GB"],
        "TZ": ["sw-KE", "en-GB"],
        "DE": ["de-DE", "en-US"],
        "AT": ["de-DE", "en-US"],
        "CH": ["de-DE", "fr-FR", "it-IT", "en-US"],
        "FR": ["fr-FR", "en-US"],
        "BE": ["nl-NL", "fr-FR", "en-US"],
        "ES": ["es-ES", "en-US"],
        "MX": ["es-MX", "en-US"],
        "AR": ["es-MX", "en-US"],
        "CO": ["es-MX", "en-US"],
        "CL": ["es-MX", "en-US"],
        "PE": ["es-MX", "en-US"],
        "BR": ["pt-BR", "en-US"],
        "PT": ["pt-PT", "en-US"],
        "IT": ["it-IT", "en-US"],
        "NL": ["nl-NL", "en-US"],
        "PL": ["pl-PL", "en-US"],
        "TR": ["tr-TR", "en-US"],
        "SE": ["sv-SE", "en-US"],
        "NO": ["nb-NO", "en-US"],
        "DK": ["da-DK", "en-US"],
        "FI": ["fi-FI", "sv-SE", "en-US"],
        "CZ": ["cs-CZ", "en-US"],
        "RO": ["ro-RO", "en-US"],
        "HU": ["hu-HU", "en-US"],
        "GB": ["en-GB", "en-US"],
        "IE": ["en-GB", "en-US"],
        "AU": ["en-AU", "en-US"],
        "NZ": ["en-AU", "en-US"],
        "US": ["en-US", "es-MX"],
        "CA": ["en-US", "fr-FR"],
    ]

    // MARK: - Text Input Sources

    private static func stringProperty(_ source: TISInputSource, _ key: CFString) -> String? {
        guard let raw = TISGetInputSourceProperty(source, key) else { return nil }
        return Unmanaged<CFString>.fromOpaque(raw).takeUnretainedValue() as String
    }

    private static func languagesProperty(_ source: TISInputSource) -> [String] {
        guard let raw = TISGetInputSourceProperty(source, kTISPropertyInputSourceLanguages) else { return [] }
        let array = Unmanaged<CFArray>.fromOpaque(raw).takeUnretainedValue()
        guard CFGetTypeID(array) == CFArrayGetTypeID() else {
            // Single-language sources expose a bare CFString instead of an array.
            let single = Unmanaged<CFString>.fromOpaque(raw).takeUnretainedValue() as String
            return single.isEmpty ? [] : [single]
        }
        var tags: [String] = []
        for index in 0..<CFArrayGetCount(array) {
            guard let element = CFArrayGetValueAtIndex(array, index) else { continue }
            tags.append(Unmanaged<CFString>.fromOpaque(element).takeUnretainedValue() as String)
        }
        return tags
    }
}
