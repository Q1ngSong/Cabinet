import Foundation

/// Tracks row identity and original position, including empty rows and identical contents.
struct MenuBarRowOrder {
    private var origins: [Int?]
    private(set) var ids: [UUID]

    init(count: Int) {
        origins = (0..<count).map { $0 }
        ids = (0..<count).map { _ in UUID() }
    }

    var isReordered: Bool { origins.enumerated().contains { $0.element != $0.offset } }

    func index(for current: Int) -> Int {
        origins.firstIndex(of: current) ?? min(max(0, current), origins.count - 1)
    }

    mutating func resize(to count: Int) {
        origins = Array(origins.prefix(count)) + Array(repeating: nil, count: max(0, count - origins.count))
        ids = Array(ids.prefix(count)) + (0..<max(0, count - ids.count)).map { _ in UUID() }
    }

    mutating func remove(at row: Int) {
        origins.remove(at: row)
        ids.remove(at: row)
    }

    mutating func move(from source: Int, to destination: Int) -> Bool {
        guard source != destination, origins.indices.contains(source), origins.indices.contains(destination) else { return false }
        let moved = origins.remove(at: source)
        origins.insert(moved, at: destination)
        let id = ids.remove(at: source)
        ids.insert(id, at: destination)
        return true
    }
}
