import SwiftUI
import UIKit

struct ChatView: View {
    @EnvironmentObject var store: AppStore
    let botId: String
    let initialChatId: String?
    let onBack: () -> Void

    @State private var chatId: String? = nil
    @State private var input: String = ""
    @State private var streamingText: String = ""
    @State private var streamingReasoning: String = ""
    @State private var isGenerating: Bool = false
    @State private var statusText: String = ""
    @State private var errorText: String = ""
    @State private var showHistory: Bool = false
    @State private var generationTask: Task<Void, Never>? = nil
    @State private var didInit: Bool = false

    private var bot: BotConfig? { store.bot(for: botId) }
    private var model: ModelConfig? { store.model(for: bot?.modelId) }
    private var chats: [ChatSession] { store.chats(for: botId) }
    private var currentChat: ChatSession? {
        if let id = chatId {
            return chats.first(where: { $0.id == id }) ?? chats.first
        }
        return chats.first
    }
    private var messages: [ChatMessage] { currentChat?.messages ?? [] }

    var body: some View {
        ZStack {
            Color.appBackground.ignoresSafeArea()
            VStack(spacing: 0) {
                header
                Divider()
                messagesArea
                Divider()
                composer
            }
        }
        .sheet(isPresented: $showHistory) {
            historySheet
        }
        .onAppear {
            guard !didInit else { return }
            didInit = true
            if let initial = initialChatId, store.chat(botId: botId, chatId: initial) != nil {
                chatId = initial
            } else if let latest = store.chats(for: botId).first {
                chatId = latest.id
            } else {
                chatId = store.createChat(botId: botId).id
            }
        }
        .onDisappear {
            generationTask?.cancel()
        }
    }

