import QuickLookUI
import SwiftUI
import AnyZipCore

final class PreviewProvider: QLPreviewProvider, QLPreviewingController {
    func providePreview(for request: QLFilePreviewRequest) async throws -> QLPreviewReply {
        let url = request.fileURL
        let contentType = UTType.html

        return QLPreviewReply(dataOfContentType: contentType, contentSize: CGSize(width: 600, height: 400)) { replyToUpdate in
            replyToUpdate.title = url.lastPathComponent

            var entries: [ArchiveEntry] = []
            var format: ArchiveFormat?
            var isEncrypted = false
            var errorMessage: String?

            do {
                let archive = try ArchiveKit.open(url: url)
                entries = archive.entries
                format = archive.format
                isEncrypted = archive.isEncrypted
            } catch ArchiveError.passwordRequired {
                isEncrypted = true
                format = MagicBytes.detectFormat(at: url)
            } catch {
                errorMessage = error.localizedDescription
                format = MagicBytes.detectFormat(at: url)
            }

            let html = Self.generateHTML(
                fileName: url.lastPathComponent,
                entries: entries,
                format: format,
                isEncrypted: isEncrypted,
                errorMessage: errorMessage,
                fileSize: Self.fileSize(at: url)
            )

            return html.data(using: .utf8) ?? Data()
        }
    }

    private static func fileSize(at url: URL) -> String {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attrs[.size] as? UInt64 else { return "Unknown" }
        return ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)
    }

    private static func generateHTML(
        fileName: String,
        entries: [ArchiveEntry],
        format: ArchiveFormat?,
        isEncrypted: Bool,
        errorMessage: String?,
        fileSize: String
    ) -> String {
        let fileCount = entries.filter { !$0.isDirectory }.count
        let dirCount = entries.filter { $0.isDirectory }.count
        let totalSize = ByteCountFormatter.string(
            fromByteCount: Int64(entries.reduce(0) { $0 + $1.size }),
            countStyle: .file
        )

        let formatName = format?.displayName ?? "Unknown"
        let encryptedBadge = isEncrypted ? " <span class=\"badge\">Encrypted</span>" : ""

        var rows = ""

        if let errorMessage {
            rows = "<tr><td colspan='2' class='error'>\(escapeHTML(errorMessage))</td></tr>"
        } else if entries.isEmpty, isEncrypted {
            rows = "<tr><td colspan='2' class='encrypted'>Password required to view contents</td></tr>"
        } else {
            let sorted = entries.sorted { a, b in
                if a.isDirectory != b.isDirectory { return a.isDirectory }
                return a.path.localizedStandardCompare(b.path) == .orderedAscending
            }

            for entry in sorted.prefix(200) {
                let icon = entry.isDirectory ? "&#128193;" : "&#128196;"
                let indent = String(repeating: "&nbsp;&nbsp;&nbsp;", count: entry.depth)
                let size = entry.isDirectory ? "" : entry.formattedSize
                rows += "<tr><td>\(indent)\(icon) \(escapeHTML(entry.name))</td><td class='size'>\(size)</td></tr>"
            }

            if sorted.count > 200 {
                rows += "<tr><td colspan='2' class='more'>... and \(sorted.count - 200) more entries</td></tr>"
            }
        }

        return """
        <!DOCTYPE html>
        <html>
        <head>
        <meta charset="utf-8">
        <style>
            @media (prefers-color-scheme: dark) {
                body { background: #1e1e1e; color: #e0e0e0; }
                table { border-color: #444; }
                tr:hover { background: #2a2a2a; }
                .footer { background: #252525; border-color: #444; }
                .badge { background: #c44; }
            }
            @media (prefers-color-scheme: light) {
                body { background: #fff; color: #333; }
                table { border-color: #ddd; }
                tr:hover { background: #f5f5f5; }
                .footer { background: #f8f8f8; border-color: #ddd; }
                .badge { background: #d33; }
            }
            * { margin: 0; padding: 0; box-sizing: border-box; }
            body { font-family: -apple-system, BlinkMacSystemFont, sans-serif; font-size: 13px; padding: 16px; }
            h1 { font-size: 15px; font-weight: 600; margin-bottom: 12px; }
            table { width: 100%; border-collapse: collapse; }
            td { padding: 3px 8px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
            td.size { text-align: right; color: #888; min-width: 80px; }
            .footer { position: fixed; bottom: 0; left: 0; right: 0; padding: 8px 16px; font-size: 12px; border-top: 1px solid; display: flex; justify-content: space-between; }
            .badge { color: white; padding: 2px 6px; border-radius: 4px; font-size: 11px; font-weight: 600; }
            .encrypted, .error { text-align: center; padding: 40px; color: #888; font-style: italic; }
            .more { text-align: center; color: #888; padding: 8px; }
        </style>
        </head>
        <body>
            <h1>\(escapeHTML(fileName))</h1>
            <table>\(rows)</table>
            <div class="footer">
                <span>\(fileCount) files, \(dirCount) folders — \(totalSize)</span>
                <span>\(formatName)\(encryptedBadge)</span>
            </div>
        </body>
        </html>
        """
    }

    private static func escapeHTML(_ string: String) -> String {
        string
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}
