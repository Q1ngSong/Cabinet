import AppKit
import SwiftUI

/// Keep one native label mounted while editing so SwiftUI layout cannot replace its field editor.
struct MenuBarRowTitle: NSViewRepresentable {
    let title: String
    let enabled: Bool
    let rename: (String) -> Void

    func makeNSView(context: Context) -> RowNameTextField { RowNameTextField() }
    func updateNSView(_ field: RowNameTextField, context: Context) {
        field.onRename = rename
        field.update(title: title, enabled: enabled)
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: RowNameTextField, context: Context) -> CGSize? {
        nsView.intrinsicContentSize
    }
}

@MainActor final class RowNameTextField: NSTextField, NSTextFieldDelegate {
    var onRename: (String) -> Void = { _ in }
    private var title = ""
    private var canEdit = true
    private var editing = false
    private var outsideClickMonitor: Any?

    init() {
        super.init(frame: .zero)
        isBordered = false; isBezeled = false; drawsBackground = false
        font = .systemFont(ofSize: 13, weight: .semibold); textColor = .labelColor
        bezelStyle = .roundedBezel; backgroundColor = .textBackgroundColor
        focusRingType = .none; usesSingleLineMode = true
        isEditable = false; isSelectable = false; lineBreakMode = .byTruncatingTail
        delegate = self
        setContentHuggingPriority(.required, for: .horizontal)
    }
    required init?(coder: NSCoder) { nil }
    deinit { if let outsideClickMonitor { NSEvent.removeMonitor(outsideClickMonitor) } }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil { finish(cancelled: false) }
        super.viewWillMove(toWindow: newWindow)
    }
    override var intrinsicContentSize: NSSize {
        NSSize(width: editing ? 180 : min(180, max(40, super.intrinsicContentSize.width)),
               height: editing ? max(24, super.intrinsicContentSize.height) : super.intrinsicContentSize.height)
    }

    func update(title: String, enabled: Bool) {
        canEdit = enabled
        if editing && !enabled { finish(cancelled: false) }
        self.title = title
        if !editing { stringValue = title }
        toolTip = L10n.text("rows.settings.renameHint")
        setAccessibilityCustomActions([NSAccessibilityCustomAction(name: L10n.text("rows.settings.rename")) { [weak self] in
            self?.beginEditing() ?? false
        }])
        invalidateIntrinsicContentSize()
    }

    override func mouseDown(with event: NSEvent) {
        if editing { super.mouseDown(with: event) }
        else if event.clickCount == 2 { _ = beginEditing() }
    }

    @discardableResult func beginEditing() -> Bool {
        guard canEdit, !editing, window != nil else { return false }
        editing = true; isEditable = true; isSelectable = true; cell?.isScrollable = true
        isBezeled = true; drawsBackground = true; focusRingType = .exterior
        invalidateIntrinsicContentSize()
        // selectText also focuses; a preceding makeFirstResponder ends and restarts the edit session.
        selectText(nil)
        outsideClickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            self?.confirmIfClickedOutside(event)
            return event
        }
        return true
    }

    func confirmIfClickedOutside(_ event: NSEvent) {
        // Ignore input-method candidate panels; choosing a candidate must keep editing active.
        guard editing, let window, event.window === window,
              !bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        finish(cancelled: false)
    }

    func controlTextDidEndEditing(_ notification: Notification) { finish(cancelled: false) }
    func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
        if command == #selector(NSResponder.cancelOperation(_:)) { finish(cancelled: true); return true }
        if command == #selector(NSResponder.insertNewline(_:)) { finish(cancelled: false); return true }
        return false
    }
    private func finish(cancelled: Bool) {
        guard editing else { return }
        editing = false
        if let outsideClickMonitor { NSEvent.removeMonitor(outsideClickMonitor) }
        outsideClickMonitor = nil
        let value = cancelled ? title : stringValue
        if let editor = currentEditor(), window?.firstResponder === editor { window?.makeFirstResponder(nil) }
        isEditable = false; isSelectable = false; cell?.isScrollable = false
        isBezeled = false; drawsBackground = false; focusRingType = .none
        stringValue = value
        invalidateIntrinsicContentSize()
        if !cancelled, value != title { onRename(value) }
    }
}
