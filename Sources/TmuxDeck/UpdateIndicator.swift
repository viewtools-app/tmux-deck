import AppKit
import SwiftUI
import DeckCore

/// Quiet strip at the bottom of the main window: new version, Copy the brew command, release page, dismiss.
struct UpdateIndicator: View {
    @EnvironmentObject var model: AppModel
    let release: ReleaseInfo
    @State private var copied = false

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "arrow.down.circle").foregroundStyle(.secondary).accessibilityHidden(true)
            Text("Version \(UpdateCheck.displayVersion(release.tagName)) is available").font(.callout)
            Spacer()
            Button(copied ? "Copied" : "Copy brew upgrade") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(UpdateCheck.installCommand, forType: .string)
                copied = true
                Task {
                    try? await Task.sleep(nanoseconds: 2_000_000_000)
                    copied = false
                }
            }
            .help("Copy \"\(UpdateCheck.installCommand)\" to the clipboard")
            if let url = UpdateCheck.safeReleaseURL(release.htmlURL) {
                Button("Release Page") { NSWorkspace.shared.open(url) }
            }
            Button { model.dismissUpdate() } label: { Label("Dismiss", systemImage: "xmark") }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .help("Hide until the next version")
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Update available: version \(UpdateCheck.displayVersion(release.tagName))")
        .controlSize(.small)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }
}
