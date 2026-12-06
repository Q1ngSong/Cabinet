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

    init() {
        super.init(frame: .zero)
        isBordered = false; isBezeled = false; drawsBackground = false
        font = .systemFont(ofSize: 13, weight: .semibold); textColor = .labelColor
        focusRingType = .none; usesSingleLineMode = true
        isEditable = false; isSelectable = false; lineBreakMode = .byTruncatingTail
        delegate = self
        setContentHuggingPriority(.required, for: .horizontal)
    }
    required init?(coder: NSCoder) { nil }
    override var intrinsicContentSize: NSSize {
        NSSize(width: editing ? 180 : min(180, max(40, super.intrinsicContentSize.width)),
               height: super.intrinsicContentSize.height)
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
        invalidateIntrinsicContentSize()
        // selectText also focuses; a preceding makeFirstResponder ends and restarts the edit session.
        selectText(nil)
        return true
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
        let value = cancelled ? title : stringValue
        if let editor = currentEditor(), window?.firstResponder === editor { window?.makeFirstResponder(nil) }
        isEditable = false; isSelectable = false; cell?.isScrollable = false
        stringValue = value
        invalidateIntrinsicContentSize()
        if !cancelled, value != title { onRename(value) }
    }
}
