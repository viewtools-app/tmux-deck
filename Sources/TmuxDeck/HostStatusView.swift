import SwiftUI
import DeckCore

/// Shared host identity and status. A missing section means the host has not been polled.
struct HostStatusView: View {
    let host: String
    let section: HostSection?

    var body: some View {
        HStack(spacing: 6) {
            Group {
                if let section {
                    Circle().fill(color(for: section))
                } else {
                    Circle().strokeBorder(.secondary, lineWidth: 1)
                }
            }
            .frame(width: 7, height: 7)
            VStack(alignment: .leading, spacing: 1) {
                Text(LocalHost.displayName(host)).lineLimit(1)
                if let section, !section.state.isOnline {
                    Text(HostStatus.text(section)).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func color(for section: HostSection) -> Color {
        switch section.state {
        case .online: .green
        case .loading: .gray
        case .noTmux: .orange
        case .offline: .red
        }
    }
}
