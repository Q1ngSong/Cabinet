import Carbon
import SwiftUI
import WebKit

/// An offline illustration; the app's existing hotkey handler owns all input.
struct CabinetTutorialKeyboard: NSViewRepresentable {
    let shortcut: CabinetShortcut?
    let sequence: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    struct Key: Codable, Equatable {
        let id: String
        let label: String
        var small = ""
    }
    struct State: Codable, Equatable {
        let keys: [Key]
        let sequence: Int
        let reduceMotion: Bool
    }

    static func keys(for shortcut: CabinetShortcut?) -> [Key] {
        guard let shortcut else { return [] }
        let modifiers: [(Int, String, String, String)] = [
            (controlKey, "Control", "⌃", "control"), (optionKey, "Option", "⌥", "option"),
            (shiftKey, "Shift", "⇧", "shift"), (cmdKey, "Command", "⌘", "command")
        ]
        var keys = modifiers.filter { shortcut.modifiers & UInt32($0.0) != 0 }
            .map { Key(id: $0.1, label: $0.2, small: $0.3) }
        let codes = [kVK_ANSI_H: "H", kVK_ANSI_J: "J", kVK_ANSI_K: "K", kVK_ANSI_L: "L",
                     kVK_ANSI_Semicolon: "Semicolon", kVK_ANSI_Quote: "Quote", kVK_Return: "Return",
                     kVK_ANSI_N: "N", kVK_ANSI_M: "M", kVK_ANSI_Comma: "Comma", kVK_ANSI_Period: "Period",
                     kVK_ANSI_Slash: "Slash", kVK_Space: "Space", kVK_LeftArrow: "ArrowLeft",
                     kVK_RightArrow: "ArrowRight", kVK_UpArrow: "ArrowUp", kVK_DownArrow: "ArrowDown",
                     kVK_ANSI_1: "Digit1", kVK_ANSI_2: "Digit2", kVK_ANSI_3: "Digit3",
                     kVK_ANSI_4: "Digit4", kVK_ANSI_5: "Digit5", kVK_ANSI_6: "Digit6",
                     kVK_ANSI_7: "Digit7", kVK_ANSI_8: "Digit8", kVK_ANSI_9: "Digit9"]
        keys.append(Key(id: codes[Int(shortcut.keyCode)] ?? "Target",
                        label: shortcut.keyCode == kVK_Space ? L10n.text("shortcuts.space") : shortcut.key))
        return keys
    }

    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let web = WKWebView(frame: .zero, configuration: configuration)
        web.setValue(false, forKey: "drawsBackground")
        web.navigationDelegate = context.coordinator
        web.setAccessibilityElement(false)
        if let url = Bundle.module.url(forResource: "tutorial-keyboard", withExtension: "html", subdirectory: "Help") {
            web.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }
        return web
    }
    func updateNSView(_ web: WKWebView, context: Context) {
        context.coordinator.update(State(keys: Self.keys(for: shortcut), sequence: sequence, reduceMotion: reduceMotion), in: web)
    }

    @MainActor final class Coordinator: NSObject, WKNavigationDelegate {
        private var ready = false
        private var state: State?
        func update(_ state: State, in web: WKWebView) {
            guard self.state != state else { return }
            self.state = state
            if ready { render(in: web) }
        }
        func webView(_ web: WKWebView, didFinish navigation: WKNavigation!) {
            ready = true; render(in: web)
        }
        private func render(in web: WKWebView) {
            guard let state, let data = try? JSONEncoder().encode(state),
                  let object = try? JSONSerialization.jsonObject(with: data) else { return }
            web.callAsyncJavaScript("window.updateKeyboard(state)", arguments: ["state": object], in: nil, in: .page)
        }
    }
}
