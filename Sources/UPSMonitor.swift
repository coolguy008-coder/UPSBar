import Foundation
import SwiftUI
import UserNotifications
import ServiceManagement

struct UPSSnapshot {
    var vars: [String: String]

    var flags: Set<String> { Set((vars["ups.status"] ?? "").split(separator: " ").map(String.init)) }
    var onLine: Bool { flags.contains("OL") }
    var onBattery: Bool { flags.contains("OB") }
    var lowBattery: Bool { flags.contains("LB") }

    func double(_ key: String) -> Double? { vars[key].flatMap(Double.init) }
    var charge: Double? { double("battery.charge") }
    var load: Double? { double("ups.load") }
    var runtime: Double? { double("battery.runtime") }

    /// Runtime estimate from the driver's `runtimecal` (r100,100,r50,50), used
    /// when NUT doesn't publish battery.runtime (it only does on battery).
    /// Same power-law model as nutdrv_qx: t = r100 * (100/load)^n * charge.
    var estimatedRuntime: Double? {
        guard let cal = vars["driver.parameter.runtimecal"] else { return nil }
        let p = cal.split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        guard p.count == 4, p[0] > 0, p[2] > 0, p[1] > p[3], p[3] > 0 else { return nil }
        let n = log(p[2] / p[0]) / log(p[1] / p[3])
        let l = max(load ?? 10, 1)
        return p[0] * pow(p[1] / l, n) * ((charge ?? 100) / 100)
    }
}

enum PowerState: Equatable {
    case unknown, disconnected, online, onBattery, lowBattery
}

@MainActor
final class UPSMonitor: ObservableObject {
    static let pollInterval: TimeInterval = 3
    static let discoveryInterval: TimeInterval = 30
    static let shutdownCountdown = 60

    @Published private(set) var snapshot: UPSSnapshot?
    @Published private(set) var lastError: String?
    @Published private(set) var lastUpdate: Date?
    @Published private(set) var shutdownIn: Int?
    /// UPS units upsd serves, and the one being shown.
    @Published private(set) var devices: [NUTDevice] = []
    @Published private(set) var currentUPS: String?
    /// The user's pick; empty = first UPS found.
    @AppStorage("selectedUPS") private var selectedUPS = ""

    @AppStorage("autoShutdown") var autoShutdown = false
    @AppStorage("shutdownPercent") var shutdownPercent = 20
    @AppStorage("showPercentInMenuBar") var showPercentInMenuBar = true
    @AppStorage(AppLanguage.defaultsKey) private var languageRaw = AppLanguage.system.rawValue
    var language: AppLanguage {
        get { AppLanguage(rawValue: languageRaw) ?? .system }
        set { languageRaw = newValue.rawValue }
    }
    @AppStorage("batteryInstalledAt") private var batteryInstalledAt: Double = 0
    @Published var confirmingBatteryReset = false
    @Published private(set) var launchAtLogin = SMAppService.mainApp.status == .enabled

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {}
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    private var previous: PowerState = .unknown
    private var timer: Timer?
    private var countdownTimer: Timer?
    private let client = NUTClient()
    private var lastDiscovery: Date?

