import SwiftUI
import DeckCore

/// Detail pane for 2+ selected rows on one host; actions follow `BulkAvailability`.
struct BulkDetailView: View {
    @EnvironmentObject var model: AppModel
    let resolved: ResolvedSelection

    var host: String { resolved.host }
    var live: [VisibleSession] { resolved.live }
    var saved: [String] { resolved.saved }
    var items: [BulkItem] { resolved.items }

    var body: some View {
        let enabled = resolved.enabled(model: model)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(items.count) sessions selected").font(.title2.bold())
                    Text(LocalHost.displayName(host)).foregroundStyle(.secondary)
                }
                HStack {
                    if enabled.contains(.restore) {
                        Button { Task { await model.restore(host: host, names: saved) } } label: {
                            Label("Restore", systemImage: "clock.arrow.circlepath")
                        }
                        .buttonStyle(.borderedProminent)
                        .help("Rebuild windows and panes with empty shells")
                    }
                    if BulkAvailability.showsUnhide(items: items) {
                        Button { model.setHidden(false, host: host, sessions: live.map(\.session.name)) } label: {
                            Label("Unhide", systemImage: "lock.open")
                        }
                        .disabled(!enabled.contains(.unhide))
                    } else {
                        Button { model.setHidden(true, host: host, sessions: live.map(\.session.name)) } label: {
                            Label("Hide", systemImage: "lock")
                        }
                        .disabled(!enabled.contains(.hide))
                    }
                    Button(role: .destructive) {
                        model.killTargets = live.map { SessionTarget(host: host, session: $0.session) }
                    } label: {
                        Label("Kill", systemImage: "xmark.circle")
                    }
                    .disabled(!enabled.contains(.kill))
                    Button(role: .destructive) { model.requestForget(host: host, names: saved) } label: {
                        Label("Forget", systemImage: "trash")
                    }
                    .disabled(!enabled.contains(.forget))
                    Spacer()
                }
                if enabled.isEmpty {
                    Label("Live and saved sessions can't be acted on together.", systemImage: "info.circle")
                        .foregroundStyle(.secondary)
                }
                GroupBox {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(live) { row in
                            Text(row.session.name).italic(row.hidden).lineLimit(1).textSelection(.enabled)
                        }
                        ForEach(saved, id: \.self) { name in
                            Text(name + " (saved)").foregroundStyle(.secondary).lineLimit(1).textSelection(.enabled)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding()
        }
    }
}
