import Foundation

/// The three SystemUIServer controls with verified independent interfaces. The assessment
/// backend never receives their host as a hiding target. Input-menu handling stays separate.
@MainActor
final class IndependentSystemItems {
    enum Kind: CaseIterable {
        case siri, vpn, timeMachine
        var title: String {
            switch self {
            case .siri: return "Siri"
            case .vpn: return "VPN"
            case .timeMachine: return L10n.text("rows.settings.timeMachineName")
            }
        }
    }
    private let backends: [Kind: any SystemItemVisibilityBackend]
    private var paused = Set<Kind>()
    private var failures: [Kind: String] = [:]
    private var generation = 0
    private(set) var hidden = Set<Kind>()
    var onChange: () -> Void = {}

    init(siri: (any SystemItemVisibilityBackend)?, vpn: (any SystemItemVisibilityBackend)?,
         timeMachine: (any SystemItemVisibilityBackend)?) {
        var values: [Kind: any SystemItemVisibilityBackend] = [:]
        values[.siri] = siri; values[.vpn] = vpn; values[.timeMachine] = timeMachine
        backends = values
    }

    nonisolated static func identify(_ item: MenuBarItem) -> Kind? {
        if SiriMenuBarItem.identifies(item) { return .siri }
        switch NativeMenuExtra.identify(item) {
        case .vpn: return .vpn
        case .timeMachine: return .timeMachine
        case nil: return nil
        }
    }

    var available: Set<Kind> { Set(backends.filter { $0.value.isAvailable }.map(\.key)) }
    var diagnostics: [String] { Kind.allCases.compactMap { kind in failures[kind].map { kind.title + ": " + $0 } } }
    var issue: String? {
        let names = Kind.allCases.filter { failures[$0] != nil }.map(\.title)
        return names.isEmpty ? nil : L10n.text("menuBar.native.systemItemFailed", names.joined(separator: ", "))
    }

    func resume() { paused = [] }

    /// False means this operation was invalidated, not that one item's interface failed.
    /// Failures and external changes are isolated to the affected item.
    func apply(_ desired: Set<Kind>, hiding: Bool) async -> Bool {
        let revision = generation
        for kind in Kind.allCases where desired.contains(kind) == hiding {
            if hiding && paused.contains(kind) { continue }
            await apply(kind, hidden: hiding)
            guard revision == generation, !Task.isCancelled else { return false }
        }
        return true
    }

    func restore() async -> Bool {
        guard await apply([], hiding: false) else { return false }
        paused = []
        return failures.isEmpty
    }

    func reset() {
        generation += 1
        for backend in backends.values { backend.reset() }
        hidden = []
    }

    private func apply(_ kind: Kind, hidden shouldHide: Bool) async {
        guard let backend = backends[kind] else {
            setFailure(shouldHide ? "The independent menu icon interface is unavailable." : nil, for: kind)
            return
        }
        let revision = generation
        let succeeded = await backend.apply(hidden: shouldHide)
        guard revision == generation, !Task.isCancelled else { return }
        if succeeded {
            if shouldHide { hidden.insert(kind) } else { hidden.remove(kind) }
            setFailure(nil, for: kind)
        } else {
            hidden.remove(kind)
            if backend.requiresExplicitResume { paused.insert(kind) }
            setFailure(backend.failureReason ?? "The menu icon did not confirm its visibility.", for: kind)
        }
    }

    private func setFailure(_ reason: String?, for kind: Kind) {
        guard failures[kind] != reason else { return }
        failures[kind] = reason
        onChange()
    }
}
