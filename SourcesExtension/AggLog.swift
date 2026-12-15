import Foundation

/// 扩展日志写到 App Group，App 里可以直接查看。
enum AggLog {
    static func write(_ line: String) {
        let stamp = ISO8601DateFormatter().string(from: Date())
        let text = "[\(stamp)] \(line)\n"
        guard let url = FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: "group.com.flyx.agg")?
            .appendingPathComponent("agg.log") else { return }
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            handle.write(Data(text.utf8))
            try? handle.close()
        } else {
            try? text.write(to: url, atomically: true, encoding: .utf8)
        }
    }
}
