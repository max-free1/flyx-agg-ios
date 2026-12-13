import SwiftUI

struct ContentView: View {
    @AppStorage("agg.entries") private var entriesText = ""
    @AppStorage("agg.token") private var token = ""
    @AppStorage("agg.port") private var port = 1080

    @State private var running = false
    @State private var logs: [String] = []
    @State private var testing = false
    @State private var speed = ""

    private var server: Socks5Server?

    var body: some View {
        NavigationStack {
            Form {
                Section("入口（逗号分隔，host:port）") {
                    TextField("1.2.3.4:20000,5.6.7.8:20000", text: $entriesText, axis: .vertical)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }

                Section("聚合密钥与服务端参数") {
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
                    Text("启动后把应用/Shadowrocket 的 SOCKS5 代理指向 127.0.0.1:\(port)。iOS 后台会挂起本应用，测试时请保持前台。")
                }

                Section("日志") {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(logs.suffix(60), id: \.self) { line in
                                Text(line).font(.system(.caption, design: .monospaced))
                            }
                        }
                    }
                    .frame(maxHeight: 240)
                }
            }
            .navigationTitle("FlyxAgg")
        }
    }

    private var entries: [String] {
        entriesText.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    private func toggle() {
        if running {
            server?.stop()
            running = false
            log("已停止")
            return
        }
        guard !entries.isEmpty else {
            log("请先填写入口")
            return
        }
        let srv = Socks5Server(port: UInt16(port), entries: entries, token: token) { line in
            DispatchQueue.main.async { self.log(line) }
        }
        do {
            try srv.start()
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

    private func log(_ line: String) {
        logs.append(line)
    }
}
