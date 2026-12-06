import AppKit
import Observation
import SwiftUI

/// Keeps the exact point grabbed in a row under the pointer, including while the list scrolls.
@MainActor @Observable
final class MenuBarRowReordering {
    private struct Drag {
        let source: UUID
        let grab: CGPoint
        let rows: [[String]]
        let rowIDs: [UUID]
        var location: CGPoint
    }

    private var drag: Drag?
    private(set) var frames: [UUID: CGRect] = [:]
    var sourceID: UUID? { drag?.source }

    func recordFrame(_ frame: CGRect, for id: UUID) { frames[id] = frame }

    func update(source: UUID, start: CGPoint, location: CGPoint, rows: [[String]], rowIDs: [UUID]) {
        guard rowIDs.count == rows.count, rowIDs.contains(source), let frame = frames[source] else { return }
        if drag == nil {
            drag = Drag(source: source, grab: CGPoint(x: start.x - frame.minX, y: start.y - frame.minY),
                        rows: rows, rowIDs: rowIDs, location: location)
        } else if drag?.source == source, drag?.rows == rows, drag?.rowIDs == rowIDs {
            drag?.location = location
        } else {
            cancel()
        }
    }

    func destination(rowIDs: [UUID]) -> Int? {
        guard let drag, drag.rowIDs == rowIDs, let source = rowIDs.firstIndex(of: drag.source),
              let frame = frames[drag.source] else { return nil }
        let center = drag.location.y - drag.grab.y + frame.height / 2
        var target = source
        for index in rowIDs.indices where index != source {
            guard let other = frames[rowIDs[index]] else { continue }
            if index < source, center < other.midY { target = min(target, index) }
            if index > source, center > other.midY { target = max(target, index) }
        }
        return target
    }

    func offset(for id: UUID, rowIDs: [UUID], spacing: CGFloat) -> CGSize {
        guard let drag, drag.rowIDs == rowIDs, let frame = frames[drag.source] else { return .zero }
        if id == drag.source {
            return CGSize(width: drag.location.x - drag.grab.x - frame.minX,
                          height: drag.location.y - drag.grab.y - frame.minY)
        }
        guard let source = rowIDs.firstIndex(of: drag.source), let index = rowIDs.firstIndex(of: id),
              let target = destination(rowIDs: rowIDs) else { return .zero }
        if source < index, index <= target { return CGSize(width: 0, height: -frame.height - spacing) }
        if target <= index, index < source { return CGSize(width: 0, height: frame.height + spacing) }
        return .zero
    }

    func move(rows: [[String]], rowIDs: [UUID], viewport: CGRect?) -> (source: Int, destination: Int)? {
        guard let drag, drag.rows == rows, drag.rowIDs == rowIDs,
              let source = rowIDs.firstIndex(of: drag.source), let destination = destination(rowIDs: rowIDs),
              source != destination else { return nil }
        let bounds = rowIDs.compactMap { frames[$0] }.reduce(CGRect.null) { $0.union($1) }
        let visible = viewport.map { bounds.intersection($0) } ?? bounds
        guard visible.contains(drag.location) else { return nil }
        return (source, destination)
    }

    func cancel() { drag = nil }

    func retainFrames(for rowIDs: [UUID]) {
        frames = frames.filter { rowIDs.contains($0.key) }
    }
}

/// The existing header and icon strip move together; only the handle starts a row drag.
struct MenuBarReorderableRows<Content: View>: View {
    let rows: [[String]]
    let rowIDs: [UUID]
    let spacing: CGFloat
    let enabled: Bool
    var viewport: CGRect?
    let move: (Int, Int) -> Bool
    let content: (Int, MenuBarRowDragHandle) -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var gestureActive = false
    @ViewState private var state: MenuBarRowReordering
    @ViewState private var cancelledGesture = false
    @ViewState private var escapeMonitor: Any?
    @ViewState private var settlingID: UUID?

    init(rows: [[String]], rowIDs: [UUID], spacing: CGFloat, enabled: Bool, viewport: CGRect? = nil,
         state: MenuBarRowReordering? = nil, move: @escaping (Int, Int) -> Bool,
         @ViewBuilder content: @escaping (Int, MenuBarRowDragHandle) -> Content) {
        self.rows = rows
        self.rowIDs = rowIDs
        self.spacing = spacing
        self.enabled = enabled
        self.viewport = viewport
        self.move = move
        self.content = content
        _state = State(initialValue: state ?? MenuBarRowReordering())
    }

