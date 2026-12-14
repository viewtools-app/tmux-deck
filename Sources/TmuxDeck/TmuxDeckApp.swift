import SwiftUI
import DeckCore

@main
struct TmuxDeckApp: App {
    @StateObject private var model = AppModel()

    init() {
        // Text typed here goes to tmux and shells: no smart quotes, dashes, text replacement, double-space periods or auto-capitalization in any text view.
        for key in ["NSAutomaticQuoteSubstitutionEnabled", "NSAutomaticDashSubstitutionEnabled",
                    "NSAutomaticTextReplacementEnabled", "NSAutomaticPeriodSubstitutionEnabled",
                    "NSAutomaticCapitalizationEnabled"] {
            UserDefaults.standard.set(false, forKey: key)
        }
        #if DEBUG
        DebugSnapshot.scheduleIfRequested()
        #endif
    }

    var body: some Scene {
        Window("Tmux Deck", id: "main") {
            ContentView()
                .environmentObject(model)
                .environmentObject(model.monitor)
                .environmentObject(model.gate)
                .frame(minWidth: 1000, minHeight: 560)
                #if DEBUG
                .tint(DebugSnapshot.tint)
                .accentColor(DebugSnapshot.tint)
                #endif
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Session…") { model.showCreate = true }.keyboardShortcut("n")
            }
            SessionCommands(model: model)
            CommandGroup(after: .toolbar) {
                Button("Refresh") { model.monitor.refreshNow() }.keyboardShortcut("r")
                HiddenSessionsCommand(model: model)
            }
            CommandGroup(after: .appSettings) {
                OpenConfigButton()
            }
        }

        Window("Tmux Config", id: "tmux-config") {
            ConfigEditorView(monitor: model.monitor)
                .environmentObject(model)
        }
        .defaultSize(width: 1000, height: 640)

        Settings {
            SettingsView()
                .environmentObject(model)
                .environmentObject(model.monitor)
        }
    }
}

struct OpenConfigButton: View {
    @Environment(\.openWindow) var openWindow
    var body: some View {
        Button("Tmux Config…") { openWindow(id: "tmux-config") }.keyboardShortcut(",", modifiers: [.command, .shift])
    }
}

/// View menu item that mirrors the toolbar lock button.
struct HiddenSessionsCommand: View {
    let model: AppModel
    @ObservedObject var gate: LockGate

    init(model: AppModel) {
        self.model = model
        gate = model.gate
    }

    var body: some View {
        if gate.unlocked {
            Button("Lock Hidden Sessions") { gate.lock() }
        } else {
            Button("Show Hidden Sessions") { Task { await model.tryUnlock() } }
        }
    }
}
