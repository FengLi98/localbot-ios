import Foundation

struct ModelPreset: Identifiable, Hashable {
    let id: String
    let name: String
    let baseURL: String
    let models: [String]
    let hint: String
}

let modelPresets: [ModelPreset] = [
    ModelPreset(
        id: "opencode-go",
        name: "OpenCode Go",
        baseURL: "https://opencode.ai/inference/go/openai/v1",
        models: [
            "deepseek-v4.1-flash", "deepseek-v4-pro", "kimi-k3", "qwen4-max",
            "glm-5.3", "minimax-m3", "gpt-6-luna", "claude-haiku-5-5",
        ],
        hint: "使用 OpenCode Go 订阅：Key 填 oc_sk_ 开头的个人 API Key，模型填模型 ID。会自动带上 x-opencode-session。"
    ),
    ModelPreset(
        id: "deepseek",
        name: "DeepSeek",
        baseURL: "https://api.deepseek.com",
        models: ["deepseek-chat", "deepseek-reasoner"],
        hint: "Key 在 platform.deepseek.com 获取。"
    ),
    ModelPreset(
        id: "dashscope",
        name: "通义千问",
        baseURL: "https://dashscope.aliyuncs.com/compatible-mode/v1",
        models: ["qwen-plus", "qwen-max", "qwen-turbo", "qwen3-max"],
        hint: "阿里云百炼 DashScope 的 OpenAI 兼容接口。"
    ),
    ModelPreset(
        id: "moonshot",
        name: "Kimi",
        baseURL: "https://api.moonshot.cn/v1",
        models: ["kimi-k2-0905-preview", "moonshot-v1-8k"],
        hint: "Key 在 platform.moonshot.cn 获取。"
    ),
    ModelPreset(
        id: "siliconflow",
        name: "硅基流动",
        baseURL: "https://api.siliconflow.cn/v1",
        models: ["deepseek-ai/DeepSeek-V3", "Qwen/Qwen2.5-72B-Instruct"],
        hint: "一个 Key 调用多种开源模型。"
    ),
    ModelPreset(
        id: "zhipu",
        name: "智谱 GLM",
        baseURL: "https://open.bigmodel.cn/api/paas/v4",
        models: ["glm-4.5", "glm-4-plus", "glm-4-flash"],
        hint: "智谱开放平台的 OpenAI 兼容接口。"
    ),
    ModelPreset(
        id: "openai",
        name: "OpenAI",
        baseURL: "https://api.openai.com/v1",
        models: ["gpt-4o-mini", "gpt-4.1-mini"],
        hint: "需要可访问 api.openai.com 的网络。"
    ),
    ModelPreset(
        id: "custom",
        name: "自定义",
        baseURL: "",
        models: [],
        hint: "任何 OpenAI 兼容的接口：填写 Base URL、Key 和模型名。"
    ),
]

func presetById(_ id: String) -> ModelPreset {
    return modelPresets.first(where: { $0.id == id }) ?? modelPresets[modelPresets.count - 1]
}

struct ModelConfig: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var preset: String
    var baseURL: String
    var apiKey: String
    var model: String
    var headers: [String: String]
    var createdAt: Double

    enum CodingKeys: String, CodingKey {
        case id, name, preset, baseURL, apiKey, model, headers, createdAt
    }

    init(id: String, name: String, preset: String, baseURL: String, apiKey: String, model: String, headers: [String: String] = [:], createdAt: Double = Date().timeIntervalSince1970) {
        self.id = id
        self.name = name
        self.preset = preset
        self.baseURL = baseURL
        self.apiKey = apiKey
        self.model = model
        self.headers = headers
        self.createdAt = createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        preset = try c.decodeIfPresent(String.self, forKey: .preset) ?? "custom"
        baseURL = try c.decodeIfPresent(String.self, forKey: .baseURL) ?? ""
        apiKey = try c.decodeIfPresent(String.self, forKey: .apiKey) ?? ""
        model = try c.decodeIfPresent(String.self, forKey: .model) ?? ""
        headers = try c.decodeIfPresent([String: String].self, forKey: .headers) ?? [:]
        createdAt = try c.decodeIfPresent(Double.self, forKey: .createdAt) ?? Date().timeIntervalSince1970
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(preset, forKey: .preset)
        try c.encode(baseURL, forKey: .baseURL)
        try c.encode(apiKey, forKey: .apiKey)
        try c.encode(model, forKey: .model)
        try c.encode(headers, forKey: .headers)
        try c.encode(createdAt, forKey: .createdAt)
    }

    var isOpenCodeGo: Bool {
        return preset == "opencode-go" || baseURL.contains("opencode.ai/inference/go")
    }

    var presetName: String {
        return presetById(preset).name
    }
}

