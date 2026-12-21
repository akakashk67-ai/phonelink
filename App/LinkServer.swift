import Foundation
import Network

struct LocalAddress: Identifiable {
    let id = UUID()
    let interface: String
    let ip: String
}

/// Tiny HTTP server. Step 0: answers every request with a "PhoneLink OK" page
/// so we can prove the Android phone can reach the iPhone.
final class LinkServer: ObservableObject {
    @Published var status = "Starting..."
    @Published var addresses: [LocalAddress] = []
    @Published var requestCount = 0
    @Published var lastRequest = "-"
    @Published var port: UInt16

    private var listener: NWListener?
    private let queue = DispatchQueue(label: "phonelink.server")

    init() {
        let saved = UserDefaults.standard.integer(forKey: "port")
        port = (1024...65535).contains(saved) ? UInt16(saved) : 8080
        start()
    }

    func apply(port newPort: Int) {
        guard (1024...65535).contains(newPort) else {
            status = "Port must be between 1024 and 65535"
            return
        }
        port = UInt16(newPort)
        UserDefaults.standard.set(newPort, forKey: "port")
        start()
    }

    func start() {
        listener?.cancel()
        listener = nil
        addresses = LinkServer.localIPv4Addresses()

        guard let nwPort = NWEndpoint.Port(rawValue: port) else {
            status = "Invalid port"
            return
        }
        let currentPort = port
        do {
            let l = try NWListener(using: .tcp, on: nwPort)
            // Advertising via Bonjour also makes iOS show the Local Network permission prompt at launch.
            l.service = NWListener.Service(name: "PhoneLink", type: "_http._tcp")
            l.stateUpdateHandler = { [weak self] state in
                DispatchQueue.main.async {
                    switch state {
                    case .ready: self?.status = "Listening on port \(currentPort)"
                    case .failed(let e): self?.status = "Failed: \(e)"
                    case .waiting(let e): self?.status = "Waiting: \(e)"
                    default: break
                    }
                }
            }
            l.newConnectionHandler = { [weak self] conn in self?.handle(conn) }
            l.start(queue: queue)
            listener = l
        } catch {
            status = "Error: \(error)"
        }
    }

    private func handle(_ conn: NWConnection) {
        conn.start(queue: queue)
        conn.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [weak self] data, _, _, _ in
            var line = ""
            if let d = data, let s = String(data: d, encoding: .utf8) {
                line = s.components(separatedBy: "\r\n").first ?? ""
            }
            DispatchQueue.main.async {
                self?.requestCount += 1
                self?.lastRequest = line
            }
            let safe = line
                .replacingOccurrences(of: "&", with: "&amp;")
                .replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;")
            let html = "<!doctype html><meta name='viewport' content='width=device-width,initial-scale=1'>"
                + "<h1>PhoneLink OK</h1><p>Your Android reached the iPhone.</p><p>Request: \(safe)</p>"
            let body = Data(html.utf8)
            let head = "HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n"
            conn.send(content: Data(head.utf8) + body, completion: .contentProcessed { _ in conn.cancel() })
        }
    }

    static func localIPv4Addresses() -> [LocalAddress] {
        var result: [LocalAddress] = []
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return [] }
        defer { freeifaddrs(ifaddr) }
        for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let i = ptr.pointee
            guard let sa = i.ifa_addr, sa.pointee.sa_family == UInt8(AF_INET) else { continue }
            let flags = Int32(i.ifa_flags)
            guard (flags & IFF_UP) != 0, (flags & IFF_LOOPBACK) == 0 else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            getnameinfo(sa, socklen_t(sa.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST)
            result.append(LocalAddress(interface: String(cString: i.ifa_name), ip: String(cString: host)))
        }
        return result
    }
}
