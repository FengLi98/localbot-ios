import Foundation
import Combine

final class AppStore: ObservableObject {
    @Published var data: AppData {
        didSet { persist() }
    }
    @Published var toast: String?

    private let fileURL: URL
    private var toastTask: Task<Void, Never>?

    init() {
        let fm = FileManager.default
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? fm.temporaryDirectory
        let dir = base.appendingPathComponent("LocalBot", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        self.fileURL = dir.appendingPathComponent("store.json")

        if let raw = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode(AppData.self, from: raw) {
            self.data = decoded
        } else {
            self.data = AppData.defaultData
        }
        normalize()
    }

    private func persist() {
        do {
            let encoder = JSONEncoder()
            let raw = try encoder.encode(data)
            try raw.write(to: fileURL, options: [.atomic, .completeFileProtection])
        } catch {
            // 保存失败时保留内存中的数据，不打断使用
        }
    }

    private func normalize() {
        if data.bots.isEmpty {
            data.bots = AppData.defaultData.bots
        }
        let modelIds = Set(data.models.map { $0.id })
        for index in data.bots.indices {
            if let mid = data.bots[index].modelId, !modelIds.contains(mid) {
                data.bots[index].modelId = nil
            }
        }
        data.disabledPlugins = data.disabledPlugins.filter { id in
            builtinPlugins.contains(where: { $0.id == id }) || data.customPlugins.contains(where: { $0.id == id })
        }
    }

    func showToast(_ text: String) {
        toast = text
        toastTask?.cancel()
        toastTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            if Task.isCancelled { return }
            self?.toast = nil
        }
    }

    // MARK: - Models

    func model(for id: String?) -> ModelConfig? {
        guard let id = id else { return nil }
        return data.models.first(where: { $0.id == id })
    }

    func modelName(for id: String?) -> String {
        return model(for: id)?.name ?? "未绑定模型"
    }

    func upsertModel(_ model: ModelConfig) {
        if let index = data.models.firstIndex(where: { $0.id == model.id }) {
            data.models[index] = model
        } else {
            data.models.append(model)
            if data.models.count == 1 {
                for index in data.bots.indices where data.bots[index].modelId == nil {
                    data.bots[index].modelId = model.id
                }
            }
        }
    }

    func deleteModel(_ id: String) {
        data.models.removeAll(where: { $0.id == id })
        for index in data.bots.indices where data.bots[index].modelId == id {
            data.bots[index].modelId = nil
        }
    }

    // MARK: - Bots

    func bot(for id: String) -> BotConfig? {
        return data.bots.first(where: { $0.id == id })
    }

    func upsertBot(_ bot: BotConfig) {
        var next = bot
        next.updatedAt = nowTS()
        if let index = data.bots.firstIndex(where: { $0.id == next.id }) {
            data.bots[index] = next
        } else {
            data.bots.append(next)
        }
    }

    func deleteBot(_ id: String) {
        data.bots.removeAll(where: { $0.id == id })
        data.chats.removeValue(forKey: id)
        if data.bots.isEmpty {
            data.bots = AppData.defaultData.bots
        }
    }

    // MARK: - Chats

    func chats(for botId: String) -> [ChatSession] {
        let list = data.chats[botId] ?? []
        return list.sorted(by: { $0.updatedAt > $1.updatedAt })
    }

    func chat(botId: String, chatId: String) -> ChatSession? {
        return (data.chats[botId] ?? []).first(where: { $0.id == chatId })
    }

    @discardableResult
    func createChat(botId: String) -> ChatSession {
        let ts = nowTS()
        let chat = ChatSession(id: uid("chat-"), title: "新对话", messages: [], createdAt: ts, updatedAt: ts)
        var list = data.chats[botId] ?? []
        list.insert(chat, at: 0)
        data.chats[botId] = list
        return chat
    }

    func appendMessage(botId: String, chatId: String, message: ChatMessage) {
        var list = data.chats[botId] ?? []
        guard let index = list.firstIndex(where: { $0.id == chatId }) else { return }
        list[index].messages.append(message)
        list[index].updatedAt = nowTS()
        if message.role == "user", list[index].title == "新对话" {
            let clean = message.content.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
            if !clean.isEmpty {
                list[index].title = String(clean.prefix(18))
            }
        }
        data.chats[botId] = list
    }

