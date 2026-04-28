import Foundation

public enum ArchiveFormat: String, CaseIterable, Sendable {
    case zip
    case sevenZip = "7z"
    case rar
    case tar
    case tarGz = "tar.gz"
    case tarBz2 = "tar.bz2"
    case tarXz = "tar.xz"
    case gz
    case bz2
    case xz
    case lzma
    case iso
    case cab
    case cpio
    case pax

    public var displayName: String {
        switch self {
        case .zip: "ZIP"
        case .sevenZip: "7z"
        case .rar: "RAR"
        case .tar: "TAR"
        case .tarGz: "TAR.GZ"
        case .tarBz2: "TAR.BZ2"
        case .tarXz: "TAR.XZ"
        case .gz: "GZ"
        case .bz2: "BZ2"
        case .xz: "XZ"
        case .lzma: "LZMA"
        case .iso: "ISO"
        case .cab: "CAB"
        case .cpio: "CPIO"
        case .pax: "PAX"
        }
    }

    public var fileExtension: String {
        switch self {
        case .zip: "zip"
        case .sevenZip: "7z"
        case .rar: "rar"
        case .tar: "tar"
        case .tarGz: "tar.gz"
        case .tarBz2: "tar.bz2"
        case .tarXz: "tar.xz"
        case .gz: "gz"
        case .bz2: "bz2"
        case .xz: "xz"
        case .lzma: "lzma"
        case .iso: "iso"
        case .cab: "cab"
        case .cpio: "cpio"
        case .pax: "pax"
        }
    }

    public var supportsCreation: Bool {
        switch self {
        case .zip, .sevenZip, .tar, .tarGz, .tarBz2, .tarXz:
            true
        default:
            false
        }
    }

    public var supportsEncryption: Bool {
        switch self {
        case .zip, .sevenZip, .rar:
            true
        default:
            false
        }
    }

    public var usesUnrarBackend: Bool {
        self == .rar
    }
}

public enum CompressionLevel: Int, CaseIterable, Sendable {
    case fast = 1
    case normal = 5
    case maximum = 9

    public var displayName: String {
        switch self {
        case .fast: "Fast"
        case .normal: "Normal"
        case .maximum: "Maximum"
        }
    }
}
