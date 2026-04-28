import Foundation

/// Backend for 7z archives that need special handling beyond libarchive.
/// libarchive handles most 7z files well, but encrypted 7z with header encryption
/// requires the LZMA SDK or falls back to the 7zz CLI tool.
struct SevenZipBackend {
    private static var sevenZipPath: String? {
        // Check bundled binary first, then system
        let bundled = Bundle.main.path(forAuxiliaryExecutable: "7zz")
        if let bundled, FileManager.default.isExecutableFile(atPath: bundled) {
            return bundled
        }
        // Check common Homebrew paths
        let paths = ["/opt/homebrew/bin/7zz", "/usr/local/bin/7zz", "/opt/homebrew/bin/7z", "/usr/local/bin/7z"]
        return paths.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    static func isAvailable() -> Bool {
        sevenZipPath != nil
    }

    static func listContents(at url: URL, password: String? = nil) throws -> [ArchiveEntry] {
        guard let binary = sevenZipPath else {
            throw ArchiveError.backendError("7zz binary not found. Install via: brew install 7zip")
        }

        var args = ["l", "-slt", url.path]
        if let password {
            args.insert("-p\(password)", at: 1)
        }

        let output = try runProcess(binary, arguments: args)

        if output.contains("Wrong password") || output.contains("Can not open encrypted archive") {
            throw password != nil ? ArchiveError.wrongPassword : ArchiveError.passwordRequired
        }

        return parseListOutput(output)
    }

    static func extract(
        url: URL,
        to destination: URL,
        password: String? = nil,
        progress: ((Double) -> Void)? = nil
    ) throws {
        guard let binary = sevenZipPath else {
            throw ArchiveError.backendError("7zz binary not found")
        }

        var args = ["x", "-y", "-o\(destination.path)", url.path]
        if let password {
            args.insert("-p\(password)", at: 1)
        }

        let output = try runProcess(binary, arguments: args)

        if output.contains("Wrong password") {
            throw ArchiveError.wrongPassword
        }
        if output.contains("ERROR") {
            throw ArchiveError.extractionFailed(output)
        }
    }

    // MARK: - Private

    private static func runProcess(_ path: String, arguments: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments

        let pipe = Pipe()
        let errorPipe = Pipe()
        process.standardOutput = pipe
        process.standardError = errorPipe

        try process.run()
        process.waitUntilExit()

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        let errorData = errorPipe.fileHandleForReading.readDataToEndOfFile()
        let output = String(data: data, encoding: .utf8) ?? ""
        let errorOutput = String(data: errorData, encoding: .utf8) ?? ""

        return output + errorOutput
    }

    private static func parseListOutput(_ output: String) -> [ArchiveEntry] {
        var entries: [ArchiveEntry] = []
        var currentEntry: [String: String] = [:]

        for line in output.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.isEmpty {
                if let path = currentEntry["Path"], !path.isEmpty {
                    let size = UInt64(currentEntry["Size"] ?? "0") ?? 0
                    let packed = UInt64(currentEntry["Packed Size"] ?? "0") ?? 0
                    let isDir = currentEntry["Folder"] == "+"
                    let date = parseDateString(currentEntry["Modified"])

                    entries.append(ArchiveEntry(
                        path: path,
                        size: size,
                        compressedSize: packed,
                        modificationDate: date,
                        isDirectory: isDir
                    ))
                }
                currentEntry = [:]
                continue
            }

            if let separatorIndex = trimmed.firstIndex(of: "=") {
                let key = String(trimmed[trimmed.startIndex..<separatorIndex]).trimmingCharacters(in: .whitespaces)
                let value = String(trimmed[trimmed.index(after: separatorIndex)...]).trimmingCharacters(in: .whitespaces)
                currentEntry[key] = value
            }
        }

        return entries
    }

    private static func parseDateString(_ dateStr: String?) -> Date? {
        guard let dateStr else { return nil }
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.date(from: dateStr)
    }
}