    private var header: some View {
        VStack(spacing: 6) {
            HStack(spacing: 16) {
                Button("返回") {
                    if isGenerating { stopGenerating() }
                    onBack()
                }
                .buttonStyle(.plain)
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(.appAccent)
                Spacer()
                Button("历史") {
                    showHistory = true
                }
                .buttonStyle(.plain)
                .font(.system(size: 14))
                .foregroundColor(.secondary)
                Button("新对话") {
                    startNewChat()
                }
                .buttonStyle(.plain)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.appAccent)
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(bot?.name ?? "对话")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.primary)
                Text(model?.name ?? "未绑定模型")
                    .font(.system(size: 12.5))
                    .foregroundColor(model == nil ? .orange : .secondary)
                Spacer()
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 8)
    }

    private var messagesArea: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if messages.isEmpty && !isGenerating && errorText.isEmpty {
                        Card {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("还没有对话")
                                    .font(.system(size: 15, weight: .semibold))
                                Text("在下面输入问题，点发送开始聊。")
                                    .font(.system(size: 13))
                                    .foregroundColor(.secondary)
                            }
                        }
                    }

                    ForEach(messages) { message in
                        messageBubble(message)
                    }

                    if isGenerating {
                        streamingBubble
                    }

                    if !errorText.isEmpty {
                        Card {
                            Text(errorText)
                                .font(.system(size: 13.5))
                                .foregroundColor(.red)
                        }
                    }

                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .onChange(of: streamingText) { _ in
                scrollToBottom(proxy)
            }
            .onChange(of: messages.count) { _ in
                scrollToBottom(proxy)
            }
            .onChange(of: isGenerating) { _ in
                scrollToBottom(proxy)
            }
            .onChange(of: errorText) { _ in
                scrollToBottom(proxy)
            }
        }
    }

    private var streamingBubble: some View {
        Card {
            VStack(alignment: .leading, spacing: 6) {
                if !streamingReasoning.isEmpty {
                    Text("思考")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(.secondary)
                    Text(streamingReasoning)
                        .font(.system(size: 12.5))
                        .foregroundColor(.secondary)
                }
                if !streamingText.isEmpty {
                    Text(streamingText)
                        .font(.system(size: 15))
                        .foregroundColor(.primary)
                } else {
                    Text(statusText.isEmpty ? "正在思考…" : statusText)
                        .font(.system(size: 13.5))
                        .foregroundColor(.secondary)
                }
                if !streamingText.isEmpty && !statusText.isEmpty {
                    Text(statusText)
                        .font(.system(size: 11.5))
                        .foregroundColor(.secondary)
                }
            }
        }
    }

    private func messageBubble(_ message: ChatMessage) -> some View {
        HStack {
            if message.role == "user" { Spacer(minLength: 40) }
            VStack(alignment: .leading, spacing: 6) {
                if message.role == "assistant" && !message.reasoning.isEmpty {
                    Text("思考")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(.secondary)
                    Text(message.reasoning)
                        .font(.system(size: 12.5))
                        .foregroundColor(.secondary)
                }
                Text(message.content.isEmpty ? "（空回复）" : message.content)
                    .font(.system(size: 15))
                    .foregroundColor(message.role == "user" ? .white : .primary)
                    .textSelection(.enabled)
            }
            .padding(12)
            .background(message.role == "user" ? Color.appAccent : Color.cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            if message.role != "user" { Spacer(minLength: 40) }
        }
    }

    private var composer: some View {
        VStack(spacing: 8) {
            if bot == nil {
                Card {
                    Text("找不到这个 Bot，请返回。")
                        .font(.system(size: 13))
                        .foregroundColor(.red)
                }
            } else if model == nil {
                Card {
                    Text("这个 Bot 还没绑定模型。请返回“对话”页，点“编辑”给 Bot 选择模型。")
                        .font(.system(size: 13))
                        .foregroundColor(.orange)
                }
            } else {
                HStack(alignment: .bottom, spacing: 8) {
                    TextField("发消息…", text: $input, axis: .vertical)
                        .lineLimit(1...5)
                        .font(.system(size: 15))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(Color.fieldBackground)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(Color(UIColor.separator).opacity(0.5), lineWidth: 0.5)
                        )
                        .disabled(isGenerating)
                    Button(isGenerating ? "停止" : "发送") {
                        if isGenerating {
                            stopGenerating()
                        } else {
                            sendMessage()
                        }
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor((isGenerating || !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) ? .white : .secondary)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 40)
                    .background((isGenerating || !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) ? Color.appAccent : Color(UIColor.tertiarySystemFill))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .disabled(!isGenerating && input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color(UIColor.systemBackground).ignoresSafeArea(edges: .bottom))
    }

    private var historySheet: some View {
        VStack(spacing: 0) {
            SheetHeader(title: "历史对话", subtitle: "点击切换；删除会移除该对话", onClose: { showHistory = false })
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(chats) { chat in
                        Card {
                            HStack(alignment: .top, spacing: 12) {
                                Button {
                                    chatId = chat.id
                                    errorText = ""
                                    showHistory = false
                                } label: {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(chat.title)
                                            .font(.system(size: 15, weight: .semibold))
                                            .foregroundColor(.primary)
                                        Text(formatTime(chat.updatedAt) + " · " + "\(chat.messages.count) 条消息")
                                            .font(.system(size: 12))
                                            .foregroundColor(.secondary)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .buttonStyle(.plain)
                                Button("删除") {
                                    deleteChat(chat.id)
                                }
                                .buttonStyle(.plain)
                                .font(.system(size: 13))
                                .foregroundColor(.red)
                            }
                        }
                    }
                    if chats.isEmpty {
                        Text("还没有历史对话")
                            .font(.system(size: 13))
                            .foregroundColor(.secondary)
                            .padding(.top, 20)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
        }
        .background(Color.appBackground.ignoresSafeArea())
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy) {
        DispatchQueue.main.async {
            withAnimation(.easeOut(duration: 0.15)) {
                proxy.scrollTo("bottom", anchor: .bottom)
            }
        }
    }

    private func ensureChat() -> String? {
        if let id = chatId, store.chat(botId: botId, chatId: id) != nil {
            return id
        }
        let created = store.createChat(botId: botId)
        chatId = created.id
        return created.id
    }

    private func startNewChat() {
        if isGenerating { stopGenerating() }
        let created = store.createChat(botId: botId)
        chatId = created.id
        input = ""
        errorText = ""
        streamingText = ""
        streamingReasoning = ""
        showHistory = false
    }

    private func deleteChat(_ id: String) {
        let wasCurrent = (chatId == id)
        store.deleteChat(botId: botId, chatId: id)
        if wasCurrent {
            if let next = store.chats(for: botId).first {
                chatId = next.id
            } else {
                chatId = store.createChat(botId: botId).id
            }
            errorText = ""
            streamingText = ""
            streamingReasoning = ""
        }
    }

    private func stopGenerating() {
        generationTask?.cancel()
        statusText = "正在停止…"
        if generationTask == nil {
            isGenerating = false
        }
    }

    private func sendMessage() {
        guard let bot = bot, let model = model else { return }
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isGenerating else { return }
        guard let cid = ensureChat() else { return }
        input = ""
        errorText = ""
        streamingText = ""
        streamingReasoning = ""
        isGenerating = true
        statusText = "正在思考…"
        store.appendMessage(
            botId: botId,
            chatId: cid,
            message: ChatMessage(id: uid("msg-"), role: "user", content: text, reasoning: "", ts: nowTS())
        )
        let cleanId = cid.replacingOccurrences(of: "[^A-Za-z0-9_-]", with: "", options: .regularExpression)
        let sessionId = "ses_" + String(cleanId.prefix(64))
        generationTask = Task { @MainActor in
            await generate(bot: bot, model: model, chatId: cid, sessionId: sessionId)
        }
    }

    private func buildAPIMessages(bot: BotConfig, history: [ChatMessage]) -> [[String: Any]] {
        var result: [[String: Any]] = []
        let system = bot.systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if !system.isEmpty {
            result.append(["role": "system", "content": system])
        }
        for message in history where message.role == "user" || message.role == "assistant" {
            if message.role == "assistant" && message.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                continue
            }
            result.append(["role": message.role, "content": message.content])
        }
        return result
    }

    private func extractPluginInput(_ arguments: String) -> String {
        guard let data = arguments.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) else {
            return arguments
        }
        if let dict = object as? [String: Any] {
            if let value = dict["input"] as? String { return value }
            if let value = dict["expression"] as? String { return value }
            if let value = dict["query"] as? String { return value }
            if dict.count == 1, let only = dict.values.first {
                if let value = only as? String { return value }
                if let encoded = try? JSONSerialization.data(withJSONObject: only, options: [.fragmentsAllowed]),
                   let text = String(data: encoded, encoding: .utf8) {
                    return text
                }
            }
            if let encoded = try? JSONSerialization.data(withJSONObject: dict, options: []),
               let text = String(data: encoded, encoding: .utf8) {
                return text
            }
        }
        if let value = object as? String { return value }
        return arguments
    }

    @MainActor
    private func generate(bot: BotConfig, model: ModelConfig, chatId cid: String, sessionId: String) async {
        let enabled = store.enabledPlugins()
        let tools: [[String: Any]] = enabled.map { plugin in
            let desc = plugin.desc.isEmpty ? plugin.name : plugin.desc
            let parameters: [String: Any] = [
                "type": "object",
                "properties": [
                    "input": ["type": "string", "description": "传给插件的输入内容"],
                ],
                "required": ["input"],
            ]
            let function: [String: Any] = [
                "name": plugin.id,
                "description": desc,
                "parameters": parameters,
            ]
            return ["type": "function", "function": function]
        }
        var useTools = !tools.isEmpty
        var retriedWithoutTools = false
        let history = store.chat(botId: botId, chatId: cid)?.messages ?? []
        var apiMessages = buildAPIMessages(bot: bot, history: history)
        var displayContent = ""
        var displayReasoning = ""
        var finished = false

        do {
            for _ in 0..<6 {
                var roundContent = ""
                var roundReasoning = ""
                var result: StreamResult? = nil

                while result == nil {
                    do {
                        let streamed = try await LLMClient.stream(
                            model: model,
                            messages: apiMessages,
                            tools: useTools ? tools : nil,
                            temperature: bot.temperature,
                            sessionId: sessionId,
                            onDelta: { piece, reasoning in
                                if !piece.isEmpty {
                                    roundContent += piece
                                    streamingText = joinText(displayContent, roundContent)
                                    statusText = "正在回答…"
                                }
                                if !reasoning.isEmpty {
                                    roundReasoning += reasoning
                                    streamingReasoning = joinText(displayReasoning, roundReasoning)
                                    if streamingText.isEmpty {
                                        statusText = "正在思考…"
                                    }
                                }
                            }
                        )
                        result = streamed
                    } catch let err as LLMError {
                        let lower = (err.detail + " " + err.message).lowercased()
                        let toolProblem = [400, 404, 422].contains(err.status) && (lower.contains("tool") || lower.contains("function"))
                        if useTools && !retriedWithoutTools && toolProblem {
                            retriedWithoutTools = true
                            useTools = false
                            roundContent = ""
                            roundReasoning = ""
                            streamingText = displayContent
                            streamingReasoning = displayReasoning
                            continue
                        }
                        throw err
                    }
                }

                guard let response = result else { break }
                displayContent = joinText(displayContent, response.content)
                displayReasoning = joinText(displayReasoning, response.reasoning)
                streamingText = displayContent
                streamingReasoning = displayReasoning

                if response.toolCalls.isEmpty {
                    finished = true
                    break
                }

                var assistantMessage: [String: Any] = [
                    "role": "assistant",
                    "content": response.content,
                ]
                assistantMessage["tool_calls"] = response.toolCalls.map { call -> [String: Any] in
                    return [
                        "id": call.id,
                        "type": "function",
                        "function": [
                            "name": call.name,
                            "arguments": call.arguments,
                        ],
                    ]
                }
                apiMessages.append(assistantMessage)

                for call in response.toolCalls {
                    let pluginName: String
                    if let found = store.allPlugins().first(where: { $0.id == call.name }) {
                        pluginName = found.name
                    } else {
                        pluginName = call.name
                    }
                    statusText = "正在调用插件：" + pluginName
                    let pluginInput = extractPluginInput(call.arguments)
                    let output = store.executePlugin(call.name, input: pluginInput)
                    apiMessages.append([
                        "role": "tool",
                        "tool_call_id": call.id,
                        "content": output,
                    ])
                }
            }

            if !finished && displayContent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                errorText = "模型没有返回内容，请重试或检查模型设置。"
            } else {
                let content = displayContent.trimmingCharacters(in: .whitespacesAndNewlines)
                if !content.isEmpty || !displayReasoning.isEmpty {
                    store.appendMessage(
                        botId: botId,
                        chatId: cid,
                        message: ChatMessage(id: uid("msg-"), role: "assistant", content: displayContent, reasoning: displayReasoning, ts: nowTS())
                    )
                }
            }
        } catch is CancellationError {
            saveStopped(chatId: cid, content: displayContent, reasoning: displayReasoning)
        } catch let err as LLMError {
            if err.message == "已停止" {
                saveStopped(chatId: cid, content: displayContent, reasoning: displayReasoning)
            } else {
                errorText = err.message
            }
        } catch {
            if Task.isCancelled || (error as NSError).code == NSURLErrorCancelled {
                saveStopped(chatId: cid, content: displayContent, reasoning: displayReasoning)
            } else {
                errorText = error.localizedDescription
            }
        }

        isGenerating = false
        streamingText = ""
        streamingReasoning = ""
        statusText = ""
        generationTask = nil
    }

    private func saveStopped(chatId cid: String, content: String, reasoning: String) {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty && reasoning.isEmpty { return }
        let text = trimmed.isEmpty ? "（已停止）" : content + "\n\n（已停止）"
        store.appendMessage(
            botId: botId,
            chatId: cid,
            message: ChatMessage(id: uid("msg-"), role: "assistant", content: text, reasoning: reasoning, ts: nowTS())
        )
    }
}
