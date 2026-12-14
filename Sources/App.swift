import SwiftUI

@main
struct FlyxAggApp: App {
    init() {
        // sing-box 用相对路径写 cache.db，切到沙盒可写目录避免 permission denied。
        if let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            FileManager.default.changeCurrentDirectoryPath(dir.path)
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
