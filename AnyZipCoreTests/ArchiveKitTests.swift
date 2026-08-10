import XCTest
import AnyZipCore

final class ArchiveKitTests: XCTestCase {
    private var workDir: URL!

    override func setUpWithError() throws {
        workDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("AnyZipTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: workDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: workDir)
    }

    // MARK: - Round trips

    func testRoundTripsEveryCreatableFormat() throws {
        let sources = try makeSourceFiles()

        for format in FormatRegistry.creatableFormats {
            let output = workDir.appendingPathComponent("out.\(format.fileExtension)")

            try ArchiveKit.compress(urls: sources, to: output, format: format)

            let archive = try ArchiveKit.open(url: output)
            XCTAssertEqual(archive.format, format, "reopened as the wrong format")
            XCTAssertEqual(archive.entries.count, sources.count, "\(format): entry count")

            let destination = workDir.appendingPathComponent("extract-\(format.fileExtension)")
            try archive.extract(to: destination)

            XCTAssertEqual(try contents(of: "hello.txt", under: destination), "hello anyzip")
            XCTAssertEqual(try contents(of: "nested.txt", under: destination), String(repeating: "x", count: 5000))
        }
    }

    /// Archives this project did not write. A backend can round-trip its own
    /// output and still be wrong about everyone else's.
    func testReadsArchivesWrittenBySystemTar() throws {
        _ = try makeSourceFiles()

        for (name, flags) in [("foreign.tar", "cf"), ("foreign.tar.gz", "czf")] {
            let output = workDir.appendingPathComponent(name)
            try runTar([flags, output.path, "hello.txt", "nested.txt"])

            let archive = try ArchiveKit.open(url: output)
            XCTAssertEqual(archive.entries.count, 2, "\(name): entry count")

            let destination = workDir.appendingPathComponent("extract-\(name)")
            try archive.extract(to: destination)
            XCTAssertEqual(try contents(of: "hello.txt", under: destination), "hello anyzip")
        }
    }

    // MARK: - Detection

    /// The extension is a hint, not the answer: detection reads magic bytes.
    func testDetectsFormatFromContentWhenExtensionLies() throws {
        let sources = try makeSourceFiles()
        let zip = workDir.appendingPathComponent("real.zip")
        try ArchiveKit.compress(urls: sources, to: zip, format: .zip)

        let disguised = workDir.appendingPathComponent("not-a-zip.dat")
        try FileManager.default.moveItem(at: zip, to: disguised)

        XCTAssertEqual(try ArchiveKit.open(url: disguised).format, .zip)
    }

    func testRejectsAFileThatIsNotAnArchive() throws {
        let text = workDir.appendingPathComponent("plain.txt")
        try "not an archive".write(to: text, atomically: true, encoding: .utf8)

        XCTAssertThrowsError(try ArchiveKit.open(url: text)) { error in
            guard case ArchiveError.unsupportedFormat = error else {
                return XCTFail("expected unsupportedFormat, got \(error)")
            }
        }
    }

    func testRejectsAMissingFile() {
        let missing = workDir.appendingPathComponent("nope.zip")

        XCTAssertThrowsError(try ArchiveKit.open(url: missing)) { error in
            guard case ArchiveError.fileNotFound = error else {
                return XCTFail("expected fileNotFound, got \(error)")
            }
        }
    }

    func testRefusesToCreateAFormatItCanOnlyRead() throws {
        let sources = try makeSourceFiles()
        let output = workDir.appendingPathComponent("out.rar")

        XCTAssertThrowsError(try ArchiveKit.compress(urls: sources, to: output, format: .rar)) { error in
            guard case ArchiveError.compressionFailed = error else {
                return XCTFail("expected compressionFailed, got \(error)")
            }
        }
    }

    // MARK: - Entry metadata

    func testReportsUncompressedSizes() throws {
        let sources = try makeSourceFiles()
        let output = workDir.appendingPathComponent("sizes.zip")
        try ArchiveKit.compress(urls: sources, to: output, format: .zip)

        let archive = try ArchiveKit.open(url: output)
        let nested = try XCTUnwrap(archive.entries.first { $0.name == "nested.txt" })
        XCTAssertEqual(nested.size, 5000)
        XCTAssertFalse(nested.isDirectory)
    }

    // MARK: - Helpers

    private func makeSourceFiles() throws -> [URL] {
        let hello = workDir.appendingPathComponent("hello.txt")
        let nested = workDir.appendingPathComponent("nested.txt")
        try "hello anyzip".write(to: hello, atomically: true, encoding: .utf8)
        try String(repeating: "x", count: 5000).write(to: nested, atomically: true, encoding: .utf8)
        return [hello, nested]
    }

    /// Entry paths differ by backend, so find the file rather than assume where it landed.
    private func contents(of name: String, under directory: URL) throws -> String {
        let enumerator = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil)
        let match = enumerator?.compactMap { $0 as? URL }.first { $0.lastPathComponent == name }
        let url = try XCTUnwrap(match, "\(name) is missing from \(directory.lastPathComponent)")
        return try String(contentsOf: url, encoding: .utf8)
    }

    private func runTar(_ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
        process.arguments = arguments
        process.currentDirectoryURL = workDir
        try process.run()
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0, "tar \(arguments.joined(separator: " "))")
    }
}
