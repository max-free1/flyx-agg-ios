import Foundation
import Libbox

/// 用 sing-box 内核（Libbox）跑订阅节点：本地 mixed 入站 + 订阅出站。
final class ProxyCore {
    private var service: LibboxBoxService?
    private let bridge = PlatformBridge()

    var isRunning: Bool { service != nil }

    func start(singboxConfig: String) throws {
        var error: NSError?
        guard let service = LibboxNewService(singboxConfig, bridge, &error) else {
            throw error ?? NSError(domain: "flyx.core", code: 1, userInfo: [NSLocalizedDescriptionKey: "内核创建失败"])
        }
        var startError: NSError?
        if !service.start(&startError) {
            throw startError ?? NSError(domain: "flyx.core", code: 2, userInfo: [NSLocalizedDescriptionKey: "内核启动失败"])
        }
        self.service = service
    }

    func stop() {
        _ = service?.close(nil)
        service = nil
    }

    /// 把解析出来的节点拼成 sing-box 配置；本地开 mixed(SOCKS+HTTP) 入站。
    static func buildConfig(nodes: [ProxyNode], port: Int) -> String {
        var outbounds: [[String: Any]] = []
        for node in nodes {
            guard let raw = node.raw else { continue }
            var item: [String: Any] = ["tag": node.name, "server": node.server, "server_port": node.port]
            switch node.type.lowercased() {
            case "vless": item["type"] = "vless"
            case "vmess": item["type"] = "vmess"
            case "trojan": item["type"] = "trojan"
            case "ss", "shadowsocks": item["type"] = "shadowsocks"
            case "hysteria2", "hy2": item["type"] = "hysteria2"
            case "tuic": item["type"] = "tuic"
            default: item["type"] = "shadowsocks"
            }
            if let userInfo = userInfo(from: raw), !userInfo.isEmpty {
                item.merge(userInfo) { _, new in new }
            }
            outbounds.append(item)
        }
        if outbounds.isEmpty {
            outbounds = [["type": "direct", "tag": "direct"]]
        }
        let config: [String: Any] = [
            "log": ["level": "info"],
            "inbounds": [[
                "type": "mixed",
                "tag": "mixed-in",
                "listen": "127.0.0.1",
                "listen_port": port,
            ]],
            "outbounds": outbounds,
        ]
        let data = (try? JSONSerialization.data(withJSONObject: config, options: [.prettyPrinted])) ?? Data("{}".utf8)
        return String(data: data, encoding: .utf8) ?? "{}"
    }

    /// 从 vless/trojan/ss 链接里取出 uuid/密码等字段（够跑通常见协议）。
    private static func userInfo(from raw: String) -> [String: Any]? {
        guard let range = raw.range(of: "://") else { return nil }
        let scheme = String(raw[raw.startIndex..<range.lowerBound]).lowercased()
        var rest = String(raw[range.upperBound...])
        if let hash = rest.firstIndex(of: "#") { rest = String(rest[..<hash]) }
        var query: [String: String] = [:]
        if let q = rest.firstIndex(of: "?") {
            let qs = String(rest[rest.index(after: q)...])
            rest = String(rest[..<q])
            for pair in qs.split(separator: "&") {
                let kv = pair.split(separator: "=", maxSplits: 1)
                if kv.count == 2 { query[String(kv[0])] = String(kv[1]).removingPercentEncoding ?? String(kv[1]) }
            }
        }
        if scheme == "vless" || scheme == "trojan" {
            guard let at = rest.lastIndex(of: "@") else { return nil }
            let user = String(rest[..<at])
            var info: [String: Any] = [:]
            if scheme == "vless" { info["uuid"] = user } else { info["password"] = user }
            if let sni = query["sni"] { info["tls"] = ["enabled": true, "server_name": sni] }
            if let type = query["type"], type != "tcp" { info["transport"] = ["type": type] }
            return info
        }
        return nil
    }
}

/// Libbox 需要的平台接口；非 TUN 模式大多用不到，返回安全默认值。
final class PlatformBridge: NSObject, LibboxPlatformInterface {
    func autoDetectInterfaceControl(_ fd: Int32) throws {}
    func clearDNSCache() {}
    func closeDefaultInterfaceMonitor(_ listener: LibboxInterfaceUpdateListener?) throws {}
    func findConnectionOwner(_ ipProtocol: Int32, sourceAddress: String?, sourcePort: Int32, destinationAddress: String?, destinationPort: Int32) throws -> Int32 { 0 }
    func getInterfaces() throws -> LibboxNetworkInterfaceIterator? { nil }
    func includeAllNetworks() -> Bool { false }
    func localDNSTransport() -> LibboxLocalDNSTransport? { nil }
    func openTun(_ options: LibboxTunOptions?) throws -> Int32 { throw NSError(domain: "flyx.core", code: 3, userInfo: [NSLocalizedDescriptionKey: "TUN 模式未启用"]) }
    func packageNameByUid(_ uid: Int32) throws -> String { "" }
    func readWIFIState() -> LibboxWIFIState? { nil }
    func sendNotification(_ notification: LibboxNotification?) throws {}
    func startDefaultInterfaceMonitor(_ listener: LibboxInterfaceUpdateListener?) throws {}
    func systemCertificates() -> LibboxStringIterator? { nil }
    func uidByPackageName(_ packageName: String?) throws -> Int32 { 0 }
    func underNetworkExtension() -> Bool { false }
    func usePlatformAutoDetectInterfaceControl() -> Bool { false }
    func useProcFS() -> Bool { false }
    func writeLog(_ message: String?) {}
}
