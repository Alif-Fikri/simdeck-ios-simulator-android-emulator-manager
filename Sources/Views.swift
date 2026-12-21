import AppKit
import ServiceManagement
import SwiftUI

struct DeckView: View {
    @ObservedObject var store: DeviceStore
    var onQuit: () -> Void

    @FocusState private var searchFocused: Bool
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        VStack(spacing: 0) {
            header
            searchField
            if store.running.isEmpty && store.ios.isEmpty && store.android.isEmpty { emptyState } else { list }
            footer
        }
        .frame(width: 440, height: 540)
        .onAppear { DispatchQueue.main.async { searchFocused = false } }
    }

    private var header: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(LinearGradient(colors: [.green, .blue], startPoint: .topLeading, endPoint: .bottomTrailing))
                Image(systemName: "iphone.gen3").font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
            }
            .frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 0) {
                Text("SimDeck").font(.system(size: 14, weight: .semibold))
                Text("\(store.runningCount) running, \(store.devices.count) devices")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 10)
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Filter devices", text: $store.query)
                .textFieldStyle(.plain).font(.system(size: 13)).focused($searchFocused)
            if !store.query.isEmpty {
                Button { store.query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary) }
                    .buttonStyle(.plain)
            }
            Button { store.refresh() } label: { Image(systemName: "arrow.clockwise").foregroundStyle(.secondary) }
                .buttonStyle(.plain).help("Refresh")
        }
        .padding(.horizontal, 10).frame(height: 32)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.06)))
        .padding(.horizontal, 14).padding(.bottom, 10)
    }

    private var list: some View {
        ScrollView {
            VStack(spacing: 2) {
                if !store.running.isEmpty {
                    SectionLabel(title: "Running", count: store.running.count)
                    ForEach(store.running) { DeviceRow(device: $0, store: store).id($0.id + "-run") }
                }
                if !store.ios.isEmpty {
                    SectionLabel(title: "iOS Simulators", count: store.ios.count).padding(.top, store.running.isEmpty ? 0 : 8)
                    ForEach(store.ios) { DeviceRow(device: $0, store: store).id($0.id + "-off") }
                }
                if !store.android.isEmpty {
                    SectionLabel(title: "Android Emulators", count: store.android.count).padding(.top, 8)
                    ForEach(store.android) { DeviceRow(device: $0, store: store).id($0.id + "-off") }
                }
            }
            .padding(.horizontal, 8).padding(.bottom, 8)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Spacer()
            ZStack {
                Circle().fill(Color.primary.opacity(0.06)).frame(width: 64, height: 64)
                Image(systemName: store.query.isEmpty ? "iphone.slash" : "magnifyingglass")
                    .font(.system(size: 26)).foregroundStyle(.secondary)
            }
            Text(store.query.isEmpty ? "No devices found" : "No matches").font(.system(size: 14, weight: .semibold))
            Text(store.query.isEmpty ? "Install Xcode simulators or create an Android AVD." : "Try a different name.")
                .font(.caption).foregroundStyle(.secondary)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private var footer: some View {
        VStack(spacing: 0) {
            Divider()
            HStack {
                if let msg = store.message {
                    Label(msg, systemImage: "info.circle").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                } else {
                    Text("Right-click a device for more").font(.caption).foregroundStyle(.tertiary)
                }
                Spacer()
                Menu {
                    Toggle("Launch at login", isOn: $launchAtLogin)
                    Divider()
                    Button("Quit SimDeck", action: onQuit)
                } label: { Image(systemName: "gearshape").foregroundStyle(.secondary) }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .onChange(of: launchAtLogin) { _, on in
                    do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } }
                    catch { launchAtLogin = SMAppService.mainApp.status == .enabled }
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 9)
        }
    }
}

struct SectionLabel: View {
    let title: String
    let count: Int
    var body: some View {
        HStack(spacing: 6) {
            Text(title.uppercased()).font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
            Text("\(count)").font(.system(size: 10, weight: .medium)).foregroundStyle(.tertiary)
            Spacer()
        }
        .padding(.horizontal, 8).padding(.top, 4).padding(.bottom, 2)
    }
}

struct DeviceRow: View {
    let device: DeviceItem
    let store: DeviceStore
    @State private var hovering = false

    private var isBusy: Bool { store.busy.contains(device.id) }
    private var color: Color { device.kind == .ios ? .blue : .green }
    private var icon: String {
        if device.kind == .android { return "smartphone" }
        return device.name.contains("iPad") ? "ipad" : "iphone.gen3"
    }

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 9).fill(color.opacity(0.18))
                Image(systemName: icon).font(.system(size: 16, weight: .semibold)).foregroundStyle(color)
            }
            .frame(width: 36, height: 36)

            VStack(alignment: .leading, spacing: 3) {
                Text(device.name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                HStack(spacing: 6) {
                    Text(device.detail)
                    if let s = device.sizeBytes, s > 0 {
                        Text("·")
                        Text(ByteCountFormatter.string(fromByteCount: s, countStyle: .file))
                    }
                }
                .font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 6)

            if isBusy {
                ProgressView().controlSize(.small)
            } else if device.running {
                HStack(spacing: 4) {
                    Circle().fill(Color.green).frame(width: 6, height: 6)
                    Text("Running").font(.system(size: 11, weight: .medium))
                }
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(Capsule().fill(Color.green.opacity(0.16)))
                .foregroundStyle(Color.green)
            }

            Button { device.running ? store.shutdown(device) : store.boot(device) } label: {
                Image(systemName: device.running ? "stop.circle.fill" : "play.circle.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(device.running ? Color.red : Color.accentColor)
            }
            .buttonStyle(.plain).disabled(isBusy)
            .help(device.running ? "Shut down" : "Boot")
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 10).fill(hovering ? Color.primary.opacity(0.07) : .clear))
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .contextMenu { menu }
    }

    @ViewBuilder
    private var menu: some View {
        if device.running {
            Button("Shut Down") { store.shutdown(device) }
        } else {
            Button("Boot") { store.boot(device) }
            if device.kind == .android {
                Button("Cold Boot") { store.boot(device, coldBoot: true) }
                Button("Wipe Data and Boot") { store.boot(device, wipe: true) }
            }
        }
        Button("Reveal in Finder") { store.reveal(device) }
        Divider()
        if device.kind == .ios {
            Button("Erase All Content and Settings", role: .destructive) { store.erase(device) }
        }
        Button("Delete", role: .destructive) { store.delete(device) }
    }
}
