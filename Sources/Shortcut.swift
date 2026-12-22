import AppKit
import Carbon

final class Shortcut {
    static let target = "abnerworks.Typora"
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    var onPress: () -> Void = {}
    var onConflict: () -> Void = {}

    init() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let context, let event else { return OSStatus(eventNotHandledErr) }
            var key = EventHotKeyID()
            guard GetEventParameter(event, EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &key) == noErr,
                key.signature == 0x5459434C, key.id == 1 else { return OSStatus(eventNotHandledErr) }
            Unmanaged<Shortcut>.fromOpaque(context).takeUnretainedValue().onPress()
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    func update() {
        if NSWorkspace.shared.frontmostApplication?.bundleIdentifier == Self.target {
            guard hotKey == nil else { return }
            let id = EventHotKeyID(signature: 0x5459434C, id: 1)
            if handler == nil || RegisterEventHotKey(UInt32(kVK_ANSI_V), UInt32(cmdKey | optionKey),
                id, GetApplicationEventTarget(), 0, &hotKey) != noErr { onConflict() }
        } else if let hotKey {
            UnregisterEventHotKey(hotKey)
            self.hotKey = nil
        }
    }

    deinit {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        if let handler { RemoveEventHandler(handler) }
    }

    static func paste(into app: NSRunningApplication) -> Bool {
        guard CGPreflightPostEventAccess(), !app.isTerminated, app.bundleIdentifier == target,
              app == NSWorkspace.shared.frontmostApplication,
              let down = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true),
              let up = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false)
        else { return false }
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.postToPid(app.processIdentifier)
        up.postToPid(app.processIdentifier)
        return true
    }
}
