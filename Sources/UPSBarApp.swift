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
struct UPSBarApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var monitor = UPSMonitor()

    init() {
        // `open UPSBar.app --args --enable-login-item` / `--disable-login-item`
        let args = CommandLine.arguments
        if args.contains("--enable-login-item") { try? SMAppService.mainApp.register() }
        if args.contains("--disable-login-item") { try? SMAppService.mainApp.unregister() }
        if args.contains("--enable-login-item") || args.contains("--disable-login-item") {
            NSLog("UPSBar login item status: %d", SMAppService.mainApp.status.rawValue)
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
            if monitor.devices.count > 1 {
                Picker("UPS", selection: Binding(
                    get: { monitor.currentUPS ?? "" },
                    set: { monitor.select($0) })) {
                    ForEach(monitor.devices) { Text($0.label).tag($0.name) }
                }
                .pickerStyle(.menu)
                .controlSize(.small)
            }
            if let s = monitor.snapshot {
                if let c = s.charge { chargeBar(c) }
                Divider()
                grid(s)
            } else if let e = monitor.lastError {
                Text(e).font(.callout).foregroundStyle(.secondary)
                Text(tr("ตรวจว่า UPS เสียบสาย USB อยู่ และบริการ NUT ทำงานอยู่ (upsd ที่ 127.0.0.1:3493)",
                         "Check that the UPS USB cable is connected and NUT is running (upsd on 127.0.0.1:3493)."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let left = monitor.shutdownIn { shutdownBanner(left) }
            Divider()
            batteryAge
            Divider()
            settings
            Divider()
            footer
        }
        .padding(14)
        .frame(width: 300)
        .environment(\.locale, monitor.language.locale)
        .environment(\.calendar, monitor.language.calendar)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: monitor.symbolName)
                .font(.system(size: 26))
                .foregroundStyle(monitor.stateColor)
                .frame(width: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(monitor.modelName).font(.headline)
                if let r = monitor.ratingText {
                    Text(r).font(.caption).foregroundStyle(.secondary)
                }
                Text(monitor.stateText).font(.subheadline).foregroundStyle(monitor.stateColor)
            }
            Spacer()
        }
    }

    private func chargeBar(_ c: Double) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(tr("แบตเตอรี่", "Battery")).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Text("\(Int(c))%").font(.caption.monospacedDigit().bold())
            }
            ProgressView(value: min(max(c, 0), 100), total: 100)
                .tint(c < 25 ? .red : c < 50 ? .orange : .green)
        }
    }

    private func grid(_ s: UPSSnapshot) -> some View {
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
            row(tr("ไฟเข้า", "Input"), s.double("input.voltage").map { String(format: "%.1f V", $0) })
            row(tr("ไฟออก", "Output"), s.double("output.voltage").map { String(format: "%.1f V", $0) })
            row(tr("ความถี่", "Frequency"), s.double("input.frequency").map { String(format: "%.1f Hz", $0) })
            row(tr("โหลด", "Load"), s.load.map { "\(Int($0))%" })
            row(tr("แรงดันแบต", "Battery voltage"), s.double("battery.voltage").map { String(format: "%.1f V", $0) })
            if let r = s.runtime {
                row(tr("เวลาสำรองที่เหลือ", "Runtime left"), formatRuntime(r))
            } else if let r = s.estimatedRuntime {
                row(tr("เวลาสำรอง (ประมาณ)", "Runtime (est.)"), "~" + formatRuntime(r))
            }
            row(tr("สถานะดิบ", "Raw status"), s.vars["ups.status"])
            row(tr("เสียงเตือน", "Beeper"), s.vars["ups.beeper.status"].map {
                $0 == "enabled" ? tr("เปิด", "On") : tr("ปิด", "Off") })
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

    private var batteryAge: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(tr("อายุแบตเตอรี่", "Battery age")).foregroundStyle(.secondary)
                Spacer()
                Text(monitor.batteryAgeText).monospacedDigit().bold()
            }
            HStack(spacing: 6) {
                Text(tr("เริ่มใช้", "Installed")).font(.caption).foregroundStyle(.secondary)
                DatePicker("", selection: Binding(
                    get: { monitor.batteryInstalled },
                    set: { monitor.batteryInstalled = $0 }),
                    in: ...Date(), displayedComponents: .date)
                    .labelsHidden()
                    .datePickerStyle(.field)
                    .controlSize(.small)
                Spacer()
                if monitor.confirmingBatteryReset {
                    Button(tr("ยกเลิก", "Cancel")) { monitor.confirmingBatteryReset = false }
                    Button(tr("ยืนยัน", "Confirm")) { monitor.resetBatteryAge() }
                        .tint(.red)
                        .buttonStyle(.borderedProminent)
                } else {
                    Button(tr("รีเซ็ต (เปลี่ยนแบตใหม่)", "Reset (new battery)")) { monitor.confirmingBatteryReset = true }
                }
            }
            .controlSize(.small)
        }
        .font(.callout)
    }

    private func shutdownBanner(_ left: Int) -> some View {
        HStack {
            Image(systemName: "power").foregroundStyle(.red)
            Text(tr("จะปิดเครื่องใน \(left) วินาที", "Shutting down in \(left) s")).bold()
            Spacer()
            Button(tr("ยกเลิก", "Cancel")) { monitor.cancelShutdown() }
        }
        .padding(8)
        .background(.red.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 6) {
            Picker(tr("ภาษา", "Language"), selection: Binding(
                get: { monitor.language },
                set: { monitor.language = $0 })) {
                ForEach(AppLanguage.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.menu)
            Toggle(tr("ปิดเครื่องอัตโนมัติเมื่อแบตต่ำ", "Shut down Mac on low battery"), isOn: $monitor.autoShutdown)
            if monitor.autoShutdown {
                Stepper(tr("เมื่อแบตเหลือ \(monitor.shutdownPercent)%", "At \(monitor.shutdownPercent)% battery"),
                        value: $monitor.shutdownPercent, in: 5...80, step: 5)
                    .font(.callout)
                    .padding(.leading, 20)
            }
            Toggle(tr("แสดง % บนแถบเมนู", "Show % in menu bar"), isOn: $monitor.showPercentInMenuBar)
            Toggle(tr("เปิดแอปเมื่อเข้าสู่ระบบ", "Open at login"), isOn: Binding(
                get: { monitor.launchAtLogin },
                set: { monitor.setLaunchAtLogin($0) }))
        }
        .toggleStyle(.switch)
        .controlSize(.small)
    }

    private var footer: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                if let t = monitor.lastUpdate {
                    Text(tr("อัปเดต", "Updated") + " " + t.formatted(Date.FormatStyle(date: .omitted, time: .standard, locale: monitor.language.locale, calendar: monitor.language.calendar)))
                }
                Text(Self.versionText)
            }
            .font(.caption).foregroundStyle(.secondary)
            Spacer()
            Button(tr("ออก", "Quit")) { NSApplication.shared.terminate(nil) }
                .controlSize(.small)
        }
    }

    /// "UPSBar 1.0.0 (5)" from the bundle's Info.plist (set by build.sh from VERSION).
    static let versionText: String = {
        let info = Bundle.main.infoDictionary ?? [:]
        let v = info["CFBundleShortVersionString"] as? String ?? "?"
        let b = info["CFBundleVersion"] as? String ?? "?"
        return "UPSBar \(v) (\(b))"
    }()

    private func formatRuntime(_ seconds: Double) -> String {
        let m = Int(seconds) / 60, s = Int(seconds) % 60
        return m >= 60 ? tr("\(m / 60) ชม. \(m % 60) นาที", "\(m / 60) h \(m % 60) min")
                        : tr("\(m) นาที \(s) วิ", "\(m) min \(s) s")
    }
}
