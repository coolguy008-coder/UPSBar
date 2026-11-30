import Foundation
import Darwin

/// Minimal client for the NUT network protocol (upsd, TCP 3493).
enum NUTError: Error, LocalizedError {
    case connect(String)
    case io(String)
    case server(String)
    case noUPS

    var errorDescription: String? {
        switch self {
        case .connect(let m): return tr("เชื่อมต่อ upsd ไม่ได้: ", "Can't connect to upsd: ") + m
        case .io(let m): return tr("อ่านข้อมูลไม่สำเร็จ: ", "Read failed: ") + m
        case .server(let m): return tr("upsd ตอบกลับว่า: ", "upsd replied: ") + m
        case .noUPS: return tr("ไม่พบ UPS ที่ตั้งค่าไว้ใน NUT (ups.conf)", "No UPS configured in NUT (ups.conf)")
        }
    }
}

/// One entry of `LIST UPS`.
struct NUTDevice: Hashable, Identifiable {
    let name: String
    let description: String
    var id: String { name }
    /// Description from ups.conf `desc`, or the section name when it has none.
    var label: String {
        let d = description.trimmingCharacters(in: .whitespaces)
        return d.isEmpty || d == "Unavailable" || d == "Description unavailable" ? name : d
    }
}

struct NUTClient {
    var host = "127.0.0.1"
    var port: UInt16 = 3493
    var timeout: TimeInterval = 3

    /// Every UPS that upsd serves (LIST UPS).
    func listUPS() throws -> [NUTDevice] {
        try request("LIST UPS", end: "END LIST UPS").compactMap { line in
            guard line.hasPrefix("UPS ") else { return nil }
            let rest = line.dropFirst(4)
            guard let space = rest.firstIndex(of: " ") else { return NUTDevice(name: String(rest), description: "") }
            return NUTDevice(name: String(rest[..<space]), description: unquote(rest[rest.index(after: space)...]))
        }
    }

    /// Every variable of `ups` as a dictionary (LIST VAR).
    func listVars(ups: String) throws -> [String: String] {
        var vars: [String: String] = [:]
        let prefix = "VAR \(ups) "
        for line in try request("LIST VAR \(ups)", end: "END LIST VAR \(ups)") where line.hasPrefix(prefix) {
            let rest = line.dropFirst(prefix.count)
            guard let space = rest.firstIndex(of: " ") else { continue }
            vars[String(rest[..<space])] = unquote(rest[rest.index(after: space)...])
        }
        return vars
    }

    private func unquote(_ s: Substring) -> String {
        var v = String(s)
        if v.hasPrefix("\"") && v.hasSuffix("\"") && v.count >= 2 { v = String(v.dropFirst().dropLast()) }
        return v.replacingOccurrences(of: "\\\"", with: "\"")
    }

    /// Sends one command and returns the response lines up to `end`.
    private func request(_ command: String, end: String) throws -> [Substring] {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { throw NUTError.connect(String(cString: strerror(errno))) }
        defer { close(fd) }

        var tv = timeval(tv_sec: Int(timeout), tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        var one: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int32>.size))

        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        inet_pton(AF_INET, host, &addr.sin_addr)
        let rc = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard rc == 0 else { throw NUTError.connect(String(cString: strerror(errno))) }

        let cmd = "\(command)\nLOGOUT\n"
        let sent = cmd.withCString { send(fd, $0, strlen($0), 0) }
        guard sent > 0 else { throw NUTError.io(String(cString: strerror(errno))) }

        var data = Data()
        var buf = [UInt8](repeating: 0, count: 4096)
        while true {
            let n = recv(fd, &buf, buf.count, 0)
            if n < 0 { throw NUTError.io(String(cString: strerror(errno))) }
            if n == 0 { break }
            data.append(buf, count: n)
            if let s = String(data: data, encoding: .utf8), s.contains(end) || s.hasPrefix("ERR") { break }
        }

        let lines = String(decoding: data, as: UTF8.self).split(separator: "\n")
        if let err = lines.first(where: { $0.hasPrefix("ERR") }) { throw NUTError.server(String(err.dropFirst(4))) }
        return lines
    }
}
