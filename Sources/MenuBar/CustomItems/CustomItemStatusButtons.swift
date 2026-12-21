import AppKit

/// Keep the same system position keys across renames, reordering, restarts and upgrades.
struct CustomItemPin: Equatable {
    let entry: CustomItem
    let rowID: String?

    var autosaveName: String {
        let scope = rowID.map { "row." + $0 } ?? "all"
        return "Cabinet.Shortcut.\(scope).\(entry.key)"
    }
}

@MainActor final class CustomItemStatusButtons: NSObject {
    private struct Slot {
        let item: NSStatusItem
        let pin: CustomItemPin
    }
    private var slots: [Slot] = []
    var onOpen: ((CustomItem) -> Void)?
    var onEdit: ((CustomItem) -> Void)?

    func sync(_ desired: [CustomItemPin], artwork: CustomItemArtwork) {
        guard slots.map(\.pin) != desired else { return }
        let wanted = Set(desired.map(\.autosaveName))
        let byName = Dictionary(uniqueKeysWithValues: slots.map { ($0.pin.autosaveName, $0) })
        for slot in slots where !wanted.contains(slot.pin.autosaveName) {
            NSStatusBar.system.removeStatusItem(slot.item)
        }
        slots = desired.compactMap { pin in
            let retained = byName[pin.autosaveName]
            if let retained, retained.pin == pin { return retained }
            // A different pin needs a new button, otherwise it inherits the previous pin's position.
            let item = retained?.item ?? NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            if retained == nil {
                item.autosaveName = pin.autosaveName
                if !item.isVisible { item.isVisible = true }
            }
            guard let button = item.button else { NSStatusBar.system.removeStatusItem(item); return nil }
            if let image = artwork.image(for: pin.entry) {
                button.image = NSImage(cgImage: image, size: NSSize(width: 18, height: 18))
            } else {
                button.image = NSImage(systemSymbolName: "folder", accessibilityDescription: nil)
            }
            button.target = self
            button.action = #selector(pressed(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            return Slot(item: item, pin: pin)
        }
        refreshLanguage()
    }

    func refreshLanguage() {
        for slot in slots {
            let entry = slot.pin.entry
            let label = L10n.text("rows.settings.customLabel", entry.style.title(entry.url))
            let hint = L10n.text("custom.menu.hint")
            slot.item.button?.toolTip = label + "\n" + hint
            slot.item.button?.setAccessibilityLabel(label)
            slot.item.button?.setAccessibilityHelp(hint)
        }
    }

    func item(at point: CGPoint) -> MenuBarItem? {
        for slot in slots {
            guard let button = slot.item.button, let window = button.window, window.isVisible,
                  !button.isHiddenOrHasHiddenAncestor, slot.item.isVisible else { continue }
            let frame = window.convertToScreen(button.convert(button.bounds, to: nil))
            let origin = ScreenSpace.quartz(CGPoint(x: frame.minX, y: frame.maxY))
            let bounds = CGRect(origin: origin, size: frame.size)
            if bounds.contains(point) { return slot.pin.entry.item(frame: bounds) }
        }
        return nil
    }

    @objc private func pressed(_ sender: NSStatusBarButton) {
        guard let slot = slots.first(where: { $0.item.button === sender }),
              let menu = press(slot.pin.entry, event: NSApp.currentEvent) else { return }
        let bottom = sender.isFlipped ? sender.bounds.maxY : sender.bounds.minY
        sender.highlight(true)
        defer { sender.highlight(false) }
        menu.popUp(positioning: nil, at: NSPoint(x: sender.bounds.minX, y: bottom), in: sender)
    }

    func press(_ entry: CustomItem, event: NSEvent?) -> NSMenu? {
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            return menu(for: entry)
        }
        onOpen?(entry)
        return nil
    }
}
