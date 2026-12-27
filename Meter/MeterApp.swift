import AppKit
import SwiftUI

@main
struct MeterApp {
    @MainActor
    static func main() {
        let application = NSApplication.shared
        application.setActivationPolicy(.accessory)
        let delegate = MeterAppDelegate()
        application.delegate = delegate
        withExtendedLifetime(delegate) { application.run() }
    }
}

@MainActor
final class MeterAppDelegate: NSObject, NSApplicationDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let reader = NetworkInterfaceReader()
    private let state = MeterState()
    private let popover = NSPopover()
    private var detailsWindow: NSPanel?
    private var calculator = TrafficRateCalculator()
    private var timer: Timer?

    private var connectionTimer: Timer?
    private var checking = false
    private var samplingApps = false
    private var previous: ProcessSample?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem.isVisible = true
        updateTitle(with: .zero)
        popover.behavior = .transient
        popover.animates = true
        let controller = NSHostingController(rootView: MeterPopoverView(state: state))
        // The view supplies its own insets inside the popover.
        controller.safeAreaRegions = []
        popover.contentViewController = controller
        popover.contentSize = controller.view.fittingSize
        statusItem.button?.target = self
        statusItem.button?.action = #selector(togglePopover)

        sample()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.sample() }
        }
        checkInternet()
        connectionTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkInternet() }
        }

        if !UserDefaults.standard.bool(forKey: "hasShownFirstLaunchWindow") {
            DispatchQueue.main.async { [weak self] in
                self?.showDetailsWindow()
                UserDefaults.standard.set(true, forKey: "hasShownFirstLaunchWindow")
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showDetailsWindow()
        return false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationWillTerminate(_ notification: Notification) {
        timer?.invalidate()
        connectionTimer?.invalidate()
    }

    private func checkInternet() {
        guard !checking else { return }
        checking = true
        Task {
            defer { checking = false }
            let online = await InternetCheck.online()
            if state.connection.record(online: online) {
                if NSSound(named: "Basso")?.play() != true { NSSound.beep() }
            }
        }
    }

    private func sampleApps() {
        guard !samplingApps else { return }
        guard popover.isShown || detailsWindow?.isVisible == true else {
            if previous != nil {
                previous = nil
                state.leaders = []
                state.activityMessage = "Measuring…"
            }
            return
        }
        samplingApps = true
        Task {
            defer { samplingApps = false }
            let current = await ProcessSample.read()
            defer { previous = current }
            guard let current, let previous else {
                state.leaders = []
                state.activityMessage = current == nil ? "App activity unavailable" : "Measuring…"
                return
            }
            state.leaders = current.leaders(since: previous)
            state.activityMessage = "No active apps"
        }
    }

    private func sample() {
        sampleApps()
        guard let snapshot = reader.snapshot() else {
            calculator.reset()
            state.rate = .zero
            updateTitle(with: .zero)
            return
        }
        state.rate = calculator.calculate(snapshot) ?? .zero
        updateTitle(with: state.rate)
    }

    private func updateTitle(with rate: TrafficRate) {
        let title = "↓\(RateFormatter.menuBarString(bytesPerSecond: rate.downloadBytesPerSecond)) ↑\(RateFormatter.menuBarString(bytesPerSecond: rate.uploadBytesPerSecond))"
        if statusItem.button?.title != title {
            statusItem.button?.title = title
        }
        statusItem.button?.font = NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .medium)
        let description = "Download \(RateFormatter.string(bytesPerSecond: rate.downloadBytesPerSecond)), upload \(RateFormatter.string(bytesPerSecond: rate.uploadBytesPerSecond))"
        statusItem.button?.toolTip = description
        statusItem.button?.setAccessibilityLabel(description)
    }

    @objc private func togglePopover() {
        if popover.isShown {
            popover.performClose(nil)
        } else {
            showPopover()
        }
    }

    private func showPopover() {
        guard let button = statusItem.button else { return }
        detailsWindow?.orderOut(nil)
        if !popover.isShown {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
        NSApp.activate()
    }

    private func showDetailsWindow() {
        if detailsWindow == nil {
            let panel = NSPanel(
                contentRect: NSRect(x: 0, y: 0, width: 360, height: 380),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            panel.title = "Meter"
            panel.titleVisibility = .hidden
            panel.titlebarAppearsTransparent = true
            panel.isReleasedWhenClosed = false
            panel.contentViewController = NSHostingController(rootView: MeterPopoverView(state: state))
            panel.center()
            detailsWindow = panel
        }
        detailsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }
}
