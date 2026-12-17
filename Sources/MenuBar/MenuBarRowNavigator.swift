import Foundation
import Observation

/// Row inputs update one target immediately; native work skips superseded selections.
/// Apply is an ordering boundary. Show all invalidates earlier work without waiting for it.
@MainActor @Observable
final class MenuBarRowNavigator {
    enum Action { case cycle(Int), select(Int), jump(Int), showAll }
    private let service: any MenuBarService
    var didChange: () async -> Void
    private(set) var targetRow: Int?
    var selectedRow: Int { targetRow ?? (service.visibilityIsSuspended ? -1 : service.currentRow) }
    @ObservationIgnored private var selection: Selection?
    @ObservationIgnored private var tail: Task<Bool, Never>?
    @ObservationIgnored private var generation: UInt64 = 0
    @ObservationIgnored private var stopped = false

    private final class Selection {
        var row: Int
        var allowingHidden = false
        let configuration: MenuBarRows
        var acceptsInput = true
        var task: Task<Bool, Never>?
        init(row: Int, configuration: MenuBarRows) { self.row = row; self.configuration = configuration }
    }

    init(service: any MenuBarService, didChange: @escaping () async -> Void = {}) {
        self.service = service; self.didChange = didChange
    }

    /// A burst shares one task/result; relative input advances the preview, not a delayed system row.
    @discardableResult func submit(_ action: Action) -> Task<Bool, Never> {
        guard !stopped else { return Task { false } }
        let row: Int
        var allowingHidden = false
        switch action {
        case .cycle(let step):
            let rows = service.rowConfiguration.visibleRows
            let current = targetRow.flatMap { $0 >= 0 ? $0 : nil } ?? service.currentRow
            let position = rows.firstIndex(of: current)
                ?? (step < 0 ? rows.firstIndex { $0 > current } ?? 0
                    : rows.lastIndex { $0 < current } ?? rows.count - 1)
            row = rows[(position + step % rows.count + rows.count) % rows.count]
        case .select(let chosen):
            guard service.rowConfiguration.isVisible(chosen) else { return Task { false } }
            row = chosen
        case .jump(let chosen):
            guard service.rowConfiguration.rows.indices.contains(chosen) else { return Task { false } }
            row = chosen; allowingHidden = true
        case .showAll:
            selection = nil; targetRow = -1
            return enqueue(interrupts: true) { [self] in
                let request = generation
                let success = await service.resetLayout()
                if generation == request, selection == nil { targetRow = nil }
                return success
            }
        }
        targetRow = row
        if let selection, selection.acceptsInput,
           selection.configuration == service.rowConfiguration, let task = selection.task {
            selection.row = row
            selection.allowingHidden = allowingHidden
            return task
        }
        let next = Selection(row: row, configuration: service.rowConfiguration)
        next.allowingHidden = allowingHidden
        selection = next
        let request = generation
        let task = enqueue { [self] in await applyLatest(next, generation: request) }
        next.task = task
        return task
    }

    /// Resolve the saved row after earlier selections, while keeping the draft's identity mapping.
    /// A membership-only edit leaves the current selection to the service.
    func configureRows(_ configuration: MenuBarRows, replacing baseline: MenuBarRows,
                       selecting row: ((Int) -> Int)? = nil) -> Task<Bool, Never> {
        selection?.acceptsInput = false
        return enqueue { [service] in
            guard service.rowConfiguration == baseline else { return false }
            return await service.configureRows(configuration, selecting: row?(service.currentRow))
        }
    }

    private func applyLatest(_ pending: Selection, generation request: UInt64) async -> Bool {
        defer {
            if selection === pending { selection = nil; targetRow = nil }
        }
        while !stopped, generation == request, !Task.isCancelled {
            // Visibility can change without moving a row. A different row layout cannot reuse its indices.
            guard pending.configuration.rows == service.rowConfiguration.rows,
                  pending.configuration.names == service.rowConfiguration.names,
                  pending.configuration.ids == service.rowConfiguration.ids,
                  pending.allowingHidden || service.rowConfiguration.isVisible(pending.row) else { return false }
            let row = pending.row
            let allowingHidden = pending.allowingHidden
            let success = await service.switchRow(to: row, allowingHidden: allowingHidden)
            guard !stopped, generation == request, !Task.isCancelled else { return false }
            if pending.row == row, pending.allowingHidden == allowingHidden { return success }
        }
        return false
    }

    private func enqueue(interrupts: Bool = false,
                         operation: @escaping @MainActor () async -> Bool) -> Task<Bool, Never> {
        if interrupts { generation &+= 1 }
        let request = generation
        let preceding = interrupts ? nil : tail
        let task = Task { [weak self] in
            _ = await preceding?.value
            guard let self, !stopped, generation == request, !Task.isCancelled else { return false }
            let success = await operation()
            guard !stopped, !Task.isCancelled else { return false }
            if generation == request { await didChange() }
            return success
        }
        tail = task
        return task
    }

    func stop() {
        stopped = true; generation &+= 1; tail?.cancel(); tail = nil
        selection = nil; targetRow = nil
    }
}