    func deleteChat(botId: String, chatId: String) {
        var list = data.chats[botId] ?? []
        list.removeAll(where: { $0.id == chatId })
        data.chats[botId] = list
    }

    // MARK: - Plugins

    func allPlugins() -> [(id: String, name: String, desc: String)] {
        var result: [(id: String, name: String, desc: String)] = []
        for item in builtinPlugins {
            result.append((item.id, item.name, item.desc))
        }
        for item in data.customPlugins {
            result.append((item.id, item.name, item.desc.isEmpty ? "自定义插件" : item.desc))
        }
        return result
    }

    func enabledPlugins() -> [(id: String, name: String, desc: String)] {
        let disabled = Set(data.disabledPlugins)
        return allPlugins().filter { !disabled.contains($0.id) }
    }

    func isPluginEnabled(_ id: String) -> Bool {
        return !data.disabledPlugins.contains(id)
    }

    func togglePlugin(_ id: String) {
        if let index = data.disabledPlugins.firstIndex(of: id) {
            data.disabledPlugins.remove(at: index)
        } else {
            data.disabledPlugins.append(id)
        }
    }

    func upsertPlugin(_ plugin: CustomPlugin) {
        if let index = data.customPlugins.firstIndex(where: { $0.id == plugin.id }) {
            data.customPlugins[index] = plugin
        } else {
            data.customPlugins.append(plugin)
        }
    }

    func deletePlugin(_ id: String) {
        data.customPlugins.removeAll(where: { $0.id == id })
        data.disabledPlugins.removeAll(where: { $0 == id })
        data.pluginData.removeValue(forKey: id)
    }

    func pluginDataValue(pluginId: String, key: String) -> String {
        return data.pluginData[pluginId]?[key] ?? ""
    }

    func setPluginDataValue(pluginId: String, key: String, value: String) {
        var dict = data.pluginData[pluginId] ?? [:]
        dict[key] = value
        data.pluginData[pluginId] = dict
    }

    // MARK: - Upgrade

    @discardableResult
    func installUpgrade(_ package: UpgradePackage) throws -> Int {
        if package.app != "localbot-ios" {
            throw UpgradeError("升级包的 app 必须是 localbot-ios")
        }
        let version = package.version.trimmingCharacters(in: .whitespacesAndNewlines)
        if version.isEmpty {
            throw UpgradeError("升级包缺少 version")
        }
        var count = 0
        for item in package.plugins ?? [] {
            let code = item.code.trimmingCharacters(in: .whitespacesAndNewlines)
            if code.isEmpty { continue }
            var pid = (item.id ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if pid.isEmpty || !isValidPluginId(pid) {
                pid = uid("custom-")
            }
            let name = (item.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let desc = (item.description ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let plugin = CustomPlugin(
                id: pid,
                name: name.isEmpty ? pid : name,
                desc: desc,
                code: code,
                createdAt: nowTS()
            )
            upsertPlugin(plugin)
            count += 1
        }
        let record = UpgradeRecord(
            id: uid("up-"),
            version: version,
            note: (package.note ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            installedAt: nowTS(),
            pluginCount: count
        )
        data.upgradeHistory.append(record)
        return count
    }

    private func isValidPluginId(_ id: String) -> Bool {
        let pattern = "^[A-Za-z0-9_-]{1,64}$"
        return id.range(of: pattern, options: .regularExpression) != nil
    }

    func resetCustomizations() {
        data.customPlugins = []
        data.upgradeHistory = []
        data.disabledPlugins = []
        data.pluginData = [:]
    }

    // MARK: - Backup

    func exportBackupData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(data)
    }

    func backupFileURL() throws -> URL {
        let raw = try exportBackupData()
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd-HHmm"
        let name = "localbot-backup-" + f.string(from: Date()) + ".json"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        try raw.write(to: url, options: .atomic)
        return url
    }

    func importBackupData(_ raw: Data) throws {
        let decoded = try JSONDecoder().decode(AppData.self, from: raw)
        data = decoded
        normalize()
    }

    func clearAllData() {
        data = AppData.defaultData
    }
}
