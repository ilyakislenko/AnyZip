import Foundation

public final class ArchiveKit: Sendable {
    public let url: URL
    public let format: ArchiveFormat
    public let isEncrypted: Bool
    public let entries: [ArchiveEntry]

    private init(url: URL, format: ArchiveFormat, isEncrypted: Bool, entries: [ArchiveEntry]) {
        self.url = url
        self.format = format
        self.isEncrypted = isEncrypted
        self.entries = entries
    }

    // MARK: - Open

    public static func open(url: URL, password: String? = nil) throws -> ArchiveKit {
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw ArchiveError.fileNotFound(url)
        }

        guard let format = MagicBytes.detectFormat(at: url) else {
            throw ArchiveError.unsupportedFormat(url.pathExtension)
        }

        var entries: [ArchiveEntry] = []
        var isEncrypted = false

        do {
            entries = try readEntries(url: url, format: format, password: password)
        } catch ArchiveError.passwordRequired {
            isEncrypted = true
            // Try to list without extracting data (some formats allow this)
            if !format.usesUnrarBackend {
                entries = (try? LibarchiveBackend.listContents(at: url)) ?? []
            }
        } catch ArchiveError.wrongPassword {
            isEncrypted = true
            throw ArchiveError.wrongPassword
        }

        if password != nil {
            isEncrypted = true
        }

        return ArchiveKit(url: url, format: format, isEncrypted: isEncrypted, entries: entries)
    }

    // MARK: - Extract

    public func extract(
        to destination: URL,
        password: String? = nil,
        progress: ((Double) -> Void)? = nil
    ) throws {
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)

        if format.usesUnrarBackend {
            try UnrarBackend.extract(url: url, to: destination, password: password, progress: progress)
        } else if format == .sevenZip, isEncrypted, SevenZipBackend.isAvailable() {
            try SevenZipBackend.extract(url: url, to: destination, password: password, progress: progress)
        } else {
            try LibarchiveBackend.extract(url: url, to: destination, password: password, progress: progress)
        }
    }

    public func extract(
        entries selectedEntries: [ArchiveEntry],
        to destination: URL,
        password: String? = nil
    ) throws {
        // For selective extraction, extract all then remove unwanted
        // This is a simple approach; future versions can optimize
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        try extract(to: tempDir, password: password)

        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        let selectedPaths = Set(selectedEntries.map(\.path))

        for entry in selectedEntries where !entry.isDirectory {
            let source = tempDir.appendingPathComponent(entry.path)
            let dest = destination.appendingPathComponent(entry.path)
            try FileManager.default.createDirectory(
                at: dest.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try FileManager.default.copyItem(at: source, to: dest)
        }
    }

    // MARK: - Compress

    public static func compress(
        urls: [URL],
        to outputURL: URL,
        format: ArchiveFormat = .zip,
        password: String? = nil,
        compressionLevel: CompressionLevel = .normal
    ) throws {
        guard format.supportsCreation else {
            throw ArchiveError.compressionFailed("Format \(format.displayName) does not support creation")
        }

        if password != nil, !format.supportsEncryption {
            throw ArchiveError.compressionFailed("Format \(format.displayName) does not support encryption")
        }

        try LibarchiveBackend.compress(
            urls: urls,
            to: outputURL,
            format: format,
            password: password,
            compressionLevel: compressionLevel
        )
    }

    // MARK: - Verify

    public static func verify(url: URL, password: String? = nil) throws -> Bool {
        let archive = try ArchiveKit.open(url: url, password: password)
        // If we could list entries, the archive is valid
        return !archive.entries.isEmpty
    }

    // MARK: - Info

    public var totalSize: UInt64 {
        entries.reduce(0) { $0 + $1.size }
    }

    public var totalCompressedSize: UInt64 {
        entries.reduce(0) { $0 + $1.compressedSize }
    }

    public var fileCount: Int {
        entries.filter { !$0.isDirectory }.count
    }

    public var directoryCount: Int {
        entries.filter { $0.isDirectory }.count
    }

    // MARK: - Private

    private static func readEntries(url: URL, format: ArchiveFormat, password: String?) throws -> [ArchiveEntry] {
        if format.usesUnrarBackend {
            return try UnrarBackend.listContents(at: url, password: password)
        }

        if format == .sevenZip, SevenZipBackend.isAvailable() {
            // Try libarchive first, fall back to 7zz for encrypted
            do {
                return try LibarchiveBackend.listContents(at: url, password: password)
            } catch ArchiveError.passwordRequired {
                return try SevenZipBackend.listContents(at: url, password: password)
            }
        }

        return try LibarchiveBackend.listContents(at: url, password: password)
    }
}
