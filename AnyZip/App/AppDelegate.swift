import AppKit
import SwiftUI
import AnyZipCore
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var settingsWindow: NSWindow?
    private var progressWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupStatusItem()

        // Register as handler for supported archive types
        registerAsFileHandler()
    }

    // MARK: - Status Item

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "doc.zipper", accessibilityDescription: "AnyZip")
        }

        statusItem.menu = buildMenu()
    }

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()

        let launchAtLogin = NSMenuItem(
            title: "Launch at Login",
            action: #selector(toggleLaunchAtLogin),
            keyEquivalent: ""
        )
        launchAtLogin.state = AppSettings.shared.launchAtLogin ? .on : .off
        menu.addItem(launchAtLogin)

        menu.addItem(.separator())

        let defaultFormatMenu = NSMenu()
        for format in FormatRegistry.creatableFormats {
            let item = NSMenuItem(
                title: format.displayName,
                action: #selector(setDefaultFormat(_:)),
                keyEquivalent: ""
            )
            item.representedObject = format
            item.state = format == AppSettings.shared.defaultFormat ? .on : .off
            defaultFormatMenu.addItem(item)
        }
        let formatItem = NSMenuItem(title: "Default Format", action: nil, keyEquivalent: "")
        formatItem.submenu = defaultFormatMenu
        menu.addItem(formatItem)

        let compressionMenu = NSMenu()
        for level in CompressionLevel.allCases {
            let item = NSMenuItem(
                title: level.displayName,
                action: #selector(setCompressionLevel(_:)),
                keyEquivalent: ""
            )
            item.representedObject = level.rawValue
            item.state = level == AppSettings.shared.compressionLevel ? .on : .off
            compressionMenu.addItem(item)
        }
        let compressionItem = NSMenuItem(title: "Compression Level", action: nil, keyEquivalent: "")
        compressionItem.submenu = compressionMenu
        menu.addItem(compressionItem)

        menu.addItem(.separator())

        let extractMenu = NSMenu()
        for destination in ExtractionDestination.allCases {
            let item = NSMenuItem(
                title: destination.displayName,
                action: #selector(setExtractionDestination(_:)),
                keyEquivalent: ""
            )
            item.representedObject = destination.rawValue
            item.state = destination == AppSettings.shared.extractionDestination ? .on : .off
            extractMenu.addItem(item)
        }
        let extractItem = NSMenuItem(title: "Extract to", action: nil, keyEquivalent: "")
        extractItem.submenu = extractMenu
        menu.addItem(extractItem)

        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "About AnyZip", action: #selector(showAbout), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(quit), keyEquivalent: "q"))

        return menu
    }

    // MARK: - Actions

    @objc private func toggleLaunchAtLogin() {
        AppSettings.shared.launchAtLogin.toggle()
        if AppSettings.shared.launchAtLogin {
            try? SMAppService.mainApp.register()
        } else {
            try? SMAppService.mainApp.unregister()
        }
        statusItem.menu = buildMenu()
    }

    @objc private func setDefaultFormat(_ sender: NSMenuItem) {
        guard let format = sender.representedObject as? ArchiveFormat else { return }
        AppSettings.shared.defaultFormat = format
        statusItem.menu = buildMenu()
    }

    @objc private func setCompressionLevel(_ sender: NSMenuItem) {
        guard let rawValue = sender.representedObject as? Int,
              let level = CompressionLevel(rawValue: rawValue) else { return }
        AppSettings.shared.compressionLevel = level
        statusItem.menu = buildMenu()
    }

    @objc private func setExtractionDestination(_ sender: NSMenuItem) {
        guard let rawValue = sender.representedObject as? String,
              let dest = ExtractionDestination(rawValue: rawValue) else { return }
        AppSettings.shared.extractionDestination = dest
        statusItem.menu = buildMenu()
    }

    @objc private func showAbout() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    // MARK: - File Handling

    private func registerAsFileHandler() {
        // File handling is registered via Info.plist UTI declarations.
        // The system calls application(_:open:) when the user double-clicks an archive.
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            extractArchive(at: url)
        }
    }

    private func extractArchive(at url: URL) {
        let destination = resolveExtractionDestination(for: url)

        Task { @MainActor in
            let progressVC = ProgressViewController(
                archiveName: url.lastPathComponent,
                onCancel: { /* handled by task cancellation */ }
            )

            let window = NSWindow(contentViewController: progressVC)
            window.title = "Extracting..."
            window.styleMask = [.titled, .closable]
            window.setContentSize(NSSize(width: 360, height: 120))
            window.center()
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            self.progressWindow = window

            do {
                var password: String? = PasswordManager.shared.loadPassword(for: url.lastPathComponent)

                let archive = try ArchiveKit.open(url: url, password: password)

                if archive.isEncrypted, password == nil {
                    password = await promptForPassword(archiveName: url.lastPathComponent)
                    guard let password else {
                        window.close()
                        return
                    }
                }

                try archive.extract(to: destination, password: password) { progress in
                    Task { @MainActor in
                        progressVC.updateProgress(progress)
                    }
                }

                window.close()
                NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: destination.path)
            } catch ArchiveError.passwordRequired {
                let password = await promptForPassword(archiveName: url.lastPathComponent)
                window.close()
                if let password {
                    retryExtraction(at: url, password: password)
                }
            } catch ArchiveError.wrongPassword {
                window.close()
                showAlert(title: "Wrong Password", message: "The password you entered is incorrect.")
            } catch {
                window.close()
                showAlert(title: "Extraction Failed", message: error.localizedDescription)
            }
        }
    }

    private func retryExtraction(at url: URL, password: String) {
        let destination = resolveExtractionDestination(for: url)
        Task {
            do {
                let archive = try ArchiveKit.open(url: url, password: password)
                try archive.extract(to: destination, password: password)
                await MainActor.run {
                    NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: destination.path)
                }
            } catch {
                await MainActor.run {
                    showAlert(title: "Extraction Failed", message: error.localizedDescription)
                }
            }
        }
    }

    private func resolveExtractionDestination(for url: URL) -> URL {
        switch AppSettings.shared.extractionDestination {
        case .nextToArchive:
            let name = url.deletingPathExtension().lastPathComponent
            return url.deletingLastPathComponent().appendingPathComponent(name)
        case .downloads:
            let name = url.deletingPathExtension().lastPathComponent
            return FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first!
                .appendingPathComponent(name)
        case .ask:
            // For simplicity, default to next-to-archive; the Finder extension handles the picker
            let name = url.deletingPathExtension().lastPathComponent
            return url.deletingLastPathComponent().appendingPathComponent(name)
        }
    }

    @MainActor
    private func promptForPassword(archiveName: String) async -> String? {
        await withCheckedContinuation { continuation in
            let alert = NSAlert()
            alert.messageText = "Password Required"
            alert.informativeText = "\(archiveName) is encrypted."
            alert.alertStyle = .informational
            alert.addButton(withTitle: "OK")
            alert.addButton(withTitle: "Cancel")

            let input = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
            input.placeholderString = "Enter password"
            alert.accessoryView = input

            let saveCheckbox = NSButton(checkboxWithTitle: "Save to Keychain", target: nil, action: nil)
            saveCheckbox.frame = NSRect(x: 0, y: -28, width: 260, height: 20)

            let container = NSView(frame: NSRect(x: 0, y: 0, width: 260, height: 56))
            input.frame = NSRect(x: 0, y: 28, width: 260, height: 24)
            container.addSubview(input)
            container.addSubview(saveCheckbox)
            alert.accessoryView = container

            alert.window.initialFirstResponder = input

            let response = alert.runModal()
            if response == .alertFirstButtonReturn {
                let password = input.stringValue
                if saveCheckbox.state == .on {
                    PasswordManager.shared.savePassword(password, for: archiveName)
                }
                continuation.resume(returning: password.isEmpty ? nil : password)
            } else {
                continuation.resume(returning: nil)
            }
        }
    }

    private func showAlert(title: String, message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.runModal()
    }
}
