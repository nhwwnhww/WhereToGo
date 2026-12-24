import Foundation

enum AIConfigStore {
    static let geminiAPIKeyStorageKey = "whereToGo_geminiAPIKey"
    static let geminiModelStorageKey = "whereToGo_geminiModel"
    static let defaultModel = "gemini-2.5-flash"

    static var apiKey: String {
        (UserDefaults.standard.string(forKey: geminiAPIKeyStorageKey) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static var modelName: String {
        let saved = (UserDefaults.standard.string(forKey: geminiModelStorageKey) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return saved.isEmpty ? defaultModel : saved
    }

    static var hasAPIKey: Bool {
        !apiKey.isEmpty
    }
}
