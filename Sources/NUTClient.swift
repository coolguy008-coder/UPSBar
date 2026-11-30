import Foundation
import Darwin

/// Minimal client for the NUT network protocol (upsd, TCP 3493).
enum NUTError: Error, LocalizedError {
    case connect(String)
    case io(String)
    case server(String)

    var errorDescription: String? {
        switch self {
        case .connect(let m): return "เชื่อมต่อ upsd ไม่ได้: \(m)"
        case .io(let m): return "อ่านข้อมูลไม่สำเร็จ: \(m)"
        case .server(let m): return "upsd ตอบกลับว่า: \(m)"
        }
    }
}

struct NUTClient {
    var host = "127.0.0.1"
    var port: UInt16 = 3493
    var timeout: TimeInterval = 3

    /// Returns every variable of `ups` as a dictionary (LIST VAR).
    func listVars(ups: String) throws -> [String: String] {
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

        let cmd = "LIST VAR \(ups)\nLOGOUT\n"
        let sent = cmd.withCString { send(fd, $0, strlen($0), 0) }
        guard sent > 0 else { throw NUTError.io(String(cString: strerror(errno))) }

        var data = Data()
        var buf = [UInt8](repeating: 0, count: 4096)
        let endMarker = "END LIST VAR \(ups)"
        while true {
            let n = recv(fd, &buf, buf.count, 0)
            if n < 0 { throw NUTError.io(String(cString: strerror(errno))) }
            if n == 0 { break }
            data.append(buf, count: n)
            if let s = String(data: data, encoding: .utf8),
               s.contains(endMarker) || s.hasPrefix("ERR") { break }
        }

        let text = String(decoding: data, as: UTF8.self)
        var vars: [String: String] = [:]
        for line in text.split(separator: "\n") {
            if line.hasPrefix("ERR") { throw NUTError.server(String(line.dropFirst(4))) }
            guard line.hasPrefix("VAR \(ups) ") else { continue }
            let rest = line.dropFirst("VAR \(ups) ".count)
            guard let space = rest.firstIndex(of: " ") else { continue }
            let key = String(rest[..<space])
            var value = String(rest[rest.index(after: space)...])
            if value.hasPrefix("\"") && value.hasSuffix("\"") && value.count >= 2 {
                value = String(value.dropFirst().dropLast())
            }
            vars[key] = value.replacingOccurrences(of: "\\\"", with: "\"")
        }
        return vars
    }
}
