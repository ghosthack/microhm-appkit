import AppKit
import MicrohmCore

/// One row of the permissions sheet: a System Settings pane that affects sessions or
/// the Phone page.
enum MacPermissionsPane: CaseIterable {
    case files, disk, localNetwork, firewall, automation, accessibility, screenRecording

    private static let settingsScheme = "x-apple.systempreferences:"
    private static let privacySettings = "com.apple.settings.PrivacySecurity.extension"
    private static let networkSettings = "com.apple.Network-Settings.extension"
    private static let legacySecurity = "com.apple.preference.security"

    private var baseTitle: String {
        switch self {
        case .files: return "Files & Folders"
        case .disk: return "Full Disk Access"
        case .localNetwork: return "Local Network"
        case .firewall: return "Firewall"
        case .automation: return "Automation"
        case .accessibility: return "Accessibility"
        case .screenRecording: return "Screen & System Audio Recording"
        }
    }

    var details: String {
        switch self {
        case .files: return "Use projects in protected folders such as Desktop or Documents."
        case .disk: return "Add the app if your workflow needs broader access to protected files."
        case .localNetwork: return "Let a session connect to devices on your local network."
        case .firewall: return "Allow incoming connections for the Phone page if the firewall blocks them."
        case .automation: return "Allow a tool in a session to control specific apps through Apple Events."
        case .accessibility: return "Let a UI automation tool interact with other apps."
        case .screenRecording: return "Allow a tool to capture the Mac screen or system audio."
        }
    }

    private var anchor: String {
        switch self {
        case .files: return "Privacy_FilesAndFolders"
        case .disk: return "Privacy_AllFiles"
        case .localNetwork: return "Privacy_LocalNetwork"
        case .firewall: return "Firewall"
        case .automation: return "Privacy_Automation"
        case .accessibility: return "Privacy_Accessibility"
        case .screenRecording: return "Privacy_ScreenCapture"
        }
    }

    func title(macVersion: Int) -> String {
        // Sequoia (15) renamed the pane. Sonoma (14) still calls it Screen Recording.
        self == .screenRecording && macVersion < 15 ? "Screen Recording" : baseTitle
    }

    func settingsUrl(macVersion: Int) -> String {
        let section = macVersion < 13 ? Self.legacySecurity
            : self == .firewall ? Self.networkSettings : Self.privacySettings
        return Self.settingsScheme + section + "?" + anchor
    }

    func settingsPath(macVersion: Int) -> String {
        if self == .firewall {
            return macVersion < 13 ? "Security & Privacy › Firewall › Firewall Options"
                : "Network › Firewall › Options"
        }
        let section = macVersion < 13 ? "Security & Privacy › Privacy" : "Privacy & Security"
        return section + " › " + title(macVersion: macVersion)
    }
}

/// Shortcuts to the macOS settings that affect sessions and the Phone page (Java's
/// `MacPermissionsDialog`): one row per pane with an Open Settings button, as a sheet.
/// The completion gets true only when the user marks this version's review done.
final class MacPermissionsSheet: NSWindowController {

    private static var current: MacPermissionsSheet?

    private var completion: ((Bool) -> Void)?
    private let settingsName: String
    private let pathLabel = NSTextField(wrappingLabelWithString: "")

    static func present(on parent: NSWindow, reviewPending: Bool, completion: @escaping (Bool) -> Void) {
        guard current == nil else { return }
        let sheet = MacPermissionsSheet()
        sheet.completion = completion
        sheet.build(reviewPending: reviewPending)
        guard let window = sheet.window else { return }
        current = sheet
        parent.beginSheet(window) { _ in
            current = nil
        }
    }

    static func macMajorVersion() -> Int {
        ProcessInfo.processInfo.operatingSystemVersion.majorVersion
    }

