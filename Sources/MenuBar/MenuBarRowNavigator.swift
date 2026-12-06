import Foundation

/// All tray, status-item and shortcut actions share one queue and resolve relative rows at execution time.
@MainActor
final class MenuBarRowNavigator {
    enum Action { case cycle(Int), select(Int), showAll }
    private let service: any MenuBarService
    private let didChange: () async -> Void
    private var tail: Task<Void, Never>?
    private var stopped = false

    init(service: any MenuBarService, didChange: @escaping () async -> Void = {}) {
        self.service = service; self.didChange = didChange
    }

    @discardableResult func submit(_ action: Action) -> Task<Void, Never> {
        let preceding = tail
        let task = Task { [weak self] in
            await preceding?.value
            guard let self, !stopped, !Task.isCancelled else { return }
            switch action {
            case .cycle(let step):
                let count = service.rowConfiguration.rows.count
                let row = (service.currentRow + step % count + count) % count
                _ = await service.switchRow(to: row)
            case .select(let row):
                guard service.rowConfiguration.rows.indices.contains(row) else { return }
                _ = await service.switchRow(to: row)
            case .showAll: _ = await service.resetLayout()
            }
            guard !stopped, !Task.isCancelled else { return }
            await didChange()
        }
        tail = task
        return task
    }

    func stop() { stopped = true; tail?.cancel(); tail = nil }
}
