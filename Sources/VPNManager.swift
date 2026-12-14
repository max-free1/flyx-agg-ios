import Foundation
import NetworkExtension

/// 管理 Packet Tunnel 扩展：把 sing-box 配置写进 App Group，再启动 VPN。
enum VPNManager {
    static let groupID = "group.com.flyx.agg"
    static let tunnelBundleID = "com.flyx.agg.tunnel"

    static func start(singboxConfig: String) async throws {
        let defaults = UserDefaults(suiteName: groupID)
        defaults?.set(singboxConfig, forKey: "singboxConfig")
        defaults?.synchronize()

        let managers = try await NETunnelProviderManager.loadAllFromPreferences()
        let manager = managers.first ?? NETunnelProviderManager()
        let proto = NETunnelProviderProtocol()
        proto.providerBundleIdentifier = tunnelBundleID
        proto.serverAddress = "flyx"
        manager.protocolConfiguration = proto
        manager.localizedDescription = "FlyxAgg"
        manager.isEnabled = true
        try await manager.saveToPreferences()
        try await manager.loadFromPreferences()
        try manager.connection.startVPNTunnel()
    }

    static func stop() async {
        let managers = try? await NETunnelProviderManager.loadAllFromPreferences()
        managers?.forEach { $0.connection.stopVPNTunnel() }
    }

    static func status() async -> NEVPNStatus {
        let managers = try? await NETunnelProviderManager.loadAllFromPreferences()
        return managers?.first?.connection.status ?? .invalid
    }

    static func isActive() async -> Bool {
        let managers = try? await NETunnelProviderManager.loadAllFromPreferences()
        return managers?.first?.connection.status == .connected
    }
}
