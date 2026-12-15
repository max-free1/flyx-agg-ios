import Foundation
import NetworkExtension
import Libbox

/// 全局代理：Packet Tunnel 接管全部流量，交给 sing-box 的 TUN 入站。
final class PacketTunnelProvider: NEPacketTunnelProvider {
    private var service: LibboxBoxService?
    private let bridge = FLXTunnelBridge()
    private var utun: Int32 = -1
    private var lastError = ""

    override func startTunnel(options: [String: NSObject]?, completionHandler: @escaping (Error?) -> Void) {
        Task {
            do {
                try await setUpTunnel(options: options)
                completionHandler(nil)
            } catch {
                completionHandler(error)
            }
        }
    }

    private func setUpTunnel(options: [String: NSObject]?) async throws {
        let proto = protocolConfiguration as? NETunnelProviderProtocol
        let config = (proto?.providerConfiguration?["singboxConfig"] as? String) ?? ""
        let mode = (proto?.providerConfiguration?["mode"] as? String) ?? "proxy"
        guard !config.isEmpty else {
            throw NSError(domain: "flyx.tunnel", code: 1, userInfo: [NSLocalizedDescriptionKey: "没有下发配置"])
        }
        bridge.provider = self
        if mode == "proxy" {
            // 兼容模式：不接管路由，把系统 HTTP/HTTPS 代理指到扩展内的 mixed 入站。
            let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: "127.0.0.1")
            let proxy = NEProxySettings()
            let server = NEProxyServer(address: "127.0.0.1", port: 7899)
            proxy.httpServer = server
            proxy.httpsServer = server
            proxy.httpEnabled = true
            proxy.httpsEnabled = true
            proxy.matchDomains = [""]
            settings.proxySettings = proxy
            try await setTunnelNetworkSettings(settings)
        } else {
            // TUN 模式：设置由 openTun 回调按 libbox 参数来完成，这里只准备备用 utun。
            utun = openUtun()
            bridge.utunFD = utun
        }
        var createError: NSError?
        guard let service = LibboxNewService(config, bridge, &createError) else {
            throw createError ?? NSError(domain: "flyx.tunnel", code: 2, userInfo: [NSLocalizedDescriptionKey: "内核创建失败"])
        }
        do {
            try service.start()
            self.service = service
            lastError = ""
        } catch {
            lastError = error.localizedDescription
            throw error
        }
    }

    override func handleAppMessage(_ messageData: Data, completionHandler: ((Data?) -> Void)? = nil) {
        let payload = lastError.isEmpty ? "ok" : lastError
        completionHandler?(Data(payload.utf8))
    }

    override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        try? service?.close()
        service = nil
        if utun >= 0 { close(utun); utun = -1 }
        completionHandler()
    }

    private func teardown() {
        try? service?.close()
        service = nil
        if utun >= 0 { close(utun); utun = -1 }
    }

    private func applySettings() async throws {
        let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: "172.19.0.1")
        let ipv4 = NEIPv4Settings(addresses: ["172.19.0.1"], subnetMasks: ["255.255.255.252"])
        ipv4.includedRoutes = [NEIPv4Route.default()]
        settings.ipv4Settings = ipv4
        settings.dnsSettings = NEDNSSettings(servers: ["1.1.1.1", "8.8.8.8"])
        settings.mtu = 9000
        try await setTunnelNetworkSettings(settings)
    }
}
