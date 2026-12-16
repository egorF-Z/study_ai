import Foundation

// MARK: - Config
// Reads secrets from Config.plist (not tracked by git).
// Add "Config.plist" to your .gitignore.

enum Config {
    static var geminiAPIKey: String {
        guard
            let path = Bundle.main.path(forResource: "Config", ofType: "plist"),
            let dict = NSDictionary(contentsOfFile: path),
            let key  = dict["GEMINI_API_KEY"] as? String,
            !key.isEmpty,
            key != "YOUR_GEMINI_API_KEY_HERE"
        else { return "" }
        return key
    }
}
