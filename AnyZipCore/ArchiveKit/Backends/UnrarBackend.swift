import Foundation
import CUnrar

struct UnrarBackend {
    static func listContents(at url: URL, password: String? = nil) throws -> [ArchiveEntry] {
        var archiveData = RAROpenArchiveData()
        let pathCopy = strdup(url.path)
        defer { free(pathCopy) }

        archiveData.ArcName = pathCopy
        archiveData.OpenMode = RAR_OM_LIST

        guard let handle = RAROpenArchive(&archiveData) else {
            if archiveData.OpenResult == UInt32(ERAR_BAD_ARCHIVE) {
                throw ArchiveError.corruptedArchive("Invalid RAR archive")
            }
            throw ArchiveError.backendError("Failed to open RAR archive (code: \(archiveData.OpenResult))")
        }
        defer { RARCloseArchive(handle) }

        if let password {
            password.withCString { pwd in
                RARSetPassword(handle, UnsafeMutablePointer(mutating: pwd))
            }
        }

        var entries: [ArchiveEntry] = []
        var header = RARHeaderDataEx()

        while RARReadHeaderEx(handle, &header) == ERAR_SUCCESS {
            let name = withUnsafePointer(to: header.FileName) { ptr in
                ptr.withMemoryRebound(to: CChar.self, capacity: 1024) { cStr in
                    String(cString: cStr)
                }
            }

            let isDir = (header.Flags & RHDF_DIRECTORY) != 0
            let size = UInt64(header.UnpSizeHigh) << 32 | UInt64(header.UnpSize)
            let compressedSize = UInt64(header.PackSizeHigh) << 32 | UInt64(header.PackSize)

            let date = parseRarDate(header.FileTime)

            entries.append(ArchiveEntry(
                path: name,
                size: size,
                compressedSize: compressedSize,
                modificationDate: date,
                isDirectory: isDir
            ))

            let skipResult = RARProcessFile(handle, RAR_SKIP, nil, nil)
            if skipResult == ERAR_BAD_DATA {
                throw ArchiveError.passwordRequired
            }
        }

        return entries
    }

    static func extract(
        url: URL,
        to destination: URL,
        password: String? = nil,
        progress: ((Double) -> Void)? = nil
    ) throws {
        // First pass: count entries
        let entries = try listContents(at: url, password: password)
        let totalEntries = max(entries.count, 1)

        // Second pass: extract
        var archiveData = RAROpenArchiveData()
        let pathCopy = strdup(url.path)
        defer { free(pathCopy) }

        archiveData.ArcName = pathCopy
        archiveData.OpenMode = RAR_OM_EXTRACT

        guard let handle = RAROpenArchive(&archiveData) else {
            throw ArchiveError.backendError("Failed to open RAR archive")
        }
        defer { RARCloseArchive(handle) }

        if let password {
            password.withCString { pwd in
                RARSetPassword(handle, UnsafeMutablePointer(mutating: pwd))
            }
        }

        let destPath = strdup(destination.path)
        defer { free(destPath) }

        var header = RARHeaderDataEx()
        var processedEntries = 0

        while RARReadHeaderEx(handle, &header) == ERAR_SUCCESS {
            let result = RARProcessFile(handle, RAR_EXTRACT, destPath, nil)

            if result == ERAR_BAD_DATA {
                throw ArchiveError.wrongPassword
            } else if result != ERAR_SUCCESS {
                throw ArchiveError.extractionFailed("RAR extraction error (code: \(result))")
            }

            processedEntries += 1
            progress?(Double(processedEntries) / Double(totalEntries))
        }
    }

    private static func parseRarDate(_ dosTime: UInt32) -> Date {
        var components = DateComponents()
        components.second = Int((dosTime & 0x1F) * 2)
        components.minute = Int((dosTime >> 5) & 0x3F)
        components.hour = Int((dosTime >> 11) & 0x1F)
        components.day = Int((dosTime >> 16) & 0x1F)
        components.month = Int((dosTime >> 21) & 0x0F)
        components.year = Int((dosTime >> 25) & 0x7F) + 1980
        return Calendar.current.date(from: components) ?? Date()
    }
}