struct BotConfig: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var desc: String
    var systemPrompt: String
    var modelId: String?
    var temperature: Double
    var disabledPlugins: [String]
    var createdAt: Double
    var updatedAt: Double
}

struct ChatMessage: Identifiable, Codable, Hashable {
    var id: String
    var role: String
    var content: String
    var reasoning: String
    var ts: Double
}

struct ChatSession: Identifiable, Codable, Hashable {
    var id: String
    var title: String
    var messages: [ChatMessage]
    var createdAt: Double
    var updatedAt: Double
}

struct CustomPlugin: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var desc: String
    var code: String
    var createdAt: Double
}

struct UpgradeRecord: Identifiable, Codable, Hashable {
    var id: String
    var version: String
    var note: String
    var installedAt: Double
    var pluginCount: Int
}

struct AppData: Codable {
    var models: [ModelConfig]
    var bots: [BotConfig]
    var chats: [String: [ChatSession]]
    var customPlugins: [CustomPlugin]
    var disabledPlugins: [String]
    var pluginData: [String: [String: String]]
    var upgradeHistory: [UpgradeRecord]

    static var defaultData: AppData {
        let now = Date().timeIntervalSince1970
        let bot = BotConfig(
            id: "assistant",
            name: "小助手",
            desc: "有问题尽管问，还能调用插件帮你算一算、查时间、记笔记",
            systemPrompt: "你是一个友善、直接的 AI 助手。请用中文回答，表达清晰简洁；不确定的事情如实说明，不要编造。",
            modelId: nil,
            temperature: 0.7,
            disabledPlugins: [],
            createdAt: now,
            updatedAt: now
        )
        return AppData(
            models: [],
            bots: [bot],
            chats: [:],
            customPlugins: [],
            disabledPlugins: [],
            pluginData: [:],
            upgradeHistory: []
        )
    }
}

struct BuiltinPlugin: Identifiable, Hashable {
    let id: String
    let name: String
    let desc: String
}

let builtinPlugins: [BuiltinPlugin] = [
    BuiltinPlugin(id: "calculator", name: "计算器", desc: "计算数学表达式，输入如 1+2*3"),
    BuiltinPlugin(id: "time", name: "时间", desc: "获取当前的日期和时间"),
    BuiltinPlugin(id: "random", name: "随机数", desc: "生成随机整数，输入可写上限，如 100"),
    BuiltinPlugin(id: "notes", name: "笔记", desc: "把输入内容记成一条笔记；不输入则查看已有笔记"),
]

struct UpgradePlugin: Codable {
    var id: String?
    var name: String?
    var description: String?
    var code: String
}

struct UpgradePackage: Codable {
    var app: String
    var version: String
    var note: String?
    var plugins: [UpgradePlugin]?
}

struct UpgradeError: LocalizedError {
    let message: String
    var errorDescription: String? { return message }
    init(_ message: String) { self.message = message }
}

func uid(_ prefix: String) -> String {
    let raw = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
    return prefix + String(raw.prefix(10))
}

func nowTS() -> Double {
    return Date().timeIntervalSince1970
}

func hostOf(_ urlString: String) -> String {
    if let host = URL(string: urlString)?.host, !host.isEmpty { return host }
    return urlString
}

func maskKey(_ key: String) -> String {
    let s = key.trimmingCharacters(in: .whitespacesAndNewlines)
    if s.isEmpty { return "未填写" }
    if s.count <= 8 { return "••••" }
    return String(s.prefix(3)) + "••••" + String(s.suffix(4))
}

func formatTime(_ ts: Double) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "zh_CN")
    f.dateFormat = "M月d日 HH:mm"
    return f.string(from: Date(timeIntervalSince1970: ts))
}

func formatDateTime(_ ts: Double) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "zh_CN")
    f.dateFormat = "yyyy-MM-dd HH:mm"
    return f.string(from: Date(timeIntervalSince1970: ts))
}
