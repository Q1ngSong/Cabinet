import Foundation
import Observation

/// Row inputs update one target immediately; native work skips superseded selections.
/// Apply is an ordering boundary. Show all invalidates earlier work without waiting for it.
@MainActor @Observable
final class MenuBarRowNavigator {
    enum Action { case cycle(Int), select(Int), showAll }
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
            return task
        }
        let next = Selection(row: row, configuration: service.rowConfiguration)
        selection = next
        let request = generation
        let task = enqueue { [self] in await applyLatest(next, generation: request) }
        next.task = task
        return task
    }

    /// Resolve the saved row after earlier selections, while keeping the draft's identity mapping.
    func configureRows(_ configuration: MenuBarRows, replacing baseline: MenuBarRows,
                       selecting row: @escaping (Int) -> Int) -> Task<Bool, Never> {
        selection?.acceptsInput = false
        return enqueue { [service] in
            guard service.rowConfiguration == baseline else { return false }
            return await service.configureRows(configuration, selecting: row(service.currentRow))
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
                  service.rowConfiguration.isVisible(pending.row) else { return false }
            let row = pending.row
            let success = await service.switchRow(to: row)
            guard !stopped, generation == request, !Task.isCancelled else { return false }
            if pending.row == row { return success }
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
