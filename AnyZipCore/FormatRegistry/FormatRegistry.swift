import Foundation
import UniformTypeIdentifiers

public struct FormatRegistry {
    public struct FormatInfo: Sendable {
        public let format: ArchiveFormat
        public let extensions: [String]
        public let utTypes: [UTType]
        public let canExtract: Bool
        public let canCreate: Bool
    }

    public static let supportedFormats: [FormatInfo] = [
        FormatInfo(format: .zip, extensions: ["zip"], utTypes: [.zip], canExtract: true, canCreate: true),
        FormatInfo(format: .sevenZip, extensions: ["7z"], utTypes: [UTType("org.7-zip.7-zip-archive")].compactMap { $0 }, canExtract: true, canCreate: true),
        FormatInfo(format: .rar, extensions: ["rar"], utTypes: [UTType("com.rarlab.rar-archive")].compactMap { $0 }, canExtract: true, canCreate: false),
        FormatInfo(format: .tar, extensions: ["tar"], utTypes: [UTType("public.tar-archive")].compactMap { $0 }, canExtract: true, canCreate: true),
        FormatInfo(format: .tarGz, extensions: ["tar.gz", "tgz"], utTypes: [.gzip], canExtract: true, canCreate: true),
        FormatInfo(format: .tarBz2, extensions: ["tar.bz2", "tbz", "tbz2"], utTypes: [.bz2], canExtract: true, canCreate: true),
        FormatInfo(format: .tarXz, extensions: ["tar.xz", "txz"], utTypes: [UTType("org.tukaani.xz-archive")].compactMap { $0 }, canExtract: true, canCreate: true),
        FormatInfo(format: .gz, extensions: ["gz"], utTypes: [.gzip], canExtract: true, canCreate: false),
        FormatInfo(format: .bz2, extensions: ["bz2"], utTypes: [.bz2], canExtract: true, canCreate: false),
        FormatInfo(format: .xz, extensions: ["xz"], utTypes: [UTType("org.tukaani.xz-archive")].compactMap { $0 }, canExtract: true, canCreate: false),
        FormatInfo(format: .lzma, extensions: ["lzma"], utTypes: [UTType("org.tukaani.lzma-archive")].compactMap { $0 }, canExtract: true, canCreate: false),
        FormatInfo(format: .iso, extensions: ["iso"], utTypes: [.diskImage], canExtract: true, canCreate: false),
        FormatInfo(format: .cab, extensions: ["cab"], utTypes: [UTType("com.microsoft.cab-archive")].compactMap { $0 }, canExtract: true, canCreate: false),
        FormatInfo(format: .cpio, extensions: ["cpio"], utTypes: [UTType("public.cpio-archive")].compactMap { $0 }, canExtract: true, canCreate: false),
        FormatInfo(format: .pax, extensions: ["pax"], utTypes: [UTType("public.tar-archive")].compactMap { $0 }, canExtract: true, canCreate: false),
    ]

    public static let extractableExtensions: Set<String> = {
        Set(supportedFormats.filter(\.canExtract).flatMap(\.extensions))
    }()

    public static let creatableFormats: [ArchiveFormat] = {
        supportedFormats.filter(\.canCreate).map(\.format)
    }()

    public static func format(for url: URL) -> ArchiveFormat? {
        MagicBytes.detectFormat(at: url)
    }

    public static func canHandle(url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        if extractableExtensions.contains(ext) { return true }

        // Check compound extensions like .tar.gz
        let name = url.lastPathComponent.lowercased()
        return extractableExtensions.contains(where: { name.hasSuffix(".\($0)") })
    }

    public static func info(for format: ArchiveFormat) -> FormatInfo? {
        supportedFormats.first { $0.format == format }
    }
}
