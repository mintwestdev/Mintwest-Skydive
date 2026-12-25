import AVFoundation

struct VoiceOption: Identifiable, Equatable {
    let id: String
    let name: String
    let language: String
    let quality: AVSpeechSynthesisVoiceQuality
    var label: String {
        let tier: String
        switch quality {
        case .premium: tier = "Premium"
        case .enhanced: tier = "Enhanced"
        case .default: tier = "Default"
        @unknown default: return "\(name) · \(language)"
        }
        return "\(name) · \(language) · \(tier)"
    }

    static func eligible(id: String, language: String, traits: AVSpeechSynthesisVoice.Traits) -> Bool {
        let code = language.lowercased().replacingOccurrences(of: "_", with: "-")
        return id.hasPrefix("com.apple.") && (code == "en" || code.hasPrefix("en-"))
            && traits.intersection([.isNoveltyVoice, .isPersonalVoice]).isEmpty
    }

    static func ordered(_ items: [VoiceOption]) -> [VoiceOption] {
        var ids = Set<String>()
        return items.filter { ids.insert($0.id).inserted }.sorted {
            if $0.quality != $1.quality { return $0.quality.rawValue > $1.quality.rawValue }
            if $0.language != $1.language {
                if $0.language == "en-US" { return true }
                if $1.language == "en-US" { return false }
                return $0.language < $1.language
            }
            return ($0.name, $0.id) < ($1.name, $1.id)
        }
    }

    static func installed() -> [VoiceOption] {
        ordered(AVSpeechSynthesisVoice.speechVoices().compactMap { item in
            guard eligible(id: item.identifier, language: item.language, traits: item.voiceTraits),
                  let voice = AVSpeechSynthesisVoice(identifier: item.identifier) else { return nil }
            return VoiceOption(id: voice.identifier, name: voice.name, language: voice.language,
                               quality: voice.quality)
        })
    }

    static func resolve<T>(_ preferred: String?, in choices: [VoiceOption],
                           lookup: (String) -> T?) -> (VoiceOption, T)? {
        let first = choices.filter { $0.id == preferred }
        for item in first + choices.filter({ $0.id != preferred }) {
            if let result = lookup(item.id) { return (item, result) }
        }
        return nil
    }
}

struct VoicePreference {
    let file: URL
    func load() -> String? { try? String(contentsOf: file, encoding: .utf8) }
    func save(_ id: String) throws {
        try id.write(to: file, atomically: true, encoding: .utf8)
    }
}
