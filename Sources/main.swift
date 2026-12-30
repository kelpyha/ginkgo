import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let store = Store()
    private var controller: GinkgoController!
    private var settingsWindow: NSWindow?
    private var cleanupTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Prefs.register()
        controller = GinkgoController(store: store)
        store.onChange = { [weak self] in self?.controller.storeChanged() }

        cleanUp()
        cleanupTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in self?.cleanUp() }
    }

    /// There is no menu bar icon: opening the app while it's running is how you reach Settings.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showSettings()
        return true
    }

    private func cleanUp() {
        store.cleanUp(expireAfter: Prefs.expireAfter, useTrash: Prefs.useTrash)
    }

    private func showSettings() {
        if settingsWindow == nil {
            let view = SettingsView(folder: store.root, showLeaf: { [weak self] in self?.controller.show() })
            let window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.title = "Ginkgo Settings"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
