import Foundation

/// 面板 API：登录拿 token，同步融合入口（域名/端口/密钥/入口 IP）。
final class PanelAPI {
    struct Group: Decodable {
        struct Node: Decodable {
            let id: Int64
            let name: String?
            let ip: String?
            let mbps: Int?
            let online: Bool?
        }
        let id: String
        let name: String
        let domain: String?
        let port: Int
        let aggPort: Int
        let token: String?
        let entries: [Node]
        let relays: [Node]
        let entitled: Bool?
    }

    private(set) var baseURL: URL
    private(set) var token: String

    init(baseURL: URL, token: String) {
        self.baseURL = baseURL
        self.token = token
    }

    static func normalize(_ raw: String) -> URL? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.contains("://") { text = "http://" + text }
        guard let url = URL(string: text) else { return nil }
        return url
    }

    static func login(base: URL, username: String, password: String) async throws -> String {
        var req = URLRequest(url: base.appendingPathComponent("/api/v1/user/login"))
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: ["username": username, "password": password])
        let (data, response) = try await URLSession.shared.data(for: req)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        if let envelope = obj, let payload = envelope["data"] as? [String: Any],
           let token = payload["token"] as? String, !token.isEmpty {
            return token
        }
        let body = String(data: data.prefix(200), encoding: .utf8) ?? ""
        let msg = (obj?["msg"] as? String) ?? "登录失败 HTTP \(status) \(body)"
        throw NSError(domain: "flyx", code: 1, userInfo: [NSLocalizedDescriptionKey: msg])
    }

    func fetchGroups() async throws -> [Group] {
        var req = URLRequest(url: baseURL.appendingPathComponent("/api/v1/user/aggregate"))
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(token, forHTTPHeaderField: "Authorization")
        req.httpBody = Data("{}".utf8)
        let (data, response) = try await URLSession.shared.data(for: req)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard let envelope = obj, (envelope["code"] as? Int) == 0 else {
            let body = String(data: data.prefix(200), encoding: .utf8) ?? ""
            let msg = (obj?["msg"] as? String) ?? "同步失败 HTTP \(status) \(body)"
            throw NSError(domain: "flyx", code: 2, userInfo: [NSLocalizedDescriptionKey: msg])
        }
        let payload = envelope["data"] as? [String: Any] ?? [:]
        let raw = payload["groups"] as? [[String: Any]] ?? []
        let json = try JSONSerialization.data(withJSONObject: raw)
        return try JSONDecoder().decode([Group].self, from: json)
    }
}
