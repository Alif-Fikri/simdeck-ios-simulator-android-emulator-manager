import AppKit
import SwiftUI

@MainActor
final class DeviceStore: ObservableObject {
    static let shared = DeviceStore()

    @Published private(set) var devices: [DeviceItem] = []
    @Published var query = ""
    @Published var message: String?
    @Published private(set) var busy: Set<String> = []
    var onCountChange: ((Int) -> Void)?

    private var loading = false
    private var pending = false
    private var timer: Timer?
    private var fast = false

    private var matching: [DeviceItem] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return devices }
        return devices.filter { $0.name.lowercased().contains(q) || $0.detail.lowercased().contains(q) }
    }
    var running: [DeviceItem] { matching.filter(\.running) }
    var ios: [DeviceItem] { matching.filter { $0.kind == .ios && !$0.running } }
    var android: [DeviceItem] { matching.filter { $0.kind == .android && !$0.running } }
    var runningCount: Int { devices.filter(\.running).count }

    func start() { refresh(); schedule() }

    func setFast(_ on: Bool) { fast = on; schedule() }

    private func schedule() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: fast ? 3 : 15, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    func refresh() {
        guard !loading else { pending = true; return }
        loading = true
        Task.detached(priority: .utility) {
            let list = DeviceScanner.scan()
            await MainActor.run {
                let s = DeviceStore.shared
                s.loading = false
                if s.pending { s.pending = false; s.refresh() }
                else if s.devices != list {
                    s.devices = list
                    s.onCountChange?(s.runningCount)
                }
            }
        }
    }

    // MARK: Actions

    func boot(_ d: DeviceItem, coldBoot: Bool = false, wipe: Bool = false) {
        flash("Starting \(d.name)...")
        switch d.kind {
        case .ios:
            exec("/usr/bin/xcrun", ["simctl", "boot", d.id], key: d.id) {
                SimulatorUI.show(udid: d.id) { DeviceStore.shared.flash("Could not open the simulator window") }
                DeviceStore.shared.settle(d.id, running: true, times: 6)
            }
        case .android:
            var args = ["-avd", d.id]
            if coldBoot || wipe { args.append("-no-snapshot-load") }
            if wipe { args.append("-wipe-data") }
            let p = Process()
            p.executableURL = URL(fileURLWithPath: Paths.emulator)
            p.arguments = args
            p.standardOutput = FileHandle.nullDevice
            p.standardError = FileHandle.nullDevice
            p.standardInput = FileHandle.nullDevice
            do { try p.run() } catch { flash("Could not start \(d.name)"); return }
            busy.insert(d.id)
            pollSoon(d.id, times: 15)
        }
    }

    func shutdown(_ d: DeviceItem) {
        flash("Stopping \(d.name)")
        switch d.kind {
        case .ios:
            exec("/usr/bin/xcrun", ["simctl", "shutdown", d.id], key: d.id) { [self] in
                setRunning(d.id, false)
                settle(d.id, running: false)
            }
        case .android:
            guard let s = d.serial else { return }
            exec(Paths.adb, ["-s", s, "emu", "kill"], key: d.id) { [self] in
                busy.insert(d.id)
                settle(d.id, running: false)
            }
        }
    }

    func erase(_ d: DeviceItem) {
        guard d.kind == .ios else { return }
        flash("Erased \(d.name)")
        exec("/usr/bin/xcrun", ["simctl", "shutdown", d.id], key: d.id)
        exec("/usr/bin/xcrun", ["simctl", "erase", d.id], key: d.id)
    }

    func delete(_ d: DeviceItem) {
        flash("Deleted \(d.name)")
        switch d.kind {
        case .ios:
            exec("/usr/bin/xcrun", ["simctl", "shutdown", d.id], key: d.id)
            exec("/usr/bin/xcrun", ["simctl", "delete", d.id], key: d.id)
        case .android:
            let base = NSHomeDirectory() + "/.android/avd/"
            try? FileManager.default.removeItem(atPath: base + d.id + ".avd")
            try? FileManager.default.removeItem(atPath: base + d.id + ".ini")
            refresh()
        }
    }

    private func setRunning(_ id: String, _ value: Bool) {
        guard let i = devices.firstIndex(where: { $0.id == id }) else { return }
        devices[i].running = value
        if value == false { devices[i].serial = nil }
        onCountChange?(runningCount)
    }

    /// Re-scan every couple of seconds until the device reaches the state we asked for.
    fileprivate func settle(_ id: String, running: Bool, times: Int = 10) {
        guard times > 0 else { busy.remove(id); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            guard let self else { return }
            self.refresh()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
                if self.devices.first(where: { $0.id == id })?.running == running { self.busy.remove(id) }
                else { self.settle(id, running: running, times: times - 1) }
            }
        }
    }

    func reveal(_ d: DeviceItem) {
        let path = d.kind == .ios
            ? NSHomeDirectory() + "/Library/Developer/CoreSimulator/Devices/" + d.id
            : NSHomeDirectory() + "/.android/avd/" + d.id + ".avd"
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    private func exec(_ path: String, _ args: [String], key: String, then: (@MainActor () -> Void)? = nil) {
        busy.insert(key)
        Task.detached {
            let result = Shell.runChecked(path, args)
            await MainActor.run {
                let s = DeviceStore.shared
                s.busy.remove(key)
                if let e = result.error { s.flash(e) }
                then?()
                s.refresh()
            }
        }
    }

    /// Android emulators take a while to show up in adb, so poll for a bit.
    private func pollSoon(_ key: String, times: Int) {
        guard times > 0 else { busy.remove(key); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
            guard let self else { return }
            self.refresh()
            if self.devices.first(where: { $0.id == key })?.running == true { self.busy.remove(key) }
            else { self.pollSoon(key, times: times - 1) }
        }
    }

    func flash(_ text: String) {
        message = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
            if self?.message == text { self?.message = nil }
        }
    }
}
