import SwiftUI

struct ContentView: View {
    @AppStorage("panel.url") private var panelURL = ""
    @AppStorage("panel.token") private var panelToken = ""
    @AppStorage("agg.entries") private var entriesText = ""
    @AppStorage("agg.token") private var token = ""
    @AppStorage("agg.port") private var port = 1080

    @State private var username = ""
    @State private var password = ""
    @State private var groups: [PanelAPI.Group] = []
    @State private var selectedGroup = 0
    @State private var busy = false
    @State private var running = false
    @State private var logs: [String] = []
    @State private var testing = false
    @State private var speed = ""
    @State private var server: Socks5Server?
    @State private var subURL = ""
    @State private var subNodes: [ProxyNode] = []
    @State private var importing = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("订阅地址（任意机场 / sing-box / Clash / 节点列表）", text: $subURL)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                        .autocorrectionDisabled()
                    Button(importing ? "解析中…" : "导入订阅") { Task { await importSubscription() } }
                        .disabled(importing || subURL.isEmpty)
                    if !subNodes.isEmpty {
                        Text("共 \(subNodes.count) 个节点，按协议自动匹配内核").font(.footnote).foregroundStyle(.secondary)
                        ForEach(subNodes.prefix(30)) { node in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(node.name).font(.footnote)
                                    Text("\(node.server):\(node.port)").font(.caption2).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(node.type.uppercased()).font(.caption2).padding(.horizontal, 6).padding(.vertical, 2)
                                    .background(Color.secondary.opacity(0.15)).clipShape(Capsule())
                                Text(node.engine).font(.caption2).foregroundStyle(.blue)
                            }
                        }
                    }
                } header: {
                    Text("订阅导入")
                } footer: {
                    Text("协议自动匹配内核（sing-box / hysteria2 / xray）。全局代理需要 Network Extension 权限的付费证书，本版本提供本地 SOCKS5。")
                }

                Section("面板账号") {
                    TextField("面板地址，如 http://1.2.3.4:8090", text: $panelURL)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                        .autocorrectionDisabled()
                    TextField("用户名", text: $username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("密码", text: $password)
                    Button(busy ? "同步中…" : "登录并同步入口") { Task { await sync() } }
                        .disabled(busy)
                    if !groups.isEmpty {
                        Picker("融合入口", selection: $selectedGroup) {
                            ForEach(Array(groups.enumerated()), id: \.offset) { index, group in
                                Text(group.name).tag(index)
                            }
                        }
                        .onChange(of: selectedGroup) { _ in apply(groups[selectedGroup]) }
                    }
                }

                Section("入口（逗号分隔，host:port）") {
                    TextField("1.2.3.4:20000,5.6.7.8:20000", text: $entriesText, axis: .vertical)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }

                Section("聚合密钥与端口") {
                    TextField("token", text: $token)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Stepper("本地 SOCKS5 端口：\(port)", value: $port, in: 1024...65535)
                }

                Section {
                    Button(running ? "停止" : "启动 SOCKS5") { toggle() }
                        .foregroundStyle(running ? .red : .accentColor)
                    Button(testing ? "测速中…" : "通过聚合链路测速") { runTest() }
                        .disabled(!running || testing)
                    if !speed.isEmpty {
                        Text(speed).font(.footnote).foregroundStyle(.secondary)
                    }
                } footer: {
                    Text("启动后把客户端（Shadowrocket 等）的 SOCKS5 指向 127.0.0.1:\(port)。iOS 会挂起后台应用，测试时保持前台。")
                }

                Section("日志") {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(logs.suffix(80), id: \.self) { line in
                                Text(line).font(.system(.caption, design: .monospaced))
                            }
                        }
                    }
                    .frame(maxHeight: 220)
                }
            }
            .navigationTitle("FlyxAgg")
        }
    }

    private var entries: [String] {
        entriesText.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    private func sync() async {
        busy = true
        defer { busy = false }
        guard let base = PanelAPI.normalize(panelURL) else { log("面板地址无效"); return }
        do {
            let token = try await PanelAPI.login(base: base, username: username, password: password)
            panelToken = token
            let api = PanelAPI(baseURL: base, token: token)
            let list = try await api.fetchGroups()
            groups = list
            guard let first = list.first else { log("面板里还没有融合入口"); return }
            apply(first)
            log("同步成功：\(first.name)")
        } catch {
            log("同步失败：\(error.localizedDescription)")
        }
    }

    private func apply(_ group: PanelAPI.Group) {
        let list = group.entries.compactMap { node -> String? in
            guard let ip = node.ip, !ip.isEmpty else { return nil }
            return "\(ip):\(group.port)"
        }
        if !list.isEmpty { entriesText = list.joined(separator: ",") }
        if let groupToken = group.token, !groupToken.isEmpty { token = groupToken }
        log("已填入 \(group.name)：\(list.count) 个入口")
    }

    private func toggle() {
        if running {
            server?.stop()
            server = nil
            running = false
            log("已停止")
            return
        }
        guard !entries.isEmpty else { log("请先填写入口或登录同步"); return }
        let srv = Socks5Server(port: UInt16(port), entries: entries, token: token) { line in
            DispatchQueue.main.async { self.log(line) }
        }
        do {
            try srv.start()
            server = srv
            running = true
            log("启动成功")
        } catch {
            log("启动失败: \(error)")
        }
    }

    private func runTest() {
        testing = true
        speed = "测速中…"
        let config = URLSessionConfiguration.ephemeral
        config.connectionProxyDictionary = [
            "SOCKSEnable": 1,
            "SOCKSProxy": "127.0.0.1",
            "SOCKSPort": port,
        ]
        let session = URLSession(configuration: config)
        let url = URL(string: "https://speed.cloudflare.com/__down?bytes=20000000")!
        let started = Date()
        session.dataTask(with: url) { data, _, error in
            DispatchQueue.main.async {
                testing = false
                if let error {
                    speed = "失败：\(error.localizedDescription)"
                    return
                }
                let bytes = data?.count ?? 0
                let seconds = max(0.1, Date().timeIntervalSince(started))
                let mbps = Double(bytes) * 8 / seconds / 1_000_000
                speed = String(format: "%.1f Mbps（%.2f MB / %.2fs）", mbps, Double(bytes) / 1_000_000, seconds)
                log(speed)
            }
        }.resume()
    }

    private func importSubscription() async {
        importing = true
        defer { importing = false }
        guard let url = URL(string: subURL.trimmingCharacters(in: .whitespaces)) else {
            log("订阅地址无效")
            return
        }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            let nodes = SubscriptionParser.parse(data: data)
            subNodes = nodes
            log("订阅解析完成：\(nodes.count) 个节点")
        } catch {
            log("订阅导入失败：\(error.localizedDescription)")
        }
    }

    private func log(_ line: String) {
        logs.append(line)
    }
}
