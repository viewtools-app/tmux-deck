#if DEBUG
import AppKit
import SwiftUI
import DeckCore

/// Debug only: `TD_SNAPSHOT=/tmp/x.png` saves the main window as PNG after `TD_SNAPSHOT_DELAY` seconds (default 5).
/// `TD_SNAPSHOT_TITLE` picks the window by title. Lets you check the UI without Screen Recording permission.
enum DebugSnapshot {
    /// `TD_APPEARANCE=light|dark` forces the app appearance; `TD_TINT=<name>` approximates a system accent color.
    /// Neither writes any setting.
    static func applyAppearanceIfRequested() {
        switch ProcessInfo.processInfo.environment["TD_APPEARANCE"] {
        case "light": NSApp.appearance = NSAppearance(named: .aqua)
        case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
        default: break
        }
    }

    static var tint: Color? {
        switch ProcessInfo.processInfo.environment["TD_TINT"] {
        case "orange": return .orange
        case "pink": return .pink
        case "purple": return .purple
        case "green": return .green
        case "red": return .red
        case "yellow": return .yellow
        case "graphite": return .gray
        default: return nil
        }
    }

    /// True when every sampled pixel is the same colour: a window that is not drawn yet (or a locked screen).
    static func looksBlank(_ image: CGImage) -> Bool {
        let rep = NSBitmapImageRep(cgImage: image)
        var first: NSColor?
        for i in 1...12 {
            for j in 1...12 {
                guard let c = rep.colorAt(x: image.width * i / 13, y: image.height * j / 13)?.usingColorSpace(.deviceRGB) else { continue }
                guard let f = first else { first = c; continue }
                if abs(f.redComponent - c.redComponent) + abs(f.greenComponent - c.greenComponent) + abs(f.blueComponent - c.blueComponent) > 0.02 { return false }
            }
        }
        return true
    }

    /// Captures the window; when it is not ready (no window, blank, sheet still missing) tries again each second
    /// and writes nothing if it never is, so a bad shot is a missing file, never a blank one.
    static func captureWindow(env: [String: String], path: String, attemptsLeft: Int) {
        func retry() {
            guard attemptsLeft > 0 else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { captureWindow(env: env, path: path, attemptsLeft: attemptsLeft - 1) }
        }
        // cacheDisplay doesn't render vibrancy (sidebar comes out white), so capture via the window server.
        // CGWindowListCreateImage is marked unavailable in newer SDKs, hence dlsym;
        // an app may always capture its own windows without Screen Recording permission.
        typealias Capture = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        let title = env["TD_SNAPSHOT_TITLE"]
        guard let window = NSApp.windows.first(where: { $0.isVisible && (title == nil || $0.title == title) }),
              let sym = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") else { return retry() }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.displayIfNeeded()
        let capture = unsafeBitCast(sym, to: Capture.self)
        // kCGWindowListOptionIncludingWindow = 1 << 3, kCGWindowImageBoundsIgnoreFraming = 1 << 0
        func grab(_ w: NSWindow) -> CGImage? { capture(.null, 1 << 3, UInt32(w.windowNumber), 1 << 0)?.takeRetainedValue() }
        guard var image = grab(window), !looksBlank(image) else { return retry() }
        // A sheet is its own window: draw it onto the parent so the shot shows both.
        let wantsSheet = env["TD_RENAME"] != nil || env["TD_CREATE"] != nil || env["TD_COPY"] != nil
        if wantsSheet && window.attachedSheet == nil { return retry() }
        if let sheet = window.attachedSheet {
            guard let sheetImage = grab(sheet) else { return retry() }
            let scale = CGFloat(image.width) / window.frame.width
            if let ctx = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                                   space: CGColorSpaceCreateDeviceRGB(),
                                   bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
                ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
                ctx.draw(sheetImage, in: CGRect(x: (sheet.frame.minX - window.frame.minX) * scale,
                                                y: (sheet.frame.minY - window.frame.minY) * scale,
                                                width: CGFloat(sheetImage.width), height: CGFloat(sheetImage.height)))
                image = ctx.makeImage() ?? image
            }
        }
        try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?
            .write(to: URL(fileURLWithPath: path))
    }

    static func scheduleIfRequested() {
        let env = ProcessInfo.processInfo.environment
        DispatchQueue.main.async { applyAppearanceIfRequested() }
        guard let path = env["TD_SNAPSHOT"] else { return }
        let delay = Double(env["TD_SNAPSHOT_DELAY"] ?? "") ?? 5
        // Activate first so the shots show the active-window look (accent selection, normal toolbar).
        DispatchQueue.main.asyncAfter(deadline: .now() + max(delay - 1, 0.2)) {
            NSApp.activate(ignoringOtherApps: true)
            // Park the pointer in the screen corner so no row shows hover buttons in a shot.
            CGWarpMouseCursorPosition(CGPoint(x: 1, y: 1))
            let title = env["TD_SNAPSHOT_TITLE"]
            NSApp.windows.first(where: { $0.isVisible && (title == nil || $0.title == title) })?.makeKeyAndOrderFront(nil)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { captureWindow(env: env, path: path, attemptsLeft: 8) }
    }
}

/// Debug only: `TD_DEMO=<dir>` runs every host's commands locally against its own tmux server
/// (`TMUX_TMPDIR` and `HOME` both `<dir>/<host>`), so screenshots never show real sessions.
/// A host whose `<dir>/<host>/offline` file exists fails like an unreachable ssh host. See scripts/screenshots.sh.
struct DemoRunner: SSHRunning {
    let root: URL

    static func fromEnvironment() -> DemoRunner? {
        ProcessInfo.processInfo.environment["TD_DEMO"].map { DemoRunner(root: URL(fileURLWithPath: $0)) }
    }

    func run(host: String, command: String, timeout: TimeInterval) async -> CommandResult {
        let dir = root.appendingPathComponent(host == LocalHost.id ? "local" : host)
        if FileManager.default.fileExists(atPath: dir.appendingPathComponent("offline").path) {
            return CommandResult(exit: 255, stdout: "", stderr: "ssh: connect to host \(host) port 22: Operation timed out\n",
                                 timedOut: false)
        }
        var env = ProcessInfo.processInfo.environment
        env["TMUX_TMPDIR"] = dir.path
        env["HOME"] = dir.path
        return await ProcessRunner.run("/bin/sh", ["-c", command], timeout: timeout, environment: env)
    }
}
#endif
