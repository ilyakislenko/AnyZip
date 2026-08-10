import Cocoa
import FinderSync
import AnyZipCore

// Finder drives every entry point here on the main thread, and every line of it
// touches AppKit. Saying so once is what lets the archive work below be an
// explicit hop off the main thread rather than an accident.
// @unchecked only because FIFinderSync predates Sendable: a main-actor class is
// normally Sendable on its own, but it cannot be while its superclass is not.
@MainActor
final class AnyZipFinderSync: FIFinderSync, @unchecked Sendable {
    override init() {
        super.init()
        // Monitor all volumes
        FIFinderSyncController.default().directoryURLs = [URL(fileURLWithPath: "/")]
    }

    // MARK: - Context Menu

    // FIFinderSync declares this nonisolated, so an override cannot claim main-actor
    // isolation — but Finder does call it on the main thread, and it has to return a
    // built menu synchronously. assumeIsolated states that contract instead of
    // hiding it behind an unchecked capture.
    // NSMenu is not Sendable, so it cannot be assumeIsolated's result; it is built
    // and handed back on the one thread this ever runs on.
    nonisolated override func menu(for menuKind: FIMenuKind) -> NSMenu? {
        nonisolated(unsafe) var built: NSMenu?
        MainActor.assumeIsolated { built = buildMenu(for: menuKind) }
        return built
    }

    @MainActor
    private func buildMenu(for menuKind: FIMenuKind) -> NSMenu? {
        guard menuKind == .contextualMenuForItems else { return nil }
        guard let items = FIFinderSyncController.default().selectedItemURLs(), !items.isEmpty else { return nil }

        let menu = NSMenu(title: "AnyZip")

        let hasArchives = items.contains { FormatRegistry.canHandle(url: $0) }
        let hasNonArchives = items.contains { !FormatRegistry.canHandle(url: $0) }

        if hasArchives {
            addExtractionItems(to: menu, items: items.filter { FormatRegistry.canHandle(url: $0) })
        }

        if hasArchives && hasNonArchives {
            menu.addItem(.separator())
        }

        if hasNonArchives || !hasArchives {
            addCompressionItems(to: menu, items: items)
        }

        return menu
    }

    private func addExtractionItems(to menu: NSMenu, items: [URL]) {
        let extractHere = NSMenuItem(
            title: "Extract Here",
            action: #selector(extractHere(_:)),
            keyEquivalent: ""
        )
        extractHere.image = NSImage(systemSymbolName: "arrow.down.doc", accessibilityDescription: nil)
        menu.addItem(extractHere)

        if items.count == 1, let item = items.first {
            let folderName = item.deletingPathExtension().lastPathComponent
            let extractToFolder = NSMenuItem(
                title: "Extract to \"\(folderName)\"/",
                action: #selector(extractToFolder(_:)),
                keyEquivalent: ""
            )
            menu.addItem(extractToFolder)
        }

        let extractTo = NSMenuItem(
            title: "Extract to...",
            action: #selector(extractToChosen(_:)),
            keyEquivalent: ""
        )
        menu.addItem(extractTo)

        menu.addItem(.separator())

        let verify = NSMenuItem(
            title: "Verify Archive",
            action: #selector(verifyArchive(_:)),
            keyEquivalent: ""
        )
        verify.image = NSImage(systemSymbolName: "checkmark.shield", accessibilityDescription: nil)
        menu.addItem(verify)
    }

    private func addCompressionItems(to menu: NSMenu, items: [URL]) {
        let compressZip = NSMenuItem(
            title: "Compress to ZIP",
            action: #selector(compressToZip(_:)),
            keyEquivalent: ""
        )
        compressZip.image = NSImage(systemSymbolName: "doc.zipper", accessibilityDescription: nil)
        menu.addItem(compressZip)

        let compress7z = NSMenuItem(
            title: "Compress to 7z",
            action: #selector(compressTo7z(_:)),
            keyEquivalent: ""
        )
        menu.addItem(compress7z)

        let compressTo = NSMenuItem(
            title: "Compress to...",
            action: #selector(compressToChosen(_:)),
            keyEquivalent: ""
        )
        menu.addItem(compressTo)

        menu.addItem(.separator())

        let compressWithPassword = NSMenuItem(
            title: "Compress with Password...",
            action: #selector(compressWithPassword(_:)),
            keyEquivalent: ""
        )
        compressWithPassword.image = NSImage(systemSymbolName: "lock.doc", accessibilityDescription: nil)
        menu.addItem(compressWithPassword)
    }

    // MARK: - Extraction Actions

    @objc private func extractHere(_ sender: NSMenuItem) {
        guard let items = FIFinderSyncController.default().selectedItemURLs() else { return }
        for url in items where FormatRegistry.canHandle(url: url) {
            let destination = url.deletingLastPathComponent()
            extractInBackground(url: url, to: destination)
        }
    }

    @objc private func extractToFolder(_ sender: NSMenuItem) {
        guard let items = FIFinderSyncController.default().selectedItemURLs(),
              let url = items.first else { return }
        let folderName = url.deletingPathExtension().lastPathComponent
        let destination = url.deletingLastPathComponent().appendingPathComponent(folderName)
        extractInBackground(url: url, to: destination)
    }

    @objc private func extractToChosen(_ sender: NSMenuItem) {
        guard let items = FIFinderSyncController.default().selectedItemURLs() else { return }

        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = "Extract"

        panel.begin { response in
            guard response == .OK, let destination = panel.url else { return }
            for url in items where FormatRegistry.canHandle(url: url) {
                self.extractInBackground(url: url, to: destination)
            }
        }
    }

