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
    nonisolated static let upsName = "zircon"
    static let pollInterval: TimeInterval = 3
    static let shutdownCountdown = 60

    @Published private(set) var snapshot: UPSSnapshot?
    @Published private(set) var lastError: String?
    @Published private(set) var lastUpdate: Date?
    @Published private(set) var shutdownIn: Int?

    @AppStorage("autoShutdown") var autoShutdown = false
    @AppStorage("shutdownPercent") var shutdownPercent = 20
    @AppStorage("showPercentInMenuBar") var showPercentInMenuBar = true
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

    init() {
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
        case .unknown: return "กำลังตรวจสอบ…"
        case .disconnected: return "ติดต่อ UPS ไม่ได้"
        case .online: return "ใช้ไฟบ้าน"
        case .onBattery: return "ไฟดับ — ใช้แบตเตอรี่"
        case .lowBattery: return "แบตเตอรี่ใกล้หมด!"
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

    // MARK: Polling

    func poll() {
        let client = self.client
        Task.detached {
            do {
                let vars = try client.listVars(ups: Self.upsName)
                await self.apply(.success(vars))
            } catch {
                await self.apply(.failure(error))
            }
        }
    }

    private func apply(_ result: Result<[String: String], Error>) {
        switch result {
        case .success(let vars):
            snapshot = UPSSnapshot(vars: vars)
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
        let charge = snapshot?.charge.map { " (แบต \(Int($0))%)" } ?? ""
        switch now {
        case .onBattery where previous == .online || previous == .disconnected:
            notify("ไฟดับ", "UPS เปลี่ยนมาใช้แบตเตอรี่\(charge)")
        case .lowBattery:
            notify("แบตเตอรี่ UPS ใกล้หมด", "ควรบันทึกงานและปิดเครื่อง\(charge)")
        case .online where previous == .onBattery || previous == .lowBattery:
            notify("ไฟกลับมาแล้ว", "UPS กลับมาใช้ไฟบ้าน\(charge)")
        case .disconnected:
            notify("ติดต่อ UPS ไม่ได้", lastError ?? "")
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
            notify("จะปิดเครื่องใน \(Self.shutdownCountdown) วินาที",
                   "แบต UPS ต่ำ — เปิดเมนู UPS แล้วกด \"ยกเลิก\" หากไม่ต้องการปิด")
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
