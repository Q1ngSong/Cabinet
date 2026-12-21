import SwiftUI
import UniformTypeIdentifiers

/// Only these two examples can cross a drop target. Finder URLs and the user's catalog stay out of practice.
struct TutorialShortcuts: Equatable {
    enum Item: String, CaseIterable, Codable, Transferable {
        case calculator, shared

        static var transferRepresentation: some TransferRepresentation {
            CodableRepresentation(contentType: UTType(exportedAs: "app.local.cabinet.tutorial-icon"))
        }

        var name: String { L10n.text(self == .calculator ? "tutorial.calculator" : "tutorial.shared") }
    }

    private(set) var editing: Item?
    private(set) var saved = Set<Item>()
    private(set) var pending = Set<Item>()
    private(set) var inWork = Set<Item>()
    private(set) var opened: Item?
    var showingWork = true {
        didSet { if oldValue != showingWork { dismissWindow() } }
    }

    var hasAction: Bool { editing != nil || !pending.isEmpty }
    var available: [Item] { Item.allCases.filter { !saved.contains($0) } }
    var permanent: [Item] { Item.allCases.filter { saved.contains($0) && !inWork.contains($0) } }
    var work: [Item] { Item.allCases.filter { inWork.contains($0) || pending.contains($0) } }
    var visible: [Item] { Item.allCases.filter { saved.contains($0) && (showingWork || !inWork.contains($0)) } }

    var hint: String {
        if let opened { return opened == .calculator ? "tutorial.calculatorOpen" : "tutorial.sharedOpen" }
        if editing != nil { return "tutorial.customSave" }
        if !pending.isEmpty { return "tutorial.customApply" }
        if !inWork.isEmpty { return "tutorial.customSwitch" }
        return saved.isEmpty ? "tutorial.customStart" : "tutorial.customMove"
    }

    mutating func preview(_ item: Item) {
        guard !hasAction, visible.contains(item) else { return }
        opened = item
    }

    mutating func dismissWindow() { opened = nil }

    @discardableResult mutating func edit(_ item: Item) -> Bool {
        guard editing == nil, !saved.contains(item) else { return false }
        editing = item
        return true
    }

    mutating func finish(save: Bool) {
        if save, let editing { saved.insert(editing) }
        editing = nil
    }

    @discardableResult mutating func move(_ item: Item) -> Bool {
        guard editing == nil, permanent.contains(item) else { return false }
        return pending.insert(item).inserted
    }

    mutating func apply() {
        guard editing == nil, !pending.isEmpty else { return }
        inWork.formUnion(pending)
        pending.removeAll()
        showingWork = true
    }
}