    private init() {
        let version = MacPermissionsSheet.macMajorVersion()
        settingsName = version < 13 ? "System Preferences" : "System Settings"
        let window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 540, height: 400),
                             styleMask: [.titled, .docModalWindow], backing: .buffered, defer: true)
        window.title = "macOS Permissions"
        super.init(window: window)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("not used")
    }

    private func build(reviewPending: Bool) {
        guard let window else { return }
        let version = MacPermissionsSheet.macMajorVersion()
        let title = NSTextField(labelWithString: "macOS Permissions")
        title.font = .systemFont(ofSize: 15, weight: .semibold)
        let guidance = NSTextField(wrappingLabelWithString: "Grant the access your workflow needs in \(settingsName)."
            + " Some entries appear after you use a feature that requests access. Use the app named in the macOS prompt.")
        guidance.textColor = .secondaryLabelColor
        guidance.font = .systemFont(ofSize: NSFont.smallSystemFontSize)

        let rows = NSStackView()
        rows.orientation = .vertical
        rows.spacing = 8
        for pane in MacPermissionsPane.allCases {
            if pane == .localNetwork && version < 15 {
                continue
            }
            rows.addArrangedSubview(row(pane, macVersion: version))
        }

        pathLabel.stringValue = "Some changes take effect after you quit and reopen the app."
        pathLabel.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        pathLabel.textColor = .secondaryLabelColor

        let dismiss = NSButton(title: reviewPending ? "Later" : "Close", target: self, action: #selector(dismissed(_:)))
        dismiss.keyEquivalent = "\u{1b}"
        var buttons: [NSView] = [NSView(), dismiss]
        if reviewPending {
            let done = NSButton(title: "Done", target: self, action: #selector(done(_:)))
            done.keyEquivalent = "\r"
            buttons.append(done)
        }
        let buttonRow = NSStackView(views: buttons)
        buttonRow.spacing = 10

        let stack = NSStackView(views: [title, guidance, rows, pathLabel, buttonRow])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.setCustomSpacing(4, after: title)
        stack.setCustomSpacing(6, after: pathLabel)
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        stack.translatesAutoresizingMaskIntoConstraints = false
        let content = NSView()
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            stack.topAnchor.constraint(equalTo: content.topAnchor),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            guidance.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -40),
            pathLabel.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -40),
            rows.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -40),
            buttonRow.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -40),
        ])
        window.contentView = content
    }

    private func row(_ pane: MacPermissionsPane, macVersion: Int) -> NSView {
        let title = NSTextField(labelWithString: pane.title(macVersion: macVersion))
        title.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        let details = NSTextField(wrappingLabelWithString: pane.details)
        details.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        details.textColor = .secondaryLabelColor
        let text = NSStackView(views: [title, details])
        text.orientation = .vertical
        text.alignment = .leading
        text.spacing = 2
        text.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let open = NSButton(title: "Open Settings", target: self, action: #selector(openPane(_:)))
        open.cell?.representedObject = pane
        open.setAccessibilityLabel("Open \(pane.title(macVersion: macVersion)) settings")
        open.toolTip = pane.settingsPath(macVersion: macVersion)
        open.setContentHuggingPriority(.required, for: .horizontal)
        let row = NSStackView(views: [text, open])
        row.alignment = .centerY
        row.translatesAutoresizingMaskIntoConstraints = false
        return row
    }

    @objc private func openPane(_ sender: NSButton) {
        guard let pane = sender.cell?.representedObject as? MacPermissionsPane else { return }
        let version = MacPermissionsSheet.macMajorVersion()
        let path = pane.settingsPath(macVersion: version)
        pathLabel.stringValue = "If needed, choose \(path)."
        openSettings(url: pane.settingsUrl(macVersion: version), settingsPath: path)
    }

    private func openSettings(url urlString: String, settingsPath: String) {
        if let url = URL(string: urlString), NSWorkspace.shared.open(url) {
            return
        }
        if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.systempreferences"),
           NSWorkspace.shared.open(app) {
            return
        }
        guard let window else { return }
        let alert = NSAlert()
        alert.messageText = "Could not open \(settingsName)"
        alert.informativeText = "Open \(settingsName) and choose \(settingsPath)."
        alert.addButton(withTitle: "OK")
        alert.beginSheetModal(for: window)
    }

    @objc private func dismissed(_ sender: Any?) {
        close(reviewed: false)
    }

    @objc private func done(_ sender: Any?) {
        close(reviewed: true)
    }

    private func close(reviewed: Bool) {
        guard let window else { return }
        window.sheetParent?.endSheet(window)
        completion?(reviewed)
        completion = nil
    }
}
