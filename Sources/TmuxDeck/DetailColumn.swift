import SwiftUI
import DeckCore

/// The detail switch: live session, saved session, bulk or empty.
struct DetailColumn: View {
    let selected: (host: String, row: VisibleSession, online: Bool)?
    let selectedSaved: (host: String, snapshot: SessionSnapshot)?
    let selectionSet: Set<SidebarItem>
    let resolved: ResolvedSelection?
    /// Preview text of the selected session's panes only, so the detail does not observe the monitor.
    let previews: [String: String]

    var body: some View {
        if let s = selected {
            DetailView(host: s.host, session: s.row.session, hidden: s.row.hidden, online: s.online, previews: previews)
        } else if let s = selectedSaved {
            SavedDetailView(host: s.host, snapshot: s.snapshot)
        } else if selectionSet.count > 1, let r = resolved {
            BulkDetailView(resolved: r)
        } else {
            ContentUnavailableView("No Session Selected", systemImage: "sidebar.squares.right",
                                   description: Text("Select a session in the list to see its panes and actions."))
        }
    }
}
