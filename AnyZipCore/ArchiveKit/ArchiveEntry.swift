import Foundation

public struct ArchiveEntry: Identifiable, Sendable {
    public let id = UUID()
    public let path: String
    public let size: UInt64
    public let compressedSize: UInt64
    public let modificationDate: Date?
    public let isDirectory: Bool

    public var name: String {
        (path as NSString).lastPathComponent
    }

    public var depth: Int {
        let trimmed = isDirectory ? String(path.dropLast()) : path
        return trimmed.components(separatedBy: "/").count - 1
    }

    public var parentPath: String? {
        let components = path.components(separatedBy: "/")
        if components.count <= 1 { return nil }
        let parent = components.dropLast().joined(separator: "/")
        return parent.isEmpty ? nil : parent + "/"
    }

    public var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)
    }

    public init(
        path: String,
        size: UInt64 = 0,
        compressedSize: UInt64 = 0,
        modificationDate: Date? = nil,
        isDirectory: Bool = false
    ) {
        self.path = path
        self.size = size
        self.compressedSize = compressedSize
        self.modificationDate = modificationDate
        self.isDirectory = isDirectory
    }
}
