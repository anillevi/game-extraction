import Foundation

public enum ResourceLocator {
    public static func artURL(named filename: String) -> URL? {
        // 1. SwiftPM Bundle.module (works in swift test & swift run)
        if let url = Bundle.module.url(forResource: filename, withExtension: nil, subdirectory: "Art") {
            return url
        }
        // 2. Packaged macOS .app bundle Contents/Resources/Art
        if let url = Bundle.main.url(forResource: filename, withExtension: nil, subdirectory: "Art") {
            return url
        }
        // 3. Direct bundle resource lookup
        let name = (filename as NSString).deletingPathExtension
        let ext = (filename as NSString).pathExtension
        if let url = Bundle.module.url(forResource: name, withExtension: ext, subdirectory: "Art") {
            return url
        }
        if let url = Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "Art") {
            return url
        }
        // 4. Relative filesystem fallback during local dev
        let candidates = [
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
                .appendingPathComponent("Sources/DeadlineCore/Resources/Art/\(filename)"),
            Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/Art/\(filename)"),
        ]
        for candidate in candidates where FileManager.default.fileExists(atPath: candidate.path) {
            return candidate
        }
        return nil
    }
}
