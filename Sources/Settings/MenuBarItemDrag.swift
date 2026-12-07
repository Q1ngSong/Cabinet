import AppKit
import CoreTransferable
import Foundation
import SwiftUI
import UniformTypeIdentifiers

/// Carry the source row with the drag; cancellation leaves no pending move in the editor.
struct MenuBarItemDrag: Codable, Transferable {
    let key: String
    var sourceRow: UUID? = nil
    static let contentType = UTType(exportedAs: "app.local.cabinet.row-item", conformingTo: .data)

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: contentType)
            .visibility(.ownProcess)
    }
}

/// Internal drops can consume the source directly instead of awaiting pasteboard decoding.
@MainActor final class MenuBarItemDragSession {
    private(set) var item: MenuBarItemDrag?

    func begin(_ item: MenuBarItemDrag) -> NSItemProvider {
        self.item = item
        let provider = NSItemProvider()
        provider.register(item)
        return provider
    }
    func cancel() { item = nil }
    func finish(_ move: (MenuBarItemDrag) -> Bool) -> Bool {
        guard let item else { return false }
        cancel()
        return move(item)
    }
}

/// AppKit owns the drag image; a SwiftUI transaction cannot disable its settling animation.
struct MenuBarItemDropTarget: NSViewRepresentable {
    let session: MenuBarItemDragSession
    let enabled: Bool
    var viewport: CGRect? = nil
    let move: (MenuBarItemDrag) -> Bool

    func makeNSView(context: Context) -> MenuBarItemDropView { MenuBarItemDropView() }
    func updateNSView(_ view: MenuBarItemDropView, context: Context) {
        view.session = session; view.enabled = enabled; view.viewport = viewport; view.move = move
    }
}

@MainActor final class MenuBarItemDropView: NSView {
    var session: MenuBarItemDragSession?
    var enabled = true
    var viewport: CGRect?
    var move: (MenuBarItemDrag) -> Bool = { _ in false }
    private static let pasteboardType = NSPasteboard.PasteboardType(MenuBarItemDrag.contentType.identifier)

    init() {
        super.init(frame: .zero)
        registerForDraggedTypes([Self.pasteboardType])
        setAccessibilityElement(false)
    }
    required init?(coder: NSCoder) { nil }

    // The transparent target must never intercept ordinary clicks or the start of a drag.
    override func hitTest(_ point: NSPoint) -> NSView? {
        enabled && session?.item != nil && containsDropLocation(superview?.convert(point, to: nil) ?? point)
            ? super.hitTest(point) : nil
    }

    private func containsDropLocation(_ windowPoint: NSPoint) -> Bool {
        guard let viewport else { return true }
        guard let content = window?.contentView else { return false }
        var point = content.convert(windowPoint, from: nil)
        if !content.isFlipped { point.y = content.bounds.maxY - point.y }
        return viewport.contains(point)
    }

    private func operation(_ sender: any NSDraggingInfo) -> NSDragOperation {
        guard enabled, containsDropLocation(sender.draggingLocation), let item = session?.item,
              sender.draggingPasteboard.availableType(from: [Self.pasteboardType]) != nil else { return [] }
        let operation: NSDragOperation = item.sourceRow == nil ? .copy : .move
        return sender.draggingSourceOperationMask.contains(operation) ? operation : []
    }
    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation { operation(sender) }
    override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation { operation(sender) }
    override func prepareForDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        guard !operation(sender).isEmpty else { return false }
        // AppKit reads this before performDragOperation, so the old preview vanishes on release.
        sender.animatesToDestination = false
        return true
    }
    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        guard !operation(sender).isEmpty, let session else { return false }
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        return withTransaction(transaction) { session.finish(move) }
    }
}
