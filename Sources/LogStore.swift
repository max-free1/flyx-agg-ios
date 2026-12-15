import Foundation
import Combine

/// 内核/界面共用的日志存储。
final class LogStore: ObservableObject {
    static let shared = LogStore()
    @Published var lines: [String] = []

    func append(_ line: String) {
        DispatchQueue.main.async {
            self.lines.append(line)
            if self.lines.count > 300 { self.lines.removeFirst(self.lines.count - 300) }
        }
    }
}