    init() {
        if batteryInstalledAt == 0 { batteryInstalledAt = Calendar.current.startOfDay(for: Date()).timeIntervalSince1970 }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        poll()
        timer = Timer.scheduledTimer(withTimeInterval: Self.pollInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.poll() }
        }
    }

    var state: PowerState {
        guard let s = snapshot else { return lastError == nil ? .unknown : .disconnected }
        if s.lowBattery { return .lowBattery }
        if s.onBattery { return .onBattery }
        if s.onLine { return .online }
        return .unknown
    }

    // MARK: Identity

    var modelName: String {
        let v = snapshot?.vars ?? [:]
        let parts = [v["device.mfr"], v["device.model"] ?? v["ups.model"]].compactMap { $0 }
        if !parts.isEmpty { return parts.joined(separator: " ") }
        return devices.first { $0.name == currentUPS }?.label ?? currentUPS ?? "UPS"
    }

    var ratingText: String? {
        let v = snapshot?.vars ?? [:]
        let parts = [v["ups.power.nominal"].map { "\($0) VA" }, v["ups.realpower.nominal"].map { "\($0) W" }]
            .compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " / ")
    }

    // MARK: Battery age

    var batteryInstalled: Date {
        get { Date(timeIntervalSince1970: batteryInstalledAt) }
        set {
            batteryInstalledAt = Calendar.current.startOfDay(for: newValue).timeIntervalSince1970
            objectWillChange.send()
        }
    }

    var batteryAgeText: String {
        let cal = Calendar.current
        let c = cal.dateComponents([.year, .month, .day],
                                   from: cal.startOfDay(for: batteryInstalled),
                                   to: cal.startOfDay(for: Date()))
        let y = c.year ?? 0, m = c.month ?? 0, d = c.day ?? 0
        var parts: [String] = []
        if y > 0 { parts.append(tr("\(y) ปี", y == 1 ? "1 year" : "\(y) years")) }
        if m > 0 { parts.append(tr("\(m) เดือน", m == 1 ? "1 month" : "\(m) months")) }
        if d > 0 || parts.isEmpty { parts.append(tr("\(d) วัน", d == 1 ? "1 day" : "\(d) days")) }
        return parts.joined(separator: " ")
    }

    func resetBatteryAge() {
        batteryInstalled = Date()
        confirmingBatteryReset = false
    }

    // MARK: Menu bar appearance

    var symbolName: String {
        switch state {
        case .unknown: return "questionmark.circle"
        case .disconnected: return "exclamationmark.triangle"
        case .lowBattery: return "battery.0percent"
        case .online:
            return (snapshot?.flags.contains("CHRG") ?? false) || (snapshot?.charge ?? 100) < 98
                ? "battery.100percent.bolt" : "powerplug.fill"
        case .onBattery:
            let c = snapshot?.charge ?? 50
            switch c {
            case 88...: return "battery.100percent"
            case 63..<88: return "battery.75percent"
            case 38..<63: return "battery.50percent"
            case 13..<38: return "battery.25percent"
            default: return "battery.0percent"
            }
        }
    }

    var menuBarText: String? {
        guard showPercentInMenuBar, let c = snapshot?.charge else { return nil }
        return "\(Int(c))%"
    }

    var stateText: String {
        switch state {
        case .unknown: return tr("กำลังตรวจสอบ…", "Checking…")
        case .disconnected: return tr("ติดต่อ UPS ไม่ได้", "UPS not reachable")
        case .online: return tr("ใช้ไฟบ้าน", "On mains power")
        case .onBattery: return tr("ไฟดับ — ใช้แบตเตอรี่", "Power out — on battery")
        case .lowBattery: return tr("แบตเตอรี่ใกล้หมด!", "Battery low!")
        }
    }

    var stateColor: Color {
        switch state {
        case .online: return .green
        case .onBattery: return .orange
        case .lowBattery, .disconnected: return .red
        case .unknown: return .secondary
        }
    }

    // MARK: UPS selection

    func select(_ name: String) {
        guard name != currentUPS else { return }
        selectedUPS = name
        currentUPS = name
        snapshot = nil
        previous = .unknown // no "power" notifications for the switch itself
        poll()
    }

    // MARK: Polling

    private struct PollResult: Sendable {
        var devices: [NUTDevice]?
        var ups: String
        var vars: [String: String]
    }

    func poll() {
        let client = self.client
        // Re-list UPS units on start, every 30 s, and after an error.
        let discover = currentUPS == nil || lastError != nil
            || lastDiscovery.map { Date().timeIntervalSince($0) > Self.discoveryInterval } ?? true
        let wanted = selectedUPS.isEmpty ? currentUPS : selectedUPS
        let known = currentUPS
        Task.detached {
            do {
                var found: [NUTDevice]?
                var ups = known
                if discover {
                    let list = try client.listUPS()
                    found = list
                    ups = list.first { $0.name == wanted }?.name ?? list.first?.name
                }
                guard let ups else { throw NUTError.noUPS }
                let vars = try client.listVars(ups: ups)
                await self.apply(.success(PollResult(devices: found, ups: ups, vars: vars)))
            } catch {
                await self.apply(.failure(error))
            }
        }
    }

    private func apply(_ result: Result<PollResult, Error>) {
        switch result {
        case .success(let r):
            // Drop a reply for the previous UPS that was in flight when the user switched.
            if !selectedUPS.isEmpty, r.ups != selectedUPS,
               (r.devices ?? devices).contains(where: { $0.name == selectedUPS }) { return }
            if let d = r.devices { devices = d; lastDiscovery = Date() }
            if currentUPS != r.ups {
                if currentUPS != nil { previous = .unknown }
                currentUPS = r.ups
            }
            snapshot = UPSSnapshot(vars: r.vars)
            lastError = nil
            lastUpdate = Date()
        case .failure(let err):
            snapshot = nil
            lastError = err.localizedDescription
        }
        handleTransition()
        evaluateShutdown()
    }

    private func handleTransition() {
        let now = state
        defer { previous = now }
        guard previous != .unknown, now != previous else { return }
        let charge = snapshot?.charge.map { tr(" (แบต \(Int($0))%)", " (battery \(Int($0))%)") } ?? ""
        switch now {
        case .onBattery where previous == .online || previous == .disconnected:
            notify(tr("ไฟดับ", "Power outage"), tr("UPS เปลี่ยนมาใช้แบตเตอรี่", "UPS switched to battery") + charge)
        case .lowBattery:
            notify(tr("แบตเตอรี่ UPS ใกล้หมด", "UPS battery low"), tr("ควรบันทึกงานและปิดเครื่อง", "Save your work and shut down") + charge)
        case .online where previous == .onBattery || previous == .lowBattery:
            notify(tr("ไฟกลับมาแล้ว", "Power restored"), tr("UPS กลับมาใช้ไฟบ้าน", "UPS is back on mains power") + charge)
        case .disconnected:
            notify(tr("ติดต่อ UPS ไม่ได้", "UPS not reachable"), lastError ?? "")
        default: break
        }
    }

    // MARK: Auto shutdown

    private var shouldShutDown: Bool {
        guard autoShutdown, let s = snapshot, s.onBattery else { return false }
        if s.lowBattery { return true }
        if let c = s.charge, c <= Double(shutdownPercent) { return true }
        return false
    }

    private func evaluateShutdown() {
        if shouldShutDown {
            guard shutdownIn == nil else { return }
            shutdownIn = Self.shutdownCountdown
            notify(tr("จะปิดเครื่องใน \(Self.shutdownCountdown) วินาที", "Shutting down in \(Self.shutdownCountdown) seconds"),
                   tr("แบต UPS ต่ำ — เปิดเมนู UPS แล้วกด \"ยกเลิก\" หากไม่ต้องการปิด",
                      "UPS battery low — open the UPS menu and click \"Cancel\" to stop it"))
            countdownTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.tick() }
            }
        } else if shutdownIn != nil {
            cancelShutdown() // power came back or setting turned off
        }
    }

    private func tick() {
        guard let left = shutdownIn else { return }
        if left <= 1 {
            countdownTimer?.invalidate(); countdownTimer = nil
            shutdownIn = nil
            shutDownMac()
        } else {
            shutdownIn = left - 1
        }
    }

    func cancelShutdown() {
        countdownTimer?.invalidate(); countdownTimer = nil
        shutdownIn = nil
        // Don't re-arm until the user re-enables or conditions reset.
        if shouldShutDown { autoShutdown = false }
    }

    private func shutDownMac() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = ["-e", "tell application \"System Events\" to shut down"]
        try? p.run()
    }

    private func notify(_ title: String, _ body: String) {
        let c = UNMutableNotificationContent()
        c.title = title
        c.body = body
        c.sound = .default
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil))
    }
}
