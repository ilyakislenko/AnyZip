import AppKit

final class ProgressViewController: NSViewController {
    private let archiveName: String
    private let onCancel: () -> Void
    private var progressIndicator: NSProgressIndicator!
    private var label: NSTextField!

    init(archiveName: String, onCancel: @escaping () -> Void) {
        self.archiveName = archiveName
        self.onCancel = onCancel
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func loadView() {
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 360, height: 120))

        label = NSTextField(labelWithString: "Extracting \(archiveName)...")
        label.font = .systemFont(ofSize: 13)
        label.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(label)

        progressIndicator = NSProgressIndicator()
        progressIndicator.style = .bar
        progressIndicator.isIndeterminate = false
        progressIndicator.minValue = 0
        progressIndicator.maxValue = 1
        progressIndicator.doubleValue = 0
        progressIndicator.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(progressIndicator)

        let cancelButton = NSButton(title: "Cancel", target: self, action: #selector(cancelAction))
        cancelButton.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(cancelButton)

        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: container.topAnchor, constant: 20),
            label.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 20),
            label.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -20),

            progressIndicator.topAnchor.constraint(equalTo: label.bottomAnchor, constant: 12),
            progressIndicator.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 20),
            progressIndicator.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -20),

            cancelButton.topAnchor.constraint(equalTo: progressIndicator.bottomAnchor, constant: 16),
            cancelButton.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -20),
        ])

        self.view = container
    }

    func updateProgress(_ value: Double) {
        progressIndicator.doubleValue = value
        let percentage = Int(value * 100)
        label.stringValue = "Extracting \(archiveName)... \(percentage)%"
    }

    @objc private func cancelAction() {
        onCancel()
        view.window?.close()
    }
}