    @objc private func verifyArchive(_ sender: NSMenuItem) {
        guard let items = FIFinderSyncController.default().selectedItemURLs() else { return }

        // Detached, not Task {}: the class is main-actor isolated, so a plain Task
        // would inherit that and read the archive on the thread drawing Finder.
        Task.detached {
            for url in items where FormatRegistry.canHandle(url: url) {
                do {
                    let valid = try ArchiveKit.verify(url: url)
                    await MainActor.run {
                        let alert = NSAlert()
                        alert.messageText = valid ? "Archive is valid" : "Archive may be corrupted"
                        alert.informativeText = url.lastPathComponent
                        alert.alertStyle = valid ? .informational : .warning
                        alert.runModal()
                    }
                } catch {
                    await MainActor.run {
                        let alert = NSAlert()
                        alert.messageText = "Verification Failed"
                        alert.informativeText = error.localizedDescription
                        alert.alertStyle = .critical
                        alert.runModal()
                    }
                }
            }
        }
    }

    // MARK: - Compression Actions

    @objc private func compressToZip(_ sender: NSMenuItem) {
        compressSelectedItems(format: .zip)
    }

    @objc private func compressTo7z(_ sender: NSMenuItem) {
        compressSelectedItems(format: .sevenZip)
    }

    @objc private func compressToChosen(_ sender: NSMenuItem) {
        guard let items = FIFinderSyncController.default().selectedItemURLs(), !items.isEmpty else { return }
        showCompressOptions(items: items, withPassword: false)
    }

    @objc private func compressWithPassword(_ sender: NSMenuItem) {
        guard let items = FIFinderSyncController.default().selectedItemURLs(), !items.isEmpty else { return }
        showCompressOptions(items: items, withPassword: true)
    }

    private func compressSelectedItems(format: ArchiveFormat, password: String? = nil) {
        guard let items = FIFinderSyncController.default().selectedItemURLs(), !items.isEmpty else { return }

        let outputName: String
        if items.count == 1 {
            outputName = items[0].deletingPathExtension().lastPathComponent
        } else {
            outputName = "Archive"
        }

        let outputURL = items[0].deletingLastPathComponent()
            .appendingPathComponent(outputName)
            .appendingPathExtension(format.fileExtension)

        Task.detached {
            do {
                try ArchiveKit.compress(urls: items, to: outputURL, format: format, password: password)
                await MainActor.run {
                    NSWorkspace.shared.activateFileViewerSelecting([outputURL])
                }
            } catch {
                await MainActor.run {
                    let alert = NSAlert()
                    alert.messageText = "Compression Failed"
                    alert.informativeText = error.localizedDescription
                    alert.alertStyle = .critical
                    alert.runModal()
                }
            }
        }
    }

    private func showCompressOptions(items: [URL], withPassword: Bool) {
        let alert = NSAlert()
        alert.messageText = "Compress \(items.count) item(s)"
        alert.addButton(withTitle: "Compress")
        alert.addButton(withTitle: "Cancel")

        let container = NSView(frame: NSRect(x: 0, y: 0, width: 280, height: withPassword ? 100 : 56))

        let formatLabel = NSTextField(labelWithString: "Format:")
        formatLabel.frame = NSRect(x: 0, y: container.frame.height - 24, width: 60, height: 20)
        container.addSubview(formatLabel)

        let formatPopup = NSPopUpButton(frame: NSRect(x: 65, y: container.frame.height - 28, width: 210, height: 28))
        for format in FormatRegistry.creatableFormats {
            formatPopup.addItem(withTitle: format.displayName)
            formatPopup.lastItem?.representedObject = format
        }
        container.addSubview(formatPopup)

        var passwordField: NSSecureTextField?
        if withPassword {
            let pwdLabel = NSTextField(labelWithString: "Password:")
            pwdLabel.frame = NSRect(x: 0, y: container.frame.height - 64, width: 60, height: 20)
            container.addSubview(pwdLabel)

            let pwd = NSSecureTextField(frame: NSRect(x: 65, y: container.frame.height - 66, width: 210, height: 24))
            pwd.placeholderString = "Enter password"
            container.addSubview(pwd)
            passwordField = pwd
        }

        alert.accessoryView = container

        let response = alert.runModal()
        if response == .alertFirstButtonReturn {
            let selectedIndex = formatPopup.indexOfSelectedItem
            guard let format = formatPopup.item(at: selectedIndex)?.representedObject as? ArchiveFormat else { return }
            let password = passwordField?.stringValue.isEmpty == false ? passwordField?.stringValue : nil
            compressSelectedItems(format: format, password: password)
        }
    }

    // MARK: - Helpers

    private func extractInBackground(url: URL, to destination: URL) {
        Task.detached {
            do {
                var password = PasswordManager.shared.loadPassword(for: url.lastPathComponent)

                let archive = try ArchiveKit.open(url: url, password: password)

                if archive.isEncrypted, password == nil {
                    password = await AnyZipFinderSync.promptForPassword(archiveName: url.lastPathComponent)
                    guard let password else { return }
                }

                try archive.extract(to: destination, password: password)

                await MainActor.run {
                    NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: destination.path)
                }
            } catch {
                await MainActor.run {
                    let alert = NSAlert()
                    alert.messageText = "Extraction Failed"
                    alert.informativeText = error.localizedDescription
                    alert.alertStyle = .critical
                    alert.runModal()
                }
            }
        }
    }

    private static func promptForPassword(archiveName: String) -> String? {
        let alert = NSAlert()
        alert.messageText = "Password Required"
        alert.informativeText = "\(archiveName) is encrypted."
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Cancel")

        let input = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        input.placeholderString = "Enter password"
        alert.accessoryView = input
        alert.window.initialFirstResponder = input

        let response = alert.runModal()
        if response == .alertFirstButtonReturn {
            let password = input.stringValue
            return password.isEmpty ? nil : password
        }
        return nil
    }
}
