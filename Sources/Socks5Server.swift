import Foundation
import Network

/// 本地 SOCKS5 服务：应用/Shadowrocket 把代理指向 127.0.0.1:1080 后，
/// 每条连接都会被拆到多台入口再由出口重组。
final class Socks5Server {
    private var listener: NWListener?
    private let port: UInt16
    private let entries: [String]
    private let token: String
    private let log: (String) -> Void
    private let fixedEndpoint: String?

    init(port: UInt16, entries: [String], token: String, fixedEndpoint: String? = nil, log: @escaping (String) -> Void) {
        self.port = port
        self.entries = entries
        self.token = token
        self.fixedEndpoint = fixedEndpoint
        self.log = log
    }

    func start() throws {
        let params = NWParameters.tcp
        params.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port)!)
        let listener = try NWListener(using: params)
        listener.newConnectionHandler = { [weak self] conn in
            self?.handle(conn)
        }
        listener.stateUpdateHandler = { [weak self] state in
            if case .ready = state { self?.log("SOCKS5 已监听 127.0.0.1:\(self?.port ?? 0)") }
        }
        listener.start(queue: .global())
        self.listener = listener
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }

    private func handle(_ conn: NWConnection) {
        let session = SocksConnection(conn: conn, entries: entries, token: token, fixedEndpoint: fixedEndpoint, log: log)
        session.start()
    }
}

private final class SocksConnection {
    private let conn: NWConnection
    private let entries: [String]
    private let token: String
    private let log: (String) -> Void
    private let fixedEndpoint: String?
    private var buffer = Data()
    private var stage = 0
    private var agg: AggSession?

    init(conn: NWConnection, entries: [String], token: String, fixedEndpoint: String?, log: @escaping (String) -> Void) {
        self.conn = conn
        self.entries = entries
        self.token = token
        self.fixedEndpoint = fixedEndpoint
        self.log = log
    }

    func start() {
        conn.stateUpdateHandler = { [weak self] state in
            if case .failed = state { self?.conn.cancel() }
            if case .cancelled = state { self?.agg?.close() }
        }
        conn.start(queue: .global())
        receive()
    }

    private func receive() {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 16 * 1024) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let data, !data.isEmpty {
                self.buffer.append(data)
                self.parse()
            }
            if isComplete || error != nil {
                self.agg?.close()
                self.conn.cancel()
                return
            }
            if self.stage < 2 { self.receive() }
        }
    }

    private func parse() {
        if stage == 0 {
            guard buffer.count >= 2 else { return }
            let count = Int(buffer[buffer.startIndex + 1])
            guard buffer.count >= 2 + count else { return }
            buffer.removeFirst(2 + count)
            conn.send(content: Data([5, 0]), completion: .contentProcessed { _ in })
            stage = 1
        }
        if stage == 1 {
            guard buffer.count >= 4 else { return }
            let ver = buffer[buffer.startIndex]
            let cmd = buffer[buffer.startIndex + 1]
            let atyp = buffer[buffer.startIndex + 3]
            guard ver == 5, cmd == 1 else { replyFailure(); return }
            var needed = 4
            var host = ""
            if atyp == 1 {
                needed += 4
                guard buffer.count >= needed + 2 else { return }
                let ip = buffer.subdata(in: (buffer.startIndex + 4)..<(buffer.startIndex + 8))
                host = ip.map { String($0) }.joined(separator: ".")
            } else if atyp == 3 {
                guard buffer.count >= 5 else { return }
                let len = Int(buffer[buffer.startIndex + 4])
                needed += 1 + len
                guard buffer.count >= needed + 2 else { return }
                let name = buffer.subdata(in: (buffer.startIndex + 5)..<(buffer.startIndex + 5 + len))
                host = String(data: name, encoding: .utf8) ?? ""
            } else if atyp == 4 {
                needed += 16
                guard buffer.count >= needed + 2 else { return }
                let ip = buffer.subdata(in: (buffer.startIndex + 4)..<(buffer.startIndex + 20))
                host = ip.withUnsafeBytes { raw -> String in
                    let ptr = raw.bindMemory(to: UInt8.self)
                    var parts: [String] = []
                    for i in stride(from: 0, to: 16, by: 2) {
                        parts.append(String(format: "%x", (UInt16(ptr[i]) << 8) | UInt16(ptr[i + 1])))
                    }
                    return "[" + parts.joined(separator: ":") + "]"
                }
            } else {
                replyFailure(); return
            }
            let portOffset = needed
            guard buffer.count >= portOffset + 2 else { return }
            let p1 = UInt16(buffer[buffer.startIndex + portOffset])
            let p2 = UInt16(buffer[buffer.startIndex + portOffset + 1])
            let port = (p1 << 8) | p2
            buffer.removeFirst(portOffset + 2)
            stage = 2
            connect(host: host, port: port)
        }
    }

    private func connect(host: String, port: UInt16) {
        let target = fixedEndpoint ?? "\(host):\(port)"
        if entries.isEmpty {
            connectDirect(target: target)
            return
        }
        do {
            let agg = try AggSession(entries: entries, token: token, target: target, onData: { [weak self] data in
                self?.conn.send(content: data, completion: .contentProcessed { _ in })
            }, onClose: { [weak self] in
                self?.conn.cancel()
            })
            self.agg = agg
            conn.send(content: Data([5, 0, 0, 1, 0, 0, 0, 0, 0, 0]), completion: .contentProcessed { _ in })
            log("连接 \(target)，经 \(entries.count) 条入口聚合")
            pump()
        } catch {
            log("聚合会话失败: \(error)")
            replyFailure()
        }
    }

    private func connectDirect(target: String) {
        let parts = target.split(separator: ":")
        guard parts.count == 2, let p = UInt16(parts[1]) else {
            replyFailure()
            return
        }
        let host = NWEndpoint.Host(String(parts[0]))
        let direct = NWConnection(host: host, port: NWEndpoint.Port(rawValue: p)!, using: .tcp)
        direct.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .ready:
                self.conn.send(content: Data([5, 0, 0, 1, 0, 0, 0, 0, 0, 0]), completion: .contentProcessed { _ in })
                self.log("直连 \(target)")
                self.pipe(local: self.conn, remote: direct)
            case .failed, .cancelled:
                self.replyFailure()
            default:
                break
            }
        }
        direct.start(queue: .global())
    }

    private func pipe(local: NWConnection, remote: NWConnection) {
        func copy(from: NWConnection, to: NWConnection) {
            from.receive(minimumIncompleteLength: 1, maximumLength: 32 * 1024) { data, _, isComplete, error in
                if let data, !data.isEmpty { to.send(content: data, completion: .contentProcessed { _ in }) }
                if isComplete || error != nil {
                    from.cancel(); to.cancel(); return
                }
                copy(from: from, to: to)
            }
        }
        copy(from: local, to: remote)
        copy(from: remote, to: local)
    }

    private func pump() {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 32 * 1024) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let data, !data.isEmpty { self.agg?.send(data) }
            if isComplete || error != nil {
                self.agg?.close()
                self.conn.cancel()
                return
            }
            self.pump()
        }
    }

    private func replyFailure() {
        conn.send(content: Data([5, 1, 0, 1, 0, 0, 0, 0, 0, 0]), completion: .contentProcessed { _ in
            self.conn.cancel()
        })
    }
}
