import AppKit
import Combine
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let engine = Engine()
    private let t = Localizer()
    private var window: NSWindow!
    private var item: NSStatusItem!
    private var watcher: AnyCancellable?

    func applicationDidFinishLaunching(_: Notification) {
        let host = NSHostingController(rootView: Panel(engine: engine, t: t))
        host.sizingOptions = .preferredContentSize
        window = NSWindow(contentViewController: host)
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.layoutIfNeeded()
        window.center()

        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let icon = NSImage(cgImage: Art.hat(0, pixels: 80), size: NSSize(width: 20, height: 15))
        item.button?.image = icon
        item.button?.target = self
        item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])

        watcher = t.$language.sink { [weak self] language in
            self?.window.title = Msg.title.text(language)
            self?.item.button?.toolTip = "\(Msg.title.text(language)) · \(Msg.tip.text(language))"
        }
        showPanel()
    }

    @objc private func clicked() {
        guard let event = NSApp.currentEvent,
            event.type == .rightMouseUp || event.modifierFlags.contains(.control)
        else { return showPanel() }
        let menu = NSMenu()
        menu.addItem(withTitle: t(.open), action: #selector(showPanel), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: t(.exit), action: #selector(NSApplication.terminate), keyEquivalent: "")
        // Attach the menu for one click only, so a left click still opens the panel.
        item.menu = menu
        item.button?.performClick(nil)
        item.menu = nil
    }

    @objc private func showPanel() {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func applicationShouldHandleReopen(_: NSApplication, hasVisibleWindows _: Bool) -> Bool {
        showPanel()
        return false
    }

    func applicationWillTerminate(_: Notification) { engine.stop() }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
