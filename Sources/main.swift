import AppKit
import UniformTypeIdentifiers

final class TyporaClip: NSObject, NSApplicationDelegate {
    private let shortcut = Shortcut()
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let panel = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 440, height: 318),
        styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
    private let result = NSTextField(labelWithString: "Ready for a screenshot")
    private let access = NSButton(title: "Enable direct paste…", target: nil, action: nil)
    private var busy = false
    private var toast: NSPanel?

    func applicationDidFinishLaunching(_ notification: Notification) {
        item.button?.image = NSImage(systemSymbolName: "photo.on.rectangle", accessibilityDescription: "TyporaClip")
        item.button?.toolTip = "TyporaClip · Embed a clipboard image"
        let menu = NSMenu()
        for (title, action) in [("Open TyporaClip", #selector(show)), ("Copy Clipboard Image as Markdown", #selector(copyImage)), ("Choose Image…", #selector(choose)), ("Quit TyporaClip", #selector(quit))] {
            if title.hasPrefix("Quit") { menu.addItem(.separator()) }
            let entry = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
            entry.target = self
        }
        item.menu = menu
        setupWindow()
        shortcut.onPress = { [weak self] in
            guard let app = NSWorkspace.shared.frontmostApplication, app.bundleIdentifier == Shortcut.target else { return }
            self?.run(target: app)
        }
        shortcut.onConflict = { [weak self] in self?.message("⌥⌘V unavailable. Use the menu bar.", notify: true) }
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(activeChanged),
            name: NSWorkspace.didActivateApplicationNotification, object: nil)
        shortcut.update()
        show()
    }

    private func setupWindow() {
        panel.title = "TyporaClip"
        panel.isReleasedWhenClosed = false
        panel.center()
        func add(_ v: NSView, _ x: Int, _ y: Int, _ w: Int, _ h: Int) {
            v.frame = NSRect(x: x, y: y, width: w, height: h)
            panel.contentView!.addSubview(v)
        }
        let title = NSTextField(labelWithString: "Embed an image in Typora")
        title.font = .systemFont(ofSize: 21, weight: .semibold)
        add(title, 23, 261, 390, 32)
        let hint = NSTextField(wrappingLabelWithString: "Copy a screenshot, then press ⌥⌘V in Typora.\nWithout direct paste, follow with ⌘V.")
        hint.font = .systemFont(ofSize: 14)
        add(hint, 24, 207, 396, 45)
        let copy = NSButton(title: "Copy as Markdown", target: self, action: #selector(copyImage))
        copy.bezelStyle = .rounded
        copy.keyEquivalent = "\r"
        add(copy, 17, 156, 204, 40)
        let choose = NSButton(title: "Choose Image…", target: self, action: #selector(choose))
        add(choose, 221, 156, 200, 40)
        result.font = .systemFont(ofSize: 13, weight: .medium)
        result.lineBreakMode = .byTruncatingTail
        add(result, 24, 125, 395, 21)
        let note = NSTextField(labelWithString: "Auto PNG or JPEG · Up to 90 KB of Markdown")
        note.textColor = .secondaryLabelColor
        add(note, 24, 100, 392, 20)
        add(NSBox.separator(), 24, 84, 392, 1)
        access.target = self
        access.action = #selector(enable)
        add(access, 17, 36, 218, 38)
        add(NSButton(title: "Quit", target: self, action: #selector(quit)), 338, 36, 85, 38)
        let footer = NSTextField(labelWithString: "Closing this window leaves TyporaClip in the menu bar.")
        footer.font = .systemFont(ofSize: 12)
        footer.textColor = .secondaryLabelColor
        add(footer, 24, 12, 393, 19)
    }

    @objc private func activeChanged() { shortcut.update() }
    func applicationDidBecomeActive(_ notification: Notification) { refreshAccess() }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show()
        return true
    }
    @objc private func show() {
        refreshAccess()
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }
    @objc private func quit() { NSApp.terminate(nil) }
    private func refreshAccess() {
        let granted = CGPreflightPostEventAccess()
        access.title = granted ? "Direct paste enabled" : "Enable direct paste…"
        access.isEnabled = !granted
    }
    @objc private func enable() {
        if !CGRequestPostEventAccess() {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
        }
        refreshAccess()
    }
    @objc private func copyImage() { run() }
    @objc private func choose() {
        let picker = NSOpenPanel()
        picker.allowedContentTypes = [.png, .jpeg, .heic, .tiff, .webP, .gif, .bmp]
        picker.allowsMultipleSelection = false
        if picker.runModal() == .OK, let url = picker.url { run(file: url) }
    }

    private func run(target: NSRunningApplication? = nil, file: URL? = nil) {
        guard !busy else { return }
        busy = true
        let board = NSPasteboard.general
        let version = board.changeCount
        do {
            let input: Data
            if let file {
                guard let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= Encoder.limit
                else { throw ClipError.oversized }
                input = try Data(contentsOf: file, options: .mappedIfSafe)
            } else {
                input = try Clipboard.image(board)
            }
            result.stringValue = "Compressing…"
            DispatchQueue.global(qos: .userInitiated).async {
                let conversion = Result { try Encoder.encode(input) }
                DispatchQueue.main.async {
                    defer { self.busy = false }
                    do {
                        let image = try conversion.get()
                        if let target, target.isTerminated || target != NSWorkspace.shared.frontmostApplication {
                            throw ClipError.switched
                        }
                        try Clipboard.replace(board, expected: version, markdown: image.markdown)
                        let sent = target.map { Shortcut.paste(into: $0) } ?? false
                        let prefix = sent ? "Paste sent" : "Copied · Press ⌘V"
                        self.message(prefix + " · " + image.summary, notify: target != nil || !self.panel.isKeyWindow)
                    } catch { self.message(error.localizedDescription, notify: true) }
                }
            }
        } catch {
            busy = false
            message(error.localizedDescription, notify: true)
        }
    }

    private func message(_ text: String, notify: Bool) {
        result.stringValue = text
        result.toolTip = text
        guard notify, let frame = NSScreen.main?.visibleFrame else { return }
        toast?.orderOut(nil)
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 14, weight: .medium)
        label.sizeToFit()
        let width = min(label.frame.width + 40, frame.width - 32)
        let box = NSPanel(contentRect: NSRect(x: frame.midX - width / 2, y: frame.minY + 64,
            width: width, height: 52), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        box.isOpaque = false
        box.backgroundColor = .clear
        box.hasShadow = true
        box.ignoresMouseEvents = true
        box.level = .floating
        box.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        box.hidesOnDeactivate = false
        let view = NSVisualEffectView(frame: box.contentView!.bounds)
        view.material = .popover
        view.state = .active
        view.wantsLayer = true
        view.layer?.cornerRadius = 13
        view.layer?.masksToBounds = true
        label.frame = NSRect(x: 20, y: 16, width: width - 40, height: 20)
        view.addSubview(label)
        box.contentView = view
        toast = box
        box.orderFrontRegardless()
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) { [weak box] in box?.orderOut(nil) }
    }
}

extension NSBox {
    static func separator() -> NSBox {
        let box = NSBox()
        box.boxType = .separator
        return box
    }
}

let app = NSApplication.shared
let delegate = TyporaClip()
app.delegate = delegate
app.run()
