import Foundation

@MainActor
final class ConfigStore: ObservableObject {
    nonisolated static let defaultURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/SnapAloud/config.json")

    @Published var config: AppConfig {
        didSet { if config != oldValue { save() } }
    }
    @Published private(set) var saveError: String?

    /// 之前没有配置文件，这次是新建的。
    private(set) var isFirstLaunch = false
    private let url: URL

    init(url: URL = ConfigStore.defaultURL) {
        self.url = url
        if let data = try? Data(contentsOf: url) {
            if let saved = try? AppConfig.decode(data) {
                config = saved
                return
            }
            // 读不懂的配置留一份备份，不直接覆盖。
            let backup = url.deletingPathExtension().appendingPathExtension("broken.json")
            try? FileManager.default.removeItem(at: backup)
            try? FileManager.default.moveItem(at: url, to: backup)
        }
        config = LegacyImport.importedConfig()
        isFirstLaunch = true
        save()
    }

    /// 里面有 key，所以文件只允许当前用户读写。
    private func save() {
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            let data = try encoder.encode(config)
            let folder = url.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true,
                                                    attributes: [.posixPermissions: 0o700])
            let temporary = folder.appendingPathComponent(".config-\(UUID().uuidString)")
            guard FileManager.default.createFile(atPath: temporary.path, contents: data,
                                                 attributes: [.posixPermissions: 0o600]) else {
                throw CocoaError(.fileWriteUnknown)
            }
            _ = try FileManager.default.replaceItemAt(url, withItemAt: temporary)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            saveError = nil
        } catch {
            saveError = "设置没有保存成功：\(error.localizedDescription)"
        }
    }
}
