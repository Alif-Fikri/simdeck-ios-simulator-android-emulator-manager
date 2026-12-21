import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private let store = DeviceStore.shared

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let b = statusItem.button {
            b.image = NSImage(systemSymbolName: "iphone.gen3", accessibilityDescription: "SimDeck")
            b.imagePosition = .imageLeading
            b.target = self
            b.action = #selector(toggle)
        }

        popover.behavior = .transient
        popover.delegate = self
        popover.contentSize = NSSize(width: 440, height: 540)
        popover.contentViewController = NSHostingController(
            rootView: DeckView(store: store, onQuit: { NSApp.terminate(nil) })
        )

        store.onCountChange = { [weak self] n in
            self?.statusItem.button?.title = n > 0 ? " \(n)" : ""
        }
        store.start()
    }

    @objc private func toggle() {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            NSApp.activate(ignoringOtherApps: true)
            store.setFast(true)
            store.refresh()
        }
    }

    func popoverDidClose(_ notification: Notification) {
        store.setFast(false)
        store.query = ""
    }
}

@main
struct SimDeckApp {
    static func main() {
        // `SimDeck --list` prints every simulator/emulator and exits (handy for scripts/tests).
        if CommandLine.arguments.contains("--list") {
            for d in DeviceScanner.scan() {
                print("\(d.kind.rawValue)\t\(d.name)\t\(d.detail)\t\(d.running ? "running" : "off")")
            }
            return
        }
        let app = NSApplication.shared
        let delegate = MainActor.assumeIsolated { AppDelegate() }
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}
