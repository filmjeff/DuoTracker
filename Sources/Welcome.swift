import SwiftUI
import AppKit

/// The splash window shown when the app starts. A menu bar app has no window of its own,
/// so this is also what tells a new user where to find it.
@MainActor
enum Welcome {
    private static var window: NSWindow?

    /// Shows the splash; it stays until dismissed.
    static func show(openSettings: @escaping () -> Void) {
        let view = WelcomeView {
            close()
            openSettings()
        }
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 380, height: 10),
                              styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.level = .floating
        window.contentView = NSHostingView(rootView: view)
        window.setContentSize(window.contentView?.fittingSize ?? NSSize(width: 380, height: 420))
        window.center()
        self.window = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    static func close() {
        window?.close()
        window = nil
    }
}

struct WelcomeView: View {
    let dismiss: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 112, height: 112)
            Text("Duo Tracker").font(.largeTitle).fontWeight(.semibold)
            Text("Know the moment an Apple Store near you has the iPhone Duo.")
                .font(.title3).foregroundStyle(.secondary).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 10) {
                Label("Lives in your menu bar. Look for the phone icon at the top of the screen.", systemImage: "menubar.arrow.up.rectangle")
                Label("Checks your local Apple Stores every few minutes.", systemImage: "arrow.clockwise")
                Label("Notifies you and shows a red badge when one has stock.", systemImage: "bell.badge")
            }
            .font(.callout).fixedSize(horizontal: false, vertical: true).padding(.vertical, 6)
            Button(action: dismiss) { Text("Get Started").frame(maxWidth: .infinity) }
                .controlSize(.large).keyboardShortcut(.defaultAction)
            Text("Next: pick your country and postal code.").font(.caption).foregroundStyle(.secondary)
        }
        .padding(28)
        .frame(width: 380)
    }
}
