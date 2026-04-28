import Foundation

enum MagicBytes {
    static func detectFormat(at url: URL) -> ArchiveFormat? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }

        guard let data = try? handle.read(upToCount: 16), data.count >= 4 else { return nil }

        let bytes = [UInt8](data)

        // ZIP: PK\x03\x04
        if bytes[0] == 0x50, bytes[1] == 0x4B, bytes[2] == 0x03, bytes[3] == 0x04 {
            return .zip
        }

        // 7z: 7z\xBC\xAF\x27\x1C
        if data.count >= 6,
           bytes[0] == 0x37, bytes[1] == 0x7A, bytes[2] == 0xBC,
           bytes[3] == 0xAF, bytes[4] == 0x27, bytes[5] == 0x1C {
            return .sevenZip
        }

        // RAR: Rar!\x1A\x07
        if data.count >= 7,
           bytes[0] == 0x52, bytes[1] == 0x61, bytes[2] == 0x72,
           bytes[3] == 0x21, bytes[4] == 0x1A, bytes[5] == 0x07 {
            return .rar
        }

        // GZ: \x1F\x8B
        if bytes[0] == 0x1F, bytes[1] == 0x8B {
            if hasInnerTar(at: url) {
                return .tarGz
            }
            return .gz
        }

        // BZ2: BZ
        if bytes[0] == 0x42, bytes[1] == 0x5A {
            if hasInnerTar(at: url) {
                return .tarBz2
            }
            return .bz2
        }

        // XZ: \xFD7zXZ\x00
        if data.count >= 6,
           bytes[0] == 0xFD, bytes[1] == 0x37, bytes[2] == 0x7A,
           bytes[3] == 0x58, bytes[4] == 0x5A, bytes[5] == 0x00 {
            if hasInnerTar(at: url) {
                return .tarXz
            }
            return .xz
        }

        // LZMA: starts with \x5D\x00\x00
        if bytes[0] == 0x5D, bytes[1] == 0x00, bytes[2] == 0x00 {
            return .lzma
        }

        // ISO 9660: signature at offset 0x8001
        if let isoFormat = detectISO(at: url) {
            return isoFormat
        }

        // CAB: MSCF
        if bytes[0] == 0x4D, bytes[1] == 0x53, bytes[2] == 0x43, bytes[3] == 0x46 {
            return .cab
        }

        // CPIO: various magic numbers
        if (bytes[0] == 0xC7, bytes[1] == 0x71) == (true, true) ||
           (bytes[0] == 0x71, bytes[1] == 0xC7) == (true, true) {
            return .cpio
        }

        // TAR: check for ustar at offset 257
        if let tarFormat = detectTar(at: url) {
            return tarFormat
        }

        // Fall back to file extension
        return formatFromExtension(url.pathExtension.lowercased())
    }

    private static func detectISO(at url: URL) -> ArchiveFormat? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }

        do {
            try handle.seek(toOffset: 0x8001)
            guard let data = try handle.read(upToCount: 5), data.count == 5 else { return nil }
            let marker = String(data: data, encoding: .ascii)
            return marker == "CD001" ? .iso : nil
        } catch {
            return nil
        }
    }

    private static func detectTar(at url: URL) -> ArchiveFormat? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }

        do {
            try handle.seek(toOffset: 257)
            guard let data = try handle.read(upToCount: 5), data.count == 5 else { return nil }
            let marker = String(data: data, encoding: .ascii)
            return marker == "ustar" ? .tar : nil
        } catch {
            return nil
        }
    }

    private static func hasInnerTar(at url: URL) -> Bool {
        let name = url.deletingPathExtension().pathExtension.lowercased()
        if name == "tar" { return true }

        let fullName = url.lastPathComponent.lowercased()
        return fullName.hasSuffix(".tar.gz") || fullName.hasSuffix(".tgz") ||
               fullName.hasSuffix(".tar.bz2") || fullName.hasSuffix(".tbz") || fullName.hasSuffix(".tbz2") ||
               fullName.hasSuffix(".tar.xz") || fullName.hasSuffix(".txz")
    }

    static func formatFromExtension(_ ext: String) -> ArchiveFormat? {
        switch ext {
        case "zip": .zip
        case "7z": .sevenZip
        case "rar": .rar
        case "tar": .tar
        case "gz", "tgz": .tarGz
        case "bz2", "tbz", "tbz2": .tarBz2
        case "xz", "txz": .tarXz
        case "lzma": .lzma
        case "iso": .iso
        case "cab": .cab
        case "cpio": .cpio
        case "pax": .pax
        default: nil
        }
    }
}
