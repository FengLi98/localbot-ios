import SwiftUI
import UIKit

struct ModelsView: View {
    @EnvironmentObject var store: AppStore
    @State private var creating = false
    @State private var editingModel: ModelConfig?
    @State private var deletingModel: ModelConfig?
    @State private var testStates: [String: TestState] = [:]

    struct TestState {
        var ok: Bool
        var text: String
    }

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(
                title: "模型",
                subtitle: "用自己的模型接口，Key 只存在这台手机",
                actionTitle: "添加",
                action: { creating = true }
            )
            ScrollView {
                VStack(spacing: 12) {
                    if store.data.models.isEmpty {
                        Card {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("还没有模型")
                                    .font(.system(size: 16, weight: .semibold))
                                Text("添加一个模型接口后，就能和 Bot 聊天了。OpenCode Go 可直接用；DeepSeek、通义千问、Kimi 也支持。")
                                    .font(.system(size: 13))
                                    .foregroundColor(.secondary)
                                Button("添加模型") {
                                    creating = true
                                }
                                .buttonStyle(.plain)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(.appAccent)
                                .padding(.top, 2)
                            }
                        }
                    }

                    ForEach(store.data.models) { model in
                        modelCard(model)
                    }

                    Text("OpenCode Go 由 App 直接请求，不需要中转；其他 OpenAI 兼容接口也由手机直接发出。如果服务商不允许网页直连，原生 App 不受浏览器跨域限制。")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 4)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
        }
        .sheet(isPresented: $creating) {
            ModelEditorView(model: nil)
        }
        .sheet(item: $editingModel) { model in
            ModelEditorView(model: model)
        }
        .alert(item: $deletingModel) { model in
            Alert(
                title: Text("删除模型"),
                message: Text("删除“\(model.name)”？绑定它的 Bot 会变成未选择模型。"),
                primaryButton: .destructive(Text("删除")) {
                    store.deleteModel(model.id)
                    testStates.removeValue(forKey: model.id)
                },
                secondaryButton: .cancel(Text("取消"))
            )
        }
    }

    private func modelCard(_ model: ModelConfig) -> some View {
        let state = testStates[model.id]
        return Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text(model.name)
                                .font(.system(size: 16, weight: .semibold))
                            Text(model.presetName)
                                .font(.system(size: 11.5))
                                .foregroundColor(.secondary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Color(UIColor.tertiarySystemFill))
                                .clipShape(Capsule())
                        }
                        Text(model.model)
                            .font(.system(size: 12.5, design: .monospaced))
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Button("编辑") {
                        editingModel = model
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundColor(.appAccent)
                }

                HStack(spacing: 6) {
                    Text(hostOf(model.baseURL))
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                    Text("·")
                        .foregroundColor(.secondary)
                    Text("Key " + maskKey(model.apiKey))
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }

                if let state = state {
                    Text(state.text)
                        .font(.system(size: 12.5))
                        .foregroundColor(state.ok ? .green : .red)
                }

                HStack(spacing: 16) {
                    Button(state?.text == "正在测试连接…" ? "测试中…" : "测试连接") {
                        runTest(model)
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.appAccent)
                    .disabled(state?.text == "正在测试连接…")

                    Button("删除") {
                        deletingModel = model
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 13.5))
                    .foregroundColor(.red)
                }
                .padding(.top, 2)
            }
        }
    }

    private func runTest(_ model: ModelConfig) {
        testStates[model.id] = TestState(ok: true, text: "正在测试连接…")
        Task { @MainActor in
            do {
                try await LLMClient.test(model: model)
                testStates[model.id] = TestState(ok: true, text: "连接成功，模型可以使用")
            } catch {
                testStates[model.id] = TestState(ok: false, text: error.localizedDescription)
            }
        }
    }
}

