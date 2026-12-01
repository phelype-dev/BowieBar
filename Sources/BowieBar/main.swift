import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private var controller: AppController!
    private var eventMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        controller = AppController()
        controller.onStatusBarNeedsUpdate = { [weak self] in
            self?.updateStatusBarButton()
        }

        popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        popover.contentViewController = NSHostingController(rootView: PopoverView(controller: controller))

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.target = self
            button.action = #selector(handleStatusItemClick(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.imagePosition = .imageLeading
        }

        updateStatusBarButton()

        eventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            if let pop = self?.popover, pop.isShown {
                pop.performClose(nil)
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
        }
    }

    @objc private func handleStatusItemClick(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else {
            togglePopover(sender)
            return
        }

        let isRightClick = event.type == .rightMouseUp
        let isOptionClick = event.modifierFlags.contains(.option)

        if isRightClick || isOptionClick {
            if popover.isShown {
                popover.performClose(sender)
            }
            controller.toggleConnection()
        } else {
            togglePopover(sender)
        }
    }

    private func togglePopover(_ sender: NSStatusBarButton) {
        if popover.isShown {
            popover.performClose(sender)
        } else {
            controller.refreshAll()
            popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    private func updateStatusBarButton() {
        guard let button = statusItem?.button else { return }

        let symbolName: String
        switch controller.transition {
        case .connecting, .disconnecting:
            symbolName = "dot.radiowaves.left.and.right"
        case .idle:
            symbolName = controller.isConnected ? "headphones" : "headphones"
        }

        let config = NSImage.SymbolConfiguration(pointSize: 13.5, weight: controller.isConnected ? .semibold : .regular)
        let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "BowieBar")?
            .withSymbolConfiguration(config)
        image?.isTemplate = true
        button.image = image
        button.appearsDisabled = !controller.isConnected && controller.transition == .idle

        switch controller.transition {
        case .connecting:
            button.title = " ..."
        case .disconnecting:
            button.title = " ..."
        case .idle:
            if controller.isConnected, let battery = controller.battery {
                button.title = " \(battery.percentage)%"
            } else {
                button.title = ""
            }
        }

        if controller.isConnected {
            let bat = controller.battery.map { " — Bateria \($0.percentage)%" } ?? ""
            button.toolTip = "\(controller.targetDisplayName): Conectado\(bat)\nClique direito para liberar"
        } else {
            button.toolTip = "\(controller.targetDisplayName): Desconectado\nClique direito para puxar para este Mac"
        }
    }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
