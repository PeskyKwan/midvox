// MenuBarApp.swift — NSStatusItem menu bar UI

import AppKit

final class MenuBarApp: NSObject, NSApplicationDelegate {

    private var statusItem:   NSStatusItem!
    private let audioEngine = AudioEngine()
    private var currentPreset: Preset = .medium

    // Menu item tags. Presets use 100+ so they never collide with the toggle
    // item (which sits at index 0 and has the default tag 0).
    private enum Tag {
        static let gentle = 100, medium = 101, aggressive = 102
        static let meter = 99, sync = 98
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        buildStatusItem()

        audioEngine.onMeterUpdate = { [weak self] grDB in
            DispatchQueue.main.async { self?.updateMeter(grDB: grDB) }
        }
        audioEngine.onLatencyMeasured = { [weak self] ms in
            DispatchQueue.main.async { self?.updateLatency(ms) }
        }
        // Engine died and couldn't restart (e.g. after output-device change):
        // reset the menu to the "off" state so it doesn't lie to the user.
        audioEngine.onUnexpectedStop = { [weak self] error in
            DispatchQueue.main.async {
                guard let self else { return }
                self.setToggleTitle("▶  Enable")
                self.statusItem.button?.image = Self.centerPeakImage(active: false)
                self.statusItem.menu?.item(withTag: Tag.meter)?.title = "Effects:  —"
                self.statusItem.menu?.item(withTag: Tag.sync)?.title  = "Lip-sync:  —"
                self.showError(error)
            }
        }
    }

    private func buildStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        guard let button = statusItem.button else { return }
        button.image = Self.centerPeakImage(active: false)
        button.toolTip = "Midvox — click to open"

        let menu = NSMenu()

        // Index 0: the Enable/Disable toggle (left at default tag 0).
        let toggleItem = NSMenuItem(title: "▶  Enable", action: #selector(toggleProcessing), keyEquivalent: "")
        toggleItem.target = self
        menu.addItem(toggleItem)

        menu.addItem(.separator())

        let headerItem = NSMenuItem(title: "Preset:", action: nil, keyEquivalent: "")
        headerItem.isEnabled = false
        menu.addItem(headerItem)

        for (name, tag) in [("   Gentle", Tag.gentle), ("✓  Medium", Tag.medium), ("   Aggressive", Tag.aggressive)] {
            let item = NSMenuItem(title: name, action: #selector(selectPreset(_:)), keyEquivalent: "")
            item.tag    = tag
            item.target = self
            menu.addItem(item)
        }

        menu.addItem(.separator())

        let meterItem = NSMenuItem(title: "Effects:  —", action: nil, keyEquivalent: "")
        meterItem.isEnabled = false
        meterItem.tag = Tag.meter
        menu.addItem(meterItem)

        let syncItem = NSMenuItem(title: "Lip-sync:  —", action: nil, keyEquivalent: "")
        syncItem.isEnabled = false
        syncItem.tag = Tag.sync
        menu.addItem(syncItem)

        menu.addItem(.separator())

        let aboutItem = NSMenuItem(title: "About Midvox", action: #selector(showAbout), keyEquivalent: "")
        aboutItem.target = self
        menu.addItem(aboutItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
    }

    @objc private func toggleProcessing() {
        if audioEngine.isRunning {
            audioEngine.stop()
            setToggleTitle("▶  Enable")
            statusItem.button?.image = Self.centerPeakImage(active: false)
            statusItem.menu?.item(withTag: Tag.meter)?.title = "Effects:  —"
            statusItem.menu?.item(withTag: Tag.sync)?.title  = "Lip-sync:  —"
        } else {
            do {
                try audioEngine.start()
                setToggleTitle("■  Disable")
                statusItem.button?.image = Self.centerPeakImage(active: true)
            } catch {
                showError(error)
            }
        }
    }

    /// The toggle is always the first menu item — index-based so preset changes
    /// can never rename it.
    private func setToggleTitle(_ title: String) {
        statusItem.menu?.item(at: 0)?.title = title
    }

    @objc private func selectPreset(_ sender: NSMenuItem) {
        let presets: [Int: Preset] = [
            Tag.gentle:     .gentle,
            Tag.medium:     .medium,
            Tag.aggressive: .aggressive,
        ]
        guard let preset = presets[sender.tag] else { return }
        currentPreset = preset
        audioEngine.setPreset(preset)

        let names: [Int: String] = [Tag.gentle: "Gentle", Tag.medium: "Medium", Tag.aggressive: "Aggressive"]
        for tag in [Tag.gentle, Tag.medium, Tag.aggressive] {
            let mark = (tag == sender.tag) ? "✓  " : "   "
            statusItem.menu?.item(withTag: tag)?.title = mark + (names[tag] ?? "")
        }
    }

    private func updateMeter(grDB: Float) {
        guard audioEngine.isRunning else { return }
        let steps  = 8
        let filled = Int(min(Float(steps), abs(grDB) / 24 * Float(steps)))
        let bar    = String(repeating: "▮", count: filled) + String(repeating: "·", count: steps - filled)
        statusItem.menu?.item(withTag: Tag.meter)?.title = String(format: "Effects [%@] %+.1f dB", bar, grDB)
    }

    private func updateLatency(_ ms: Double) {
        statusItem.menu?.item(withTag: Tag.sync)?.title =
            String(format: "If lips drift → player audio delay: −%.0f ms", ms.rounded())
    }

    @objc private func showAbout() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText    = "Midvox"
        alert.informativeText =
            "Version 1.0\n\n" +
            "Hear every word.\n" +
            "Boosts movie dialogue and tames loud effects on\n" +
            "your Mac's speakers, in real time.\n\n" +
            "Made by Pesky Kwan\n\n" +
            "Requires macOS 14.4+ · Audio Recording permission"
        alert.alertStyle     = .informational
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    private func showError(_ error: Error) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert(error: error)
        alert.runModal()
    }

    @objc private func quitApp() {
        audioEngine.stop()
        NSApp.terminate(nil)
    }

    // MARK: - Menu-bar icon (code-drawn center-peak template)

    /// Five-bar "center peak" glyph drawn in code as a template image, so macOS
    /// tints it automatically for light/dark menu bars (no asset bundling).
    /// `active` = solid (engine on); idle = dimmed (engine off).
    private static func centerPeakImage(active: Bool) -> NSImage {
        let size = NSSize(width: 18, height: 16)
        let image = NSImage(size: size, flipped: false) { rect in
            let heights: [CGFloat] = [0.40, 0.66, 1.0, 0.66, 0.40]
            let barW: CGFloat = 2.3
            let gap:  CGFloat = 1.5
            let totalW = CGFloat(heights.count) * barW + CGFloat(heights.count - 1) * gap
            let startX = (rect.width - totalW) / 2
            let maxH   = rect.height - 2
            let midY   = rect.height / 2
            NSColor.black.withAlphaComponent(active ? 1.0 : 0.55).setFill()
            for (i, frac) in heights.enumerated() {
                let h = max(barW, maxH * frac)
                let x = startX + CGFloat(i) * (barW + gap)
                let bar = NSRect(x: x, y: midY - h / 2, width: barW, height: h)
                NSBezierPath(roundedRect: bar, xRadius: barW / 2, yRadius: barW / 2).fill()
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}