struct ModelEditorView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let model: ModelConfig?

    @State private var name: String = ""
    @State private var preset: String = "opencode-go"
    @State private var baseURL: String = ""
    @State private var apiKey: String = ""
    @State private var modelId: String = ""
    @State private var headersText: String = ""
    @State private var showKey: Bool = false
    @State private var errorText: String = ""
    @State private var testing: Bool = false
    @State private var testMessage: String = ""
    @State private var testOk: Bool = true
    @State private var initialized: Bool = false
    @State private var newId: String = uid("model-")
    @State private var createdAt: Double = nowTS()

    private var currentPreset: ModelPreset { presetById(preset) }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: model == nil ? "添加模型" : "编辑模型", subtitle: "OpenAI 兼容接口", onClose: { dismiss() })

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        FieldLabel(text: "服务商")
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(modelPresets) { item in
                                    ChipButton(title: item.name, active: preset == item.id) {
                                        pickPreset(item.id)
                                    }
                                }
                            }
                            .padding(.vertical, 1)
                        }
                        if !currentPreset.hint.isEmpty {
                            Text(currentPreset.hint)
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        FieldLabel(text: "名称", optional: true)
                        TextField("显示在列表里的名字", text: $name)
                            .inputBox()
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        FieldLabel(text: "接口地址 Base URL")
                        TextField("https://api.deepseek.com", text: $baseURL)
                            .font(.system(size: 14, design: .monospaced))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                            .inputBox()
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        FieldLabel(text: "API Key")
                        HStack(spacing: 8) {
                            Group {
                                if showKey {
                                    TextField("oc_sk_…", text: $apiKey)
                                } else {
                                    SecureField("oc_sk_…", text: $apiKey)
                                }
                            }
                            .font(.system(size: 14, design: .monospaced))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .inputBox()
                            Button(showKey ? "隐藏" : "显示") {
                                showKey.toggle()
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 13))
                            .foregroundColor(.appAccent)
                        }
                        Text("只保存在这台手机上。")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        FieldLabel(text: "模型名称")
                        TextField("deepseek-v4.1-flash", text: $modelId)
                            .font(.system(size: 14, design: .monospaced))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .inputBox()
                        if !currentPreset.models.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(currentPreset.models, id: \.self) { item in
                                        ChipButton(title: item, active: modelId == item) {
                                            modelId = item
                                        }
                                    }
                                }
                                .padding(.vertical, 1)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        FieldLabel(text: "附加请求头", optional: true)
                        TextEditor(text: $headersText)
                            .font(.system(size: 13, design: .monospaced))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .frame(minHeight: 70)
                            .inputBox(minHeight: 70)
                        Text("每行一个「名称: 值」。OpenCode Go 会自动带上 x-opencode-session，无需填写。")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                    }

                    Button(testing ? "正在测试连接…" : "测试连接") {
                        runTest()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.appAccent)
                    .disabled(testing)

                    if !testMessage.isEmpty {
                        Text(testMessage)
                            .font(.system(size: 13))
                            .foregroundColor(testOk ? .green : .red)
                    }

                    if !errorText.isEmpty {
                        Text(errorText)
                            .font(.system(size: 13))
                            .foregroundColor(.red)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }

            Divider()

            HStack(spacing: 16) {
                Spacer()
                Button("取消") {
                    dismiss()
                }
                .buttonStyle(.plain)
                .font(.system(size: 15))
                .foregroundColor(.secondary)
                Button("保存") {
                    save()
                }
                .buttonStyle(.plain)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.appAccent)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Color(UIColor.systemBackground).ignoresSafeArea(edges: .bottom))
        }
        .background(Color.appBackground.ignoresSafeArea())
        .onAppear {
            guard !initialized else { return }
            initialized = true
            if let model = model {
                name = model.name
                preset = model.preset
                baseURL = model.baseURL
                apiKey = model.apiKey
                modelId = model.model
                headersText = model.headers.keys.sorted().map { $0 + ": " + (model.headers[$0] ?? "") }.joined(separator: "\n")
                newId = model.id
                createdAt = model.createdAt
            } else {
                let initial = presetById("opencode-go")
                preset = initial.id
                baseURL = initial.baseURL
                modelId = initial.models.first ?? ""
            }
        }
    }

    private func pickPreset(_ id: String) {
        guard id != preset else { return }
        let next = presetById(id)
        preset = id
        if next.id != "custom" {
            baseURL = next.baseURL
            if let first = next.models.first {
                modelId = first
            }
        }
        errorText = ""
        testMessage = ""
    }

    private func makeDraft() -> ModelConfig? {
        var base = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while base.hasSuffix("/") { base.removeLast() }
        let cleanModel = modelId.trimmingCharacters(in: .whitespacesAndNewlines)
        if !(base.hasPrefix("http://") || base.hasPrefix("https://")) {
            errorText = "接口地址需要以 http:// 或 https:// 开头"
            return nil
        }
        if cleanModel.isEmpty {
            errorText = "请填写模型名称"
            return nil
        }
        var headers: [String: String] = [:]
        for rawLine in headersText.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty { continue }
            guard let range = line.range(of: ":") else {
                errorText = "附加请求头格式应为 名称: 值，每行一个"
                return nil
            }
            let headerName = String(line[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            let headerValue = String(line[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            if headerName.isEmpty || headerName.range(of: "^[A-Za-z0-9-]{1,64}$", options: .regularExpression) == nil {
                errorText = "附加请求头名称只能包含字母、数字和连字符"
                return nil
            }
            if !headerValue.isEmpty {
                headers[headerName] = headerValue
            }
        }
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        errorText = ""
        return ModelConfig(
            id: newId,
            name: cleanName.isEmpty ? cleanModel : cleanName,
            preset: preset,
            baseURL: base,
            apiKey: apiKey.trimmingCharacters(in: .whitespacesAndNewlines),
            model: cleanModel,
            headers: headers,
            createdAt: createdAt
        )
    }

    private func save() {
        guard let clean = makeDraft() else { return }
        store.upsertModel(clean)
        dismiss()
    }

    private func runTest() {
        guard let draft = makeDraft() else { return }
        testing = true
        testMessage = "正在测试连接…"
        testOk = true
        Task { @MainActor in
            do {
                try await LLMClient.test(model: draft)
                testMessage = "连接成功，模型可以使用"
                testOk = true
            } catch {
                testMessage = error.localizedDescription
                testOk = false
            }
            testing = false
        }
    }
}
