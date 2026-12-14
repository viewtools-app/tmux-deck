import Foundation

public enum DashboardSummary {
    /// Untouched for `after` seconds and every pane an idle shell or dead.
    public static func isStale(_ s: Session, now: Date, after: TimeInterval = 3 * 86_400) -> Bool {
        now.timeIntervalSince(s.activity) > after && s.panes.allSatisfy { $0.label.isShell || $0.dead }
    }
}
