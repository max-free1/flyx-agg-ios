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
    @State private var myNodes: [PanelAPI.NodeItem] = []
    @State private var directEndpoint: String?
    @State private var editingNode: ProxyNode?
    @State private var editHost = ""
    @State private var editPort = ""
    @State private var autoStarted = false
    @State private var core = ProxyCore()
    @State private var coreRunning = false
    @State private var selectedNodeName: String?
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
            ScrollView {
                VStack(spacing: 14) {
                    header
                    accountCard
                    subscriptionCard
                    aggregateCard
                    actionsCard
                    logCard
                }
                .padding(16)
            }
            .background(
                LinearGradient(colors: [Color(red: 0.05, green: 0.07, blue: 0.12), Color(red: 0.08, green: 0.12, blue: 0.2)],
                               startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            )
            .onAppear {
                if !autoStarted, !entries.isEmpty || directEndpoint != nil {
                    autoStarted = true
                    toggle()
                }
            }
            .sheet(item: $editingNode) { node in
                NavigationStack {
                    Form {
                        TextField("服务器 IP / 域名", text: $editHost)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        TextField("端口", text: $editPort).keyboardType(.numberPad)
                        Section {
                            Button("保存并复制改写后的节点") {
                                if let raw = node.raw {
                                    let rewritten = rewrite(raw: raw, host: editHost, port: editPort)
                                    UIPasteboard.general.string = rewritten
                                    log("已复制改写节点：\(editHost):\(editPort)")
                                }
                                editingNode = nil
                            }
                        } footer: {
                            Text("把订阅节点的地址改成你的入口 IP:端口，粘到任意客户端即可走你的转发。")
                        }
                    }
                    .navigationTitle(node.name)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("关闭") { editingNode = nil }
                        }
                    }
                }
            }
            .navigationTitle("FlyxAgg")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
        }
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "bolt.horizontal.circle.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(.cyan)
                VStack(alignment: .leading, spacing: 2) {
                    Text("FlyxAgg").font(.title2.bold())
                    Text("融合宽带 · 内核版 v1.0").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text(running ? "运行中" : "未启动")
                    .font(.caption.bold())
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(running ? Color.green.opacity(0.2) : Color.white.opacity(0.08))
                    .foregroundStyle(running ? .green : .secondary)
                    .clipShape(Capsule())
            }
            if !speed.isEmpty {
                Text(speed).font(.caption).foregroundStyle(.cyan)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
    }

    private var accountCard: some View {
        card(title: "面板账号", icon: "person.crop.circle") {
            field("面板地址", text: $panelURL, placeholder: "http://1.2.3.4:8090")
            field("用户名", text: $username, placeholder: "账号")
            secureField("密码", text: $password)
            Button {
                Task { await sync() }
            } label: {
                Label(busy ? "同步中…" : "登录并同步入口", systemImage: "arrow.triangle.2.circlepath")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(busy)

            if !groups.isEmpty {
                Picker("融合入口", selection: $selectedGroup) {
                    ForEach(Array(groups.enumerated()), id: \.offset) { index, group in
                        Text(group.name).tag(index)
                    }
                }
                .pickerStyle(.menu)
                .onChange(of: selectedGroup) { _ in apply(groups[selectedGroup]) }
            }
        }
    }

    private var subscriptionCard: some View {
        card(title: "订阅导入", icon: "link") {
            field("订阅地址", text: $subURL, placeholder: "任意机场 / sing-box / Clash")
            Button {
                Task { await importSubscription() }
            } label: {
                Label(importing ? "解析中…" : "导入订阅", systemImage: "square.and.arrow.down")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .disabled(importing || subURL.isEmpty)

            if !subNodes.isEmpty {
                HStack {
                    Text("共 \(subNodes.count) 个节点，按协议自动匹配内核")
                        .font(.caption2).foregroundStyle(.secondary)
                    Spacer()
                    Button("导出改写列表") {
                        let lines = subNodes.compactMap { node -> String? in
                            guard let raw = node.raw else { return nil }
                            return rewrite(raw: raw, host: node.server, port: String(node.port))
                        }
                        UIPasteboard.general.string = lines.joined(separator: "\n")
                        log("已复制 \(lines.count) 个节点到剪贴板")
                    }
                    .font(.caption2)
                }
                ForEach(subNodes.prefix(20)) { node in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(node.name).font(.footnote)
                            Text("\(node.server):\(node.port)").font(.caption2).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(node.type.uppercased())
                            .font(.system(size: 9, weight: .bold))
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Color.cyan.opacity(0.18)).clipShape(Capsule())
                        Text(node.engine)
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                        Button {
                            editingNode = node
                            editHost = node.server
                            editPort = String(node.port)
                        } label: {
                            Image(systemName: "pencil")
                        }
                        .buttonStyle(.borderless)
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(selectedNodeName == node.name ? Color.cyan.opacity(0.12) : Color.clear)
                    }
                }
            }
        }
    }

    private var aggregateCard: some View {
        card(title: "聚合入口", icon: "point.3.connected.trianglepath.dotted") {
            field("入口列表（逗号分隔）", text: $entriesText, placeholder: "1.2.3.4:20000,5.6.7.8:20000")
            field("聚合密钥", text: $token, placeholder: "token")
            Stepper("本地 SOCKS5 端口：\(port)", value: $port, in: 1024...65535)
                .foregroundStyle(.secondary)
        }
    }

    private var actionsCard: some View {
        card(title: "连接", icon: "play.circle") {
            HStack(spacing: 10) {
                Button {
                    toggle()
                } label: {
                    Label(running ? "停止" : "启动 SOCKS5", systemImage: running ? "stop.fill" : "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(running ? .red : .cyan)

                Button {
                    runTest()
                } label: {
                    Label(testing ? "测速中" : "测速", systemImage: "speedometer")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(!running || testing)
            }
            Text("启动后把客户端的 SOCKS5 指向 127.0.0.1:\(port)。")
                .font(.caption2).foregroundStyle(.secondary)
        }
    }

    private var logCard: some View {
        card(title: "日志", icon: "text.alignleft") {
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(logs.suffix(80), id: \.self) { line in
                        Text(line).font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 180)
        }
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 18, style: .continuous)
            .fill(Color.white.opacity(0.06))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.white.opacity(0.08)))
    }

    private func card<Content: View>(title: String, icon: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: icon)
                .font(.subheadline.bold())
                .foregroundStyle(.cyan)
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
    }

    private func field(_ label: String, text: Binding<String>, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.caption2).foregroundStyle(.secondary)
            TextField(placeholder, text: text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(10)
                .background(Color.black.opacity(0.35))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }

    private func secureField(_ label: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.caption2).foregroundStyle(.secondary)
            SecureField("密码", text: text)
                .padding(10)
                .background(Color.black.opacity(0.35))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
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
            let result = try await api.fetchGroups()
            groups = result.groups
            myNodes = result.nodes ?? []
            if let sub = result.subscriptions?.first {
                let full = base.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + sub.path
                let fetched = try await RawHTTP.request(full, headers: ["User-Agent": "ClashForAndroid/2.5.12", "Accept": "*/*"])
                let parsed = SubscriptionParser.parse(data: fetched.body)
                subNodes = parsed
                log("面板订阅 \(sub.name ?? "") HTTP \(fetched.status)，解析出 \(parsed.count) 个节点")
                if parsed.isEmpty {
                    let preview = String(data: fetched.body.prefix(160), encoding: .utf8) ?? ""
                    log("订阅内容开头：\(preview)")
                }
            }
            if let first = result.groups.first {
                apply(first)
                log("同步成功：\(first.name)，节点 \(myNodes.count) 个")
            } else if !myNodes.isEmpty {
                log("没有融合入口，已同步 \(myNodes.count) 个节点（可直连）")
            } else {
                log("面板里既没有融合入口，也没有你的转发节点")
            }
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

    private func importSubscription() async {
        importing = true
        defer { importing = false }
        guard let url = URL(string: subURL.trimmingCharacters(in: .whitespaces)) else {
            log("订阅地址无效")
            return
        }
        do {
            let result = try await RawHTTP.request(url.absoluteString)
            let data = result.body
            let status = result.status
            let nodes = SubscriptionParser.parse(data: data)
            subNodes = nodes
            log("订阅 HTTP \(status)，解析出 \(nodes.count) 个节点")
            if nodes.isEmpty {
                let preview = String(data: data.prefix(120), encoding: .utf8) ?? ""
                log("未识别到节点，内容开头：\(preview)")
            }
        } catch {
            log("订阅导入失败：\(error.localizedDescription)")
        }
    }

    private func toggle() {
        if running {
            server?.stop()
            server = nil
            running = false
            log("已停止")
            return
        }
        guard !entries.isEmpty || directEndpoint != nil else { log("请先填写入口、选择节点或登录同步"); return }
        let srv = Socks5Server(port: UInt16(port), entries: entries, token: token, fixedEndpoint: directEndpoint) { line in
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

    private func rewrite(raw: String, host: String, port: String) -> String {
        guard let range = raw.range(of: "://") else { return raw }
        let scheme = String(raw[raw.startIndex..<range.upperBound])
        var rest = String(raw[range.upperBound...])
        var suffix = ""
        if let hash = rest.firstIndex(of: "#") {
            suffix = String(rest[hash...])
            rest = String(rest[..<hash])
        }
        var query = ""
        if let q = rest.firstIndex(of: "?") {
            query = String(rest[q...])
            rest = String(rest[..<q])
        }
        if let at = rest.lastIndex(of: "@") {
            let user = String(rest[..<at])
            return scheme + user + "@" + host + ":" + port + query + suffix
        }
        return scheme + host + ":" + port + query + suffix
    }

    private func log(_ line: String) {
        logs.append(line)
    }
}
