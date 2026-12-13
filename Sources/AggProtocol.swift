import Foundation
import Network

/// 与 Go 版 flyx-agg 完全一致：magic + 16 字节会话 + index/count + target + token
struct AggHandshake {
    static let magic = Data("FLYXAGG1".utf8)
    var session = [UInt8](repeating: 0, count: 16)
    var index: UInt8 = 0
    var count: UInt8 = 1
    var target: String = ""
    var token: String = ""

    func encode() -> Data {
        var data = AggHandshake.magic
        data.append(contentsOf: session)
        data.append(index)
        data.append(count)
        let targetBytes = Array(target.utf8)
        var len = UInt16(targetBytes.count).bigEndian
        data.append(Data(bytes: &len, count: 2))
        data.append(contentsOf: targetBytes)
        let tokenBytes = Array(token.utf8)
        var tlen = UInt16(tokenBytes.count).bigEndian
        data.append(Data(bytes: &tlen, count: 2))
        data.append(contentsOf: tokenBytes)
        return data
    }
}

struct AggFrame {
    var seq: UInt64
    var payload: Data

    var encoded: Data {
        var data = Data()
        var s = seq.bigEndian
        var l = UInt32(payload.count).bigEndian
        data.append(Data(bytes: &s, count: 8))
        data.append(Data(bytes: &l, count: 4))
        data.append(payload)
        return data
    }
}

/// 增量解析帧，处理 TCP 粘包 / 半包。
final class FrameParser {
    private var buffer = Data()

    func append(_ data: Data) -> [AggFrame] {
        buffer.append(data)
        var frames: [AggFrame] = []
        while buffer.count >= 12 {
            let seq = buffer.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 0, as: UInt64.self).bigEndian }
            let size = Int(buffer.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 8, as: UInt32.self).bigEndian })
            if size > 512 * 1024 { buffer.removeAll(); break }
            guard buffer.count >= 12 + size else { break }
            let start = buffer.startIndex + 12
            let payload = buffer.subdata(in: start..<(start + size))
            buffer.removeFirst(12 + size)
            frames.append(AggFrame(seq: seq, payload: payload))
        }
        return frames
    }
}

/// 一条拆分流：把本地字节按顺序编号，轮流写到 N 条入口连接上，
/// 并把回来帧按序号重排后交给本地。
final class AggSession {
    private let queue = DispatchQueue(label: "flyx.agg.session")
    private var upstreams: [Upstream] = []
    private var pending: [UInt64: Data] = [:]
    private var nextExpected: UInt64 = 0
    private var nextSendSeq: UInt64 = 0
    private var roundRobin = 0
    private var closed = false
    private let onData: (Data) -> Void
    private let onClose: () -> Void

    init(entries: [String], token: String, target: String,
         onData: @escaping (Data) -> Void, onClose: @escaping () -> Void) throws {
        guard !entries.isEmpty else { throw AggError.noEntries }
        self.onData = onData
        self.onClose = onClose

        var sessionId = [UInt8](repeating: 0, count: 16)
        _ = SecRandomCopyBytes(kSecRandomDefault, 16, &sessionId)

        var built: [Upstream] = []
        for (index, entry) in entries.enumerated() {
            let parts = entry.split(separator: ":")
            guard parts.count == 2, let port = UInt16(parts[1]) else { throw AggError.badEntry(entry) }
            let host = NWEndpoint.Host(String(parts[0]))
            let conn = NWConnection(host: host, port: NWEndpoint.Port(rawValue: port)!, using: .tcp)
            var hs = AggHandshake()
            hs.session = sessionId
            hs.index = UInt8(index)
            hs.count = UInt8(entries.count)
            hs.target = target
            hs.token = token
            let up = Upstream(connection: conn, index: index, session: self)
            built.append(up)
            up.start()
            up.sendRaw(hs.encode())
        }
        upstreams = built
    }

    func send(_ data: Data) {
        queue.async {
            guard !self.closed, !self.upstreams.isEmpty else { return }
            let up = self.upstreams[self.roundRobin % self.upstreams.count]
            self.roundRobin += 1
            up.sendFrame(AggFrame(seq: self.nextSendSeq, payload: data))
            self.nextSendSeq += 1
        }
    }

    fileprivate func receive(_ frame: AggFrame) {
        queue.async {
            guard !self.closed else { return }
            if frame.seq < self.nextExpected { return }
            self.pending[frame.seq] = frame.payload
            while let payload = self.pending[self.nextExpected] {
                self.pending.removeValue(forKey: self.nextExpected)
                self.nextExpected += 1
                self.onData(payload)
            }
        }
    }

    fileprivate func upstreamClosed(_ up: Upstream) {
        queue.async {
            guard !self.closed else { return }
            if self.upstreams.allSatisfy({ $0.isClosed }) {
                self.close()
            }
        }
    }

    func close() {
        queue.async {
            guard !self.closed else { return }
            self.closed = true
            self.upstreams.forEach { $0.close() }
            self.onClose()
        }
    }
}

enum AggError: Error {
    case noEntries
    case badEntry(String)
}

final class Upstream {
    let connection: NWConnection
    let index: Int
    private weak var session: AggSession?
    private let parser = FrameParser()
    private let sendQueue = DispatchQueue(label: "flyx.agg.upstream")
    private(set) var isClosed = false

    init(connection: NWConnection, index: Int, session: AggSession) {
        self.connection = connection
        self.index = index
        self.session = session
    }

    func start() {
        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .failed, .cancelled:
                self?.markClosed()
            default:
                break
            }
        }
        connection.start(queue: sendQueue)
        receiveLoop()
    }

    func sendRaw(_ data: Data) {
        connection.send(content: data, completion: .contentProcessed { _ in })
    }

    func sendFrame(_ frame: AggFrame) {
        let data = frame.encoded
        connection.send(content: data, completion: .contentProcessed { _ in })
    }

    private func receiveLoop() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let data, !data.isEmpty {
                for frame in self.parser.append(data) {
                    self.session?.receive(frame)
                }
            }
            if isComplete || error != nil {
                self.markClosed()
                return
            }
            self.receiveLoop()
        }
    }

    private func markClosed() {
        guard !isClosed else { return }
        isClosed = true
        connection.cancel()
        session?.upstreamClosed(self)
    }

    func close() {
        if !isClosed {
            isClosed = true
            connection.cancel()
        }
    }
}
