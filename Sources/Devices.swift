import AppKit
import Foundation

enum DeviceKind: String, Sendable { case ios, android }

struct DeviceItem: Identifiable, Hashable, Sendable {
    let kind: DeviceKind
    let id: String          // simulator UDID or AVD name
    let name: String
    let detail: String      // "iOS 27.2" / "Android emulator"
    var running: Bool
    var serial: String?     // adb serial for running Android emulators
    var sizeBytes: Int64?
}

enum Shell {
    /// Runs a command and returns stdout plus the first line of stderr when it fails.
    static func runChecked(_ path: String, _ args: [String]) -> (out: String, error: String?) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        let out = Pipe(), err = Pipe()
        p.standardOutput = out
        p.standardError = err
        do { try p.run() } catch { return ("", "Could not run \((path as NSString).lastPathComponent)") }
        let o = out.fileHandleForReading.readDataToEndOfFile()
        let e = err.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        let msg = String(decoding: e, as: UTF8.self).split(separator: "\n").first.map(String.init)
        return (String(decoding: o, as: UTF8.self), p.terminationStatus == 0 ? nil : (msg ?? "Command failed"))
    }

    static func run(_ path: String, _ args: [String]) -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        let out = Pipe()
        p.standardOutput = out
        p.standardError = Pipe()
        do { try p.run() } catch { return "" }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return String(decoding: data, as: UTF8.self)
    }
}

enum Paths {
    static let sdk: String = {
        if let e = ProcessInfo.processInfo.environment["ANDROID_HOME"], !e.isEmpty { return e }
        return NSHomeDirectory() + "/Library/Android/sdk"
    }()
    static var emulator: String { sdk + "/emulator/emulator" }
    static var adb: String { sdk + "/platform-tools/adb" }
}

enum SimulatorUI {
    @MainActor
    static func show(udid: String, onFailure: @escaping @MainActor () -> Void) {
        let ws = NSWorkspace.shared
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        let done: @Sendable (NSRunningApplication?, Error?) -> Void = { _, error in
            if error != nil { Task { @MainActor in onFailure() } }
        }
        if let hub = ws.urlForApplication(withBundleIdentifier: "com.apple.dt.Devices"),
           let url = URL(string: "devices://device/open?id=\(udid)") {
            ws.open([url], withApplicationAt: hub, configuration: config, completionHandler: done)
        } else if let simulator = ws.urlForApplication(withBundleIdentifier: "com.apple.iphonesimulator") {
            ws.openApplication(at: simulator, configuration: config, completionHandler: done)
        } else {
            onFailure()
        }
    }
}

enum DeviceScanner {
    static func scan() -> [DeviceItem] { scanIOS() + scanAndroid() }

    static func scanIOS() -> [DeviceItem] {
        let raw = Shell.run("/usr/bin/xcrun", ["simctl", "list", "devices", "available", "-j"])
        guard let data = raw.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let groups = root["devices"] as? [String: [[String: Any]]] else { return [] }
        var out: [DeviceItem] = []
        for (key, list) in groups {
            guard let r = key.range(of: "SimRuntime.iOS-") else { continue }
            let ver = key[r.upperBound...].split(separator: "-").prefix { Int($0) != nil }.joined(separator: ".")
            for d in list {
                guard let udid = d["udid"] as? String, let name = d["name"] as? String else { continue }
                out.append(DeviceItem(kind: .ios, id: udid, name: name, detail: "iOS \(ver)",
                                      running: (d["state"] as? String) == "Booted", serial: nil,
                                      sizeBytes: (d["dataPathSize"] as? NSNumber)?.int64Value))
            }
        }
        return out.sorted { ($0.detail, $0.name) > ($1.detail, $1.name) }
    }

    static func scanAndroid() -> [DeviceItem] {
        guard FileManager.default.isExecutableFile(atPath: Paths.emulator) else { return [] }
        let names = Shell.run(Paths.emulator, ["-list-avds"]).split(whereSeparator: \.isNewline).map(String.init)
            .filter { !$0.isEmpty && !$0.contains(" ") }
        var running: [String: String] = [:]   // avd name -> adb serial
        if FileManager.default.isExecutableFile(atPath: Paths.adb) {
            for line in Shell.run(Paths.adb, ["devices"]).split(whereSeparator: \.isNewline) {
                guard line.hasPrefix("emulator-"), line.hasSuffix("device") else { continue }
                let serial = String(line.split(separator: "\t").first ?? "")
                // adb replies with CRLF line endings, which Swift treats as one Character.
                let n = Shell.run(Paths.adb, ["-s", serial, "emu", "avd", "name"])
                    .split(whereSeparator: \.isNewline).first
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
                if !n.isEmpty { running[n] = serial }
            }
        }
        return names.map {
            DeviceItem(kind: .android, id: $0, name: $0.replacingOccurrences(of: "_", with: " "),
                       detail: "Android emulator", running: running[$0] != nil, serial: running[$0], sizeBytes: nil)
        }
    }
}
