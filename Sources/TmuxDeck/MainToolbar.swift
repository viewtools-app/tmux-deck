import SwiftUI
import DeckCore

/// Main window toolbar buttons: Tmux Config, Refresh, Lock / Show Hidden.
struct MainToolbarButtons: View {
    @EnvironmentObject var monitor: HostMonitor
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var gate: LockGate
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button { openWindow(id: "tmux-config") } label: { Label("Tmux Config", systemImage: "slider.horizontal.3") }
            .labelStyle(.titleAndIcon)
            .help("Tmux Config (⌘⇧,)")
        Button { monitor.refreshNow() } label: { Label("Refresh", systemImage: "arrow.clockwise") }
            .labelStyle(.titleAndIcon)
            .help("Refresh (⌘R)")
        if gate.unlocked {
            Button { gate.lock() } label: { Label("Lock Hidden Sessions", systemImage: "lock.open") }
                .labelStyle(.titleAndIcon)
                .help("Lock hidden sessions")
        } else {
            if model.unlockFailed { Text("Not unlocked").font(.callout).foregroundStyle(.secondary) }
            Button { Task { await model.tryUnlock() } } label: { Label("Show Hidden Sessions", systemImage: "lock") }
                .labelStyle(.titleAndIcon)
                .help("Show hidden sessions (Touch ID)")
        }
    }
}
