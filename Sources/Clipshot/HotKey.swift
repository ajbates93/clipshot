import Carbon.HIToolbox
import Foundation

/// A system-wide hotkey registered through Carbon. Needs no Accessibility permission.
final class HotKey {
    private var hotKeyRef: EventHotKeyRef?
    private let action: () -> Void
    private let id: UInt32

    /// Live instances, keyed by id, so the shared C callback can find its owner.
    private static var registry: [UInt32: HotKey] = [:]
    private static var nextID: UInt32 = 1

    /// One application-wide handler dispatches every hotkey. Installing the same
    /// handler again fails with eventHandlerAlreadyInstalledErr (-9866), so it's done once.
    private static let handlerInstalled: Bool = {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, _ -> OSStatus in
                var hotKeyID = EventHotKeyID()
                GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                if let hotKey = HotKey.registry[hotKeyID.id] {
                    DispatchQueue.main.async { hotKey.action() }
                }
                return noErr
            },
            1,
            &eventType,
            nil,
            nil
        )
        if status != noErr { NSLog("Clipshot: InstallEventHandler failed: \(status)") }
        return status == noErr
    }()

    /// - Returns: nil if the key combination could not be registered (e.g. taken by another app).
    init?(keyCode: Int, modifiers: Int, action: @escaping () -> Void) {
        guard HotKey.handlerInstalled else { return nil }
        self.action = action
        self.id = HotKey.nextID
        HotKey.nextID += 1

        let hotKeyID = EventHotKeyID(signature: OSType(0x434C_5348), id: id) // 'CLSH'
        let status = RegisterEventHotKey(
            UInt32(keyCode),
            UInt32(modifiers),
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
        guard status == noErr else {
            NSLog("Clipshot: RegisterEventHotKey(\(keyCode), \(modifiers)) failed: \(status)")
            return nil
        }
        HotKey.registry[id] = self
    }

    deinit {
        if let hotKeyRef { UnregisterEventHotKey(hotKeyRef) }
        HotKey.registry[id] = nil
    }
}
