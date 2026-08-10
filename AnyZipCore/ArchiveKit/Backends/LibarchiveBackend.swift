import Foundation
import CLibArchive

/// archive_entry.h spells the AE_IF* file types as cast macros, which Swift does
/// not import. Same values as the POSIX S_IF* bits.
private let aeIfReg: mode_t = 0o100000
private let aeIfDir: mode_t = 0o040000

struct LibarchiveBackend {
    static func listContents(at url: URL, password: String? = nil) throws -> [ArchiveEntry] {
        let archive = archive_read_new()
        defer { archive_read_free(archive) }

        archive_read_support_format_all(archive)
        archive_read_support_filter_all(archive)

        if let password {
            archive_read_add_passphrase(archive, password)
        }

        let result = url.path.withCString { path in
            archive_read_open_filename(archive, path, 10240)
        }

        guard result == ARCHIVE_OK else {
            let error = String(cString: archive_error_string(archive))
            if error.contains("passphrase") || error.contains("password") || error.contains("encrypted") {
                throw ArchiveError.passwordRequired
            }
            throw ArchiveError.backendError(error)
        }

        var entries: [ArchiveEntry] = []
        var entry: OpaquePointer?

        while archive_read_next_header(archive, &entry) == ARCHIVE_OK {
            guard let entry else { continue }

            let path = String(cString: archive_entry_pathname(entry))
            let size = UInt64(archive_entry_size(entry))
            let isDir = archive_entry_filetype(entry) == aeIfDir

            let mtime = archive_entry_mtime(entry)
            let date = mtime > 0 ? Date(timeIntervalSince1970: TimeInterval(mtime)) : nil

            entries.append(ArchiveEntry(
                path: path,
                size: size,
                compressedSize: 0,
                modificationDate: date,
                isDirectory: isDir
            ))

            archive_read_data_skip(archive)
        }

        return entries
    }

    static func extract(
        url: URL,
        to destination: URL,
        password: String? = nil,
        progress: ((Double) -> Void)? = nil
    ) throws {
        let archive = archive_read_new()
        let disk = archive_write_disk_new()
        defer {
            archive_read_free(archive)
            archive_write_free(disk)
        }

        archive_read_support_format_all(archive)
        archive_read_support_filter_all(archive)
        archive_write_disk_set_options(disk,
            ARCHIVE_EXTRACT_TIME |
            ARCHIVE_EXTRACT_PERM |
            ARCHIVE_EXTRACT_ACL |
            ARCHIVE_EXTRACT_FFLAGS
        )
        archive_write_disk_set_standard_lookup(disk)

        if let password {
            archive_read_add_passphrase(archive, password)
        }

        let result = url.path.withCString { path in
            archive_read_open_filename(archive, path, 10240)
        }

        guard result == ARCHIVE_OK else {
            let error = String(cString: archive_error_string(archive))
            if error.contains("passphrase") || error.contains("password") {
                throw ArchiveError.passwordRequired
            }
            throw ArchiveError.backendError(error)
        }

        // Count entries for progress
        let entries = (try? listContents(at: url, password: password)) ?? []
        let totalEntries = max(entries.count, 1)
        var processedEntries = 0

        var entry: OpaquePointer?

        while archive_read_next_header(archive, &entry) == ARCHIVE_OK {
            guard let entry else { continue }

            // Rewrite path to extract into destination directory
            let originalPath = String(cString: archive_entry_pathname(entry))
            let fullPath = destination.appendingPathComponent(originalPath).path
            fullPath.withCString { path in
                archive_entry_set_pathname(entry, path)
            }

            let writeResult = archive_write_header(disk, entry)
            guard writeResult == ARCHIVE_OK else {
                let error = String(cString: archive_error_string(disk))
                if error.contains("passphrase") || error.contains("password") {
                    throw ArchiveError.wrongPassword
                }
                throw ArchiveError.extractionFailed(error)
            }

            if archive_entry_size(entry) > 0 {
                try copyData(from: archive, to: disk)
            }

            archive_write_finish_entry(disk)

            processedEntries += 1
            progress?(Double(processedEntries) / Double(totalEntries))
        }
    }

    static func compress(
        urls: [URL],
        to outputURL: URL,
        format: ArchiveFormat,
        password: String? = nil,
        compressionLevel: CompressionLevel = .normal
    ) throws {
        let archive = archive_write_new()
        defer { archive_write_free(archive) }

        switch format {
        case .zip:
            archive_write_set_format_zip(archive)
            if let password {
                archive_write_set_options(archive, "zip:encryption=aes256")
                archive_write_set_passphrase(archive, password)
            }
        case .sevenZip:
            archive_write_set_format_7zip(archive)
            if let password {
                archive_write_set_passphrase(archive, password)
            }
        case .tar:
            archive_write_set_format_pax_restricted(archive)
        case .tarGz:
            archive_write_set_format_pax_restricted(archive)
            archive_write_add_filter_gzip(archive)
        case .tarBz2:
            archive_write_set_format_pax_restricted(archive)
            archive_write_add_filter_bzip2(archive)
        case .tarXz:
            archive_write_set_format_pax_restricted(archive)
            archive_write_add_filter_xz(archive)
        default:
            throw ArchiveError.compressionFailed("Format \(format.displayName) does not support creation")
        }

        let result = outputURL.path.withCString { path in
            archive_write_open_filename(archive, path)
        }

        guard result == ARCHIVE_OK else {
            throw ArchiveError.compressionFailed(String(cString: archive_error_string(archive)))
        }

        for url in urls {
            try addEntry(archive: archive, url: url, basePath: url.deletingLastPathComponent().path)
        }

        archive_write_close(archive)
    }

    // MARK: - Private

    private static func copyData(from reader: OpaquePointer?, to writer: OpaquePointer?) throws {
        var buffer: UnsafeRawPointer?
        var size: Int = 0
        var offset: Int64 = 0

        while true {
            let result = archive_read_data_block(reader, &buffer, &size, &offset)
            if result == ARCHIVE_EOF { break }
            guard result == ARCHIVE_OK else {
                throw ArchiveError.extractionFailed(String(cString: archive_error_string(reader)))
            }
            archive_write_data_block(writer, buffer, size, offset)
        }
    }

    private static func addEntry(archive: OpaquePointer?, url: URL, basePath: String) throws {
        let fm = FileManager.default
        let isDirectory = (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false

        if isDirectory {
            let contents = try fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)
            for item in contents {
                try addEntry(archive: archive, url: item, basePath: basePath)
            }
            return
        }

        let entry = archive_entry_new()
        defer { archive_entry_free(entry) }

        let relativePath = url.path.replacingOccurrences(of: basePath + "/", with: "")
        relativePath.withCString { path in
            archive_entry_set_pathname(entry, path)
        }

        let attrs = try fm.attributesOfItem(atPath: url.path)
        let fileSize = (attrs[.size] as? UInt64) ?? 0
        let modDate = (attrs[.modificationDate] as? Date) ?? Date()

        archive_entry_set_size(entry, Int64(fileSize))
        archive_entry_set_filetype(entry, UInt32(aeIfReg))
        archive_entry_set_perm(entry, 0o644)
        archive_entry_set_mtime(entry, Int(modDate.timeIntervalSince1970), 0)

        archive_write_header(archive, entry)

        if let data = fm.contents(atPath: url.path) {
            data.withUnsafeBytes { buffer in
                archive_write_data(archive, buffer.baseAddress, data.count)
            }
        }
    }
}