    private var settling: Animation? { reduceMotion ? nil : .spring(duration: 0.24, bounce: 0) }

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            ForEach(rowIDs, id: \.self) { id in
                if let row = rowIDs.firstIndex(of: id), rows.indices.contains(row) {
                    rowView(row, id: id)
                }
            }
        }
        .onChange(of: rowIDs) { _, ids in cancel(); state.retainFrames(for: ids) }
        .onChange(of: rows) { _, _ in cancel() }
        .onChange(of: enabled) { _, value in if !value { cancel() } }
        .onChange(of: state.sourceID) { _, source in
            if let escapeMonitor { NSEvent.removeMonitor(escapeMonitor); self.escapeMonitor = nil }
            if source != nil {
                escapeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                    guard event.keyCode == 53 else { return event }
                    cancel()
                    return nil
                }
            }
        }
        .onChange(of: gestureActive) { _, active in
            if !active {
                // Gesture cancellation resets GestureState without calling onEnded.
                Task { @MainActor in
                    await Task.yield()
                    if !gestureActive { cancel(); cancelledGesture = false }
                }
            }
        }
        .onExitCommand { cancel() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in cancel() }
        .onDisappear {
            state.cancel()
            if let escapeMonitor { NSEvent.removeMonitor(escapeMonitor); self.escapeMonitor = nil }
        }
    }

    private func rowView(_ row: Int, id: UUID) -> some View {
        let active = state.sourceID == id
        return ZStack(alignment: .topLeading) {
            content(row, MenuBarRowDragHandle(row: row, count: rows.count, enabled: enabled,
                move: { destination in withAnimation(settling) { _ = move(row, destination) } },
                gesture: AnyGesture(DragGesture(minimumDistance: 2, coordinateSpace: .global)
                    .updating($gestureActive) { _, active, transaction in
                        active = true
                        transaction.animation = nil
                    }
                    .onChanged { value in
                        guard enabled, !cancelledGesture else { return }
                        settlingID = nil
                        withTransaction(Transaction(animation: nil)) {
                            state.update(source: id, start: value.startLocation, location: value.location,
                                         rows: rows, rowIDs: rowIDs)
                        }
                    }
                    .onEnded { value in
                        guard enabled, !cancelledGesture, state.sourceID == id else { cancel(); return }
                        state.update(source: id, start: value.startLocation, location: value.location,
                                     rows: rows, rowIDs: rowIDs)
                        let target = state.move(rows: rows, rowIDs: rowIDs, viewport: viewport)
                        settlingID = id
                        withAnimation(settling) {
                            if let target { _ = move(target.source, target.destination) }
                            state.cancel()
                        } completion: {
                            if settlingID == id { settlingID = nil }
                        }
                    })))
                // Keep changing labels and controls in the same moving geometry as their row.
                .geometryGroup()
                .background {
                    RoundedRectangle(cornerRadius: 10).fill(.regularMaterial)
                        .padding(-6).opacity(active ? 1 : 0)
                        .shadow(color: .black.opacity(active ? 0.15 : 0), radius: 10, y: 4)
                }
                .offset(state.offset(for: id, rowIDs: rowIDs, spacing: spacing))
                .animation(active ? nil : settling, value: state.destination(rowIDs: rowIDs))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // Measure the stationary wrapper, not the offset content inside it.
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { state.recordFrame($0, for: id) }
        .zIndex(active || settlingID == id ? 1 : 0)
    }

    private func cancel() {
        guard state.sourceID != nil else { return }
        cancelledGesture = gestureActive
        withAnimation(settling) { state.cancel() }
    }
}

struct MenuBarRowDragHandle: View {
    let row: Int
    let count: Int
    let enabled: Bool
    let move: (Int) -> Void
    let gesture: AnyGesture<DragGesture.Value>

    var body: some View {
        Image(systemName: "line.3.horizontal")
            .font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
            .frame(width: 22, height: 22).contentShape(Rectangle())
            .gesture(gesture, including: enabled && count > 1 ? .all : .none)
            .help(L10n.text("rows.settings.reorderHelp"))
            .accessibilityLabel(L10n.text("rows.settings.reorder", String(row + 1)))
            .accessibilityActions {
                if row > 0 { Button(L10n.text("rows.settings.moveUp")) { move(row - 1) } }
                if row < count - 1 { Button(L10n.text("rows.settings.moveDown")) { move(row + 1) } }
            }
            .contextMenu {
                Button(L10n.text("rows.settings.moveUp")) { move(row - 1) }.disabled(row == 0)
                Button(L10n.text("rows.settings.moveDown")) { move(row + 1) }.disabled(row == count - 1)
            }
            .disabled(!enabled || count < 2)
    }
}
