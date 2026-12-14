import SwiftUI
import DeckCore

/// First column: the views of the session list (All, Busy, Idle, one per host, Saved) with counts.
/// Counts come from a `SessionList` built with `unfiltered:`, so the search does not change them.
struct SidebarView: View {
    let sections: [HostSection]
    let counts: SessionList.Counts
    @Binding var view: SessionList.View

    private var selection: Binding<SessionList.View?> {
        Binding(get: { view }, set: { if let new = $0 { view = new } })   // a click on empty space must not clear the view
    }

    var body: some View {
        List(selection: selection) {
            row("All sessions", "square.stack", counts.all).tag(SessionList.View.all)
            row("Busy", "bolt.fill", counts.busy).tag(SessionList.View.busy)
            row("Idle", "moon.zzz", counts.idle).tag(SessionList.View.idle)
            Section("Hosts") {
                ForEach(sections) { section in
                    HostRow(section: section, count: counts.hosts[section.host] ?? 0)
                        .tag(SessionList.View.host(section.host))
                }
            }
            row("Saved sessions", "clock.arrow.circlepath", counts.saved).tag(SessionList.View.saved)
        }
        .listStyle(.sidebar)
    }

    private func row(_ title: String, _ symbol: String, _ count: Int) -> some View {
        HStack {
            Label(title, systemImage: symbol)
            Spacer()
            Text("\(count)").monospacedDigit().foregroundStyle(.secondary)
        }
    }
}

struct HostRow: View {
    let section: HostSection
    let count: Int

    var body: some View {
        HStack(spacing: 6) {
            HostStatusView(host: section.host, section: section)
            Spacer()
            if section.state.isOnline { Text("\(count)").monospacedDigit().foregroundStyle(.secondary) }
        }
        .help(HostStatus.text(section))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(HostStatus.label(section))
    }
}
