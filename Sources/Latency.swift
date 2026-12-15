import Foundation
import Network

/// 节点延迟：测到节点 server:port 的 TCP 握手时间（毫秒）。
enum NodeLatency {
    static func measure(host: String, port: Int, timeout: TimeInterval = 3) async -> Int? {
        await withCheckedContinuation { continuation in
            let started = Date()
            let connection = NWConnection(host: NWEndpoint.Host(host),
                                          port: NWEndpoint.Port(rawValue: UInt16(port)) ?? 0,
                                          using: .tcp)
            var done = false
            func finish(_ value: Int?) {
                guard !done else { return }
                done = true
                connection.cancel()
                continuation.resume(returning: value)
            }
            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    finish(Int(Date().timeIntervalSince(started) * 1000))
                case .failed, .cancelled:
                    finish(nil)
                default:
                    break
                }
            }
            connection.start(queue: .global())
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout) { finish(nil) }
        }
    }
}
