import SwiftUI
import ServiceManagement
import UserNotifications

final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        UNUserNotificationCenter.current().delegate = self
    }
    // Show banners even though this menu bar app counts as "active".
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
}

@main
struct ZirconUPSApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var monitor = UPSMonitor()

    init() {
        // `open ZirconUPS.app --args --enable-login-item` / `--disable-login-item`
        let args = CommandLine.arguments
        if args.contains("--enable-login-item") { try? SMAppService.mainApp.register() }
        if args.contains("--disable-login-item") { try? SMAppService.mainApp.unregister() }
        if args.contains("--enable-login-item") || args.contains("--disable-login-item") {
            NSLog("ZirconUPS login item status: %d", SMAppService.mainApp.status.rawValue)
        }
    }

    var body: some Scene {
        MenuBarExtra {
            UPSPanel(monitor: monitor)
        } label: {
            HStack(spacing: 3) {
                Image(systemName: monitor.symbolName)
                if let t = monitor.menuBarText { Text(t) }
            }
        }
        .menuBarExtraStyle(.window)
    }
}

struct UPSPanel: View {
    @ObservedObject var monitor: UPSMonitor

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            if let s = monitor.snapshot {
                if let c = s.charge { chargeBar(c) }
                Divider()
                grid(s)
            } else if let e = monitor.lastError {
                Text(e).font(.callout).foregroundStyle(.secondary)
                Text("ตรวจว่า UPS เสียบสาย USB อยู่ และบริการ NUT ทำงานอยู่ (local.zirconups.*)")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let left = monitor.shutdownIn { shutdownBanner(left) }
            Divider()
            settings
            Divider()
            footer
        }
        .padding(14)
        .frame(width: 300)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: monitor.symbolName)
                .font(.system(size: 26))
                .foregroundStyle(monitor.stateColor)
                .frame(width: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(monitor.snapshot?.vars["device.model"] ?? monitor.snapshot?.vars["ups.model"] ?? "Zircon UPS")
                    .font(.headline)
                Text(monitor.stateText).font(.subheadline).foregroundStyle(monitor.stateColor)
            }
            Spacer()
        }
    }

    private func chargeBar(_ c: Double) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("แบตเตอรี่").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Text("\(Int(c))%").font(.caption.monospacedDigit().bold())
            }
            ProgressView(value: min(max(c, 0), 100), total: 100)
                .tint(c < 25 ? .red : c < 50 ? .orange : .green)
        }
    }

    private func grid(_ s: UPSSnapshot) -> some View {
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
            row("ไฟเข้า", s.double("input.voltage").map { String(format: "%.1f V", $0) })
            row("ไฟออก", s.double("output.voltage").map { String(format: "%.1f V", $0) })
            row("ความถี่", s.double("input.frequency").map { String(format: "%.1f Hz", $0) })
            row("โหลด", s.load.map { "\(Int($0))%" })
            row("แรงดันแบต", s.double("battery.voltage").map { String(format: "%.1f V", $0) })
            if let r = s.runtime {
                row("เวลาสำรองที่เหลือ", formatRuntime(r))
            } else if let r = s.estimatedRuntime {
                row("เวลาสำรอง (ประมาณ)", "~" + formatRuntime(r))
            }
            row("สถานะดิบ", s.vars["ups.status"])
            row("เสียงเตือน", s.vars["ups.beeper.status"].map { $0 == "enabled" ? "เปิด" : "ปิด" })
        }
        .font(.callout)
    }

    @ViewBuilder
    private func row(_ label: String, _ value: String?) -> some View {
        if let value {
            GridRow {
                Text(label).foregroundStyle(.secondary)
                Text(value).monospacedDigit()
            }
        }
    }

    private func shutdownBanner(_ left: Int) -> some View {
        HStack {
            Image(systemName: "power").foregroundStyle(.red)
            Text("จะปิดเครื่องใน \(left) วินาที").bold()
            Spacer()
            Button("ยกเลิก") { monitor.cancelShutdown() }
        }
        .padding(8)
        .background(.red.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle("ปิดเครื่องอัตโนมัติเมื่อแบตต่ำ", isOn: $monitor.autoShutdown)
            if monitor.autoShutdown {
                Stepper("เมื่อแบตเหลือ \(monitor.shutdownPercent)%",
                        value: $monitor.shutdownPercent, in: 5...80, step: 5)
                    .font(.callout)
                    .padding(.leading, 20)
            }
            Toggle("แสดง % บนแถบเมนู", isOn: $monitor.showPercentInMenuBar)
            Toggle("เปิดแอปเมื่อเข้าสู่ระบบ", isOn: Binding(
                get: { monitor.launchAtLogin },
                set: { monitor.setLaunchAtLogin($0) }))
        }
        .toggleStyle(.switch)
        .controlSize(.small)
    }

    private var footer: some View {
        HStack {
            if let t = monitor.lastUpdate {
                Text("อัปเดต \(t.formatted(date: .omitted, time: .standard))")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button("ออก") { NSApplication.shared.terminate(nil) }
                .controlSize(.small)
        }
    }

    private func formatRuntime(_ seconds: Double) -> String {
        let m = Int(seconds) / 60, s = Int(seconds) % 60
        return m >= 60 ? "\(m / 60) ชม. \(m % 60) นาที" : "\(m) นาที \(s) วิ"
    }
}
