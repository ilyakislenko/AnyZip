import Foundation

public enum ArchiveError: LocalizedError {
    case fileNotFound(URL)
    case unsupportedFormat(String)
    case corruptedArchive(String)
    case passwordRequired
    case wrongPassword
    case extractionFailed(String)
    case compressionFailed(String)
    case cancelled
    case backendError(String)

    public var errorDescription: String? {
        switch self {
        case .fileNotFound(let url):
            "File not found: \(url.lastPathComponent)"
        case .unsupportedFormat(let ext):
            "Unsupported archive format: \(ext)"
        case .corruptedArchive(let detail):
            "Archive is corrupted: \(detail)"
        case .passwordRequired:
            "This archive requires a password"
        case .wrongPassword:
            "Incorrect password"
        case .extractionFailed(let detail):
            "Extraction failed: \(detail)"
        case .compressionFailed(let detail):
            "Compression failed: \(detail)"
        case .cancelled:
            "Operation was cancelled"
        case .backendError(let detail):
            "Archive engine error: \(detail)"
        }
    }
}