struct TutorialShortcutsView: View {
    @Binding var lesson: TutorialShortcuts
    let compact: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ViewState private var targetingCustom = false
    @ViewState private var targetingWork = false

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 8 : 14) {
            VStack(spacing: 0) {
                preview
                VStack(spacing: compact ? 5 : 12) {
                    strip("tutorial.finder") {
                        ForEach(TutorialShortcuts.Item.allCases, id: \.self) { item in
                            example(item, fromFinder: true)
                                .disabled(lesson.saved.contains(item) || lesson.editing != nil)
                        }
                    }
                    Divider()
                    custom
                    strip("rows.settings.permanent") {
                        ForEach(lesson.permanent, id: \.self) { item in
                            example(item, fromFinder: false)
                                .disabled(lesson.pending.contains(item) || lesson.editing != nil)
                        }
                    }
                    work
                }
                .padding(compact ? 12 : 20)
                .background(.background.opacity(0.94), in: RoundedRectangle(cornerRadius: 12))
                .padding(compact ? 10 : 18)
                .disabled(lesson.opened != nil)
                .accessibilityHidden(lesson.opened != nil)
                .overlay { windowPreview }
                .animation(reduceMotion ? nil : .spring(duration: 0.36, bounce: 0.12), value: lesson.opened)
            }
            .background { SettingsPreviewBackdrop(animates: false) }
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.primary.opacity(0.08)))
            HStack(alignment: .firstTextBaseline) {
                Text(L10n.text(lesson.hint)).fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button(L10n.text("tutorial.tryAgain")) { lesson = TutorialShortcuts() }
                    .buttonStyle(.link).fixedSize()
            }
            Text(L10n.text("tutorial.preview")).font(.caption).foregroundStyle(.secondary)
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: lesson)
    }

    @ViewBuilder private var windowPreview: some View {
        if lesson.opened != nil {
            Color.black.opacity(0.28)
                .onTapGesture { lesson.dismissWindow() }
                .transition(.opacity)
        }
        if let item = lesson.opened {
            TutorialExampleWindow(item: item) { lesson.dismissWindow() }
                .shadow(color: .black.opacity(0.32), radius: 14, y: 6)
                .scaleEffect(compact ? 0.79 : 1)
                .frame(height: compact ? 212 : 268)
                .id(item)
                .transition(reduceMotion ? .identity :
                    .scale(scale: 0.55, anchor: .topTrailing).combined(with: .opacity))
        }
    }

    private var preview: some View {
        HStack(spacing: 12) {
            Text(L10n.text("tutorial.menuBar")).font(.callout.weight(.semibold))
            Picker(L10n.text("tutorial.menuBar"), selection: $lesson.showingWork) {
                Text(L10n.text("tutorial.work")).tag(true)
                Text(L10n.text("tutorial.social")).tag(false)
            }
            .pickerStyle(.segmented).labelsHidden().frame(width: 156)
            Spacer()
            ForEach(lesson.visible, id: \.self) { item in
                Button { lesson.preview(item) } label: {
                    icon(item).frame(width: 29, height: 29).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .background(.primary.opacity(lesson.opened == item ? 0.12 : 0), in: RoundedRectangle(cornerRadius: 7))
                .accessibilityLabel(L10n.text("tutorial.previewShortcut", item.name))
                .help(item.name)
                .disabled(lesson.hasAction)
            }
            Image(nsImage: AppIdentity.brandImage).resizable().scaledToFit().frame(width: 17, height: 17)
            Image(systemName: "wifi")
            Text("09:41").monospacedDigit()
        }
        .padding(.horizontal, 14).frame(height: 42)
        .background(.background.opacity(0.91))
    }

    private var custom: some View {
        strip("rows.settings.customInventory") {
            if let editing = lesson.editing {
                chip(editing)
                Spacer()
                Button(L10n.text("workspaces.cancel")) { lesson.finish(save: false) }
                Button(L10n.text("rows.settings.customDone")) { lesson.finish(save: true) }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            } else if !lesson.available.isEmpty {
                Menu {
                    ForEach(lesson.available, id: \.self) { item in
                        Button(item.name) { lesson.edit(item) }
                    }
                } label: {
                    Label(L10n.text("rows.settings.customDrop"), systemImage: "plus.circle")
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel(L10n.text("rows.settings.customAdd"))
            } else {
                ForEach(TutorialShortcuts.Item.allCases, id: \.self) { item in
                    Label(item.name, systemImage: "checkmark.circle").foregroundStyle(.secondary)
                }
            }
        }
        .background(target(targetingCustom))
        .dropDestination(for: TutorialShortcuts.Item.self) { items, _ in
            items.count == 1 && lesson.edit(items[0])
        } isTargeted: { targetingCustom = $0 }
    }

    private var work: some View {
        strip("tutorial.work") {
            ForEach(lesson.work, id: \.self) { item in chip(item) }
            Spacer()
            Button(L10n.text("rows.settings.apply")) { lesson.apply() }
                .buttonStyle(.borderedProminent).disabled(lesson.pending.isEmpty || lesson.editing != nil)
                .keyboardShortcut(lesson.editing == nil && !lesson.pending.isEmpty ? .defaultAction : nil)
        }
        .background(target(targetingWork))
        .dropDestination(for: TutorialShortcuts.Item.self) { items, _ in
            items.count == 1 && lesson.move(items[0])
        } isTargeted: { targetingWork = $0 }
    }

    private func strip<Content: View>(_ key: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 10) {
            Text(L10n.text(key)).font(.callout.weight(.medium)).frame(width: 104, alignment: .leading)
            content()
        }
        .padding(.horizontal, 12).frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: compact ? 40 : 52).contentShape(Rectangle())
    }

    private func target(_ active: Bool) -> some View {
        RoundedRectangle(cornerRadius: 9)
            .fill(active ? Color.accentColor.opacity(0.13) : Color.primary.opacity(0.045))
            .strokeBorder(Color.accentColor.opacity(active ? 1 : 0), lineWidth: 1.5)
    }

    private func example(_ item: TutorialShortcuts.Item, fromFinder: Bool) -> some View {
        Button {
            if fromFinder { lesson.edit(item) } else { lesson.move(item) }
        } label: {
            chip(item)
        }
        .draggable(item) { icon(item) }
        .accessibilityHint(L10n.text(fromFinder ? "tutorial.customStart" : "tutorial.customMove"))
    }

    private func chip(_ item: TutorialShortcuts.Item) -> some View {
        HStack(spacing: 6) { icon(item); Text(item.name).lineLimit(1) }.fixedSize()
    }

    @ViewBuilder private func icon(_ item: TutorialShortcuts.Item) -> some View {
        switch item {
        case .calculator:
            Image(nsImage: NSWorkspace.shared.icon(forFile: "/System/Applications/Calculator.app"))
                .resizable().frame(width: 23, height: 23)
        case .shared:
            CustomItemMark(style: CustomItemIcon(), size: 21)
        }
    }
}
