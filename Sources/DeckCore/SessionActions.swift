import Foundation

public enum SessionAction: Hashable, Sendable { case attach, openInEditor, rename, hide, unhide, kill }

/// Enable rules for the actions of one live session; shared by the action bar, the context menu and the Session menu.
public enum SessionActions {
    /// Hide is offered for a visible session, Unhide for a hidden one; both work offline.
    public static func available(online: Bool, path: String, hasEditor: Bool, killing: Bool, hidden: Bool) -> Set<SessionAction> {
        var set: Set<SessionAction> = [hidden ? .unhide : .hide]
        if online { set.formUnion([.attach, .rename]) }
        if online && !path.isEmpty && hasEditor { set.insert(.openInEditor) }
        if online && !killing { set.insert(.kill) }
        return set
    }
}
