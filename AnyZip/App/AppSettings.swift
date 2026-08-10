import Foundation
import AnyZipCore

enum ExtractionDestination: String, CaseIterable {
    case nextToArchive = "nextToArchive"
    case downloads = "downloads"
    case ask = "ask"

    var displayName: String {
        switch self {
        case .nextToArchive: "Next to Archive"
        case .downloads: "Downloads"
        case .ask: "Ask Every Time"
        }
    }
}

@Observable
@MainActor
final class AppSettings {
    static let shared = AppSettings()

    private let defaults = UserDefaults.standard
    private let prefix = "com.anyzip."

    var launchAtLogin: Bool {
        get { defaults.bool(forKey: prefix + "launchAtLogin") }
        set { defaults.set(newValue, forKey: prefix + "launchAtLogin") }
    }

    var defaultFormat: ArchiveFormat {
        get {
            let raw = defaults.string(forKey: prefix + "defaultFormat") ?? "zip"
            return ArchiveFormat(rawValue: raw) ?? .zip
        }
        set { defaults.set(newValue.rawValue, forKey: prefix + "defaultFormat") }
    }

    var compressionLevel: CompressionLevel {
        get {
            let raw = defaults.integer(forKey: prefix + "compressionLevel")
            return CompressionLevel(rawValue: raw) ?? .normal
        }
        set { defaults.set(newValue.rawValue, forKey: prefix + "compressionLevel") }
    }

    var extractionDestination: ExtractionDestination {
        get {
            let raw = defaults.string(forKey: prefix + "extractionDestination") ?? "nextToArchive"
            return ExtractionDestination(rawValue: raw) ?? .nextToArchive
        }
        set { defaults.set(newValue.rawValue, forKey: prefix + "extractionDestination") }
    }

    private init() {}
}
