import SwiftUI
import UIKit

struct RootView: View {
    @EnvironmentObject var store: AppStore
    @State private var tab: Int = 0
    @State private var openBotId: String? = nil
    @State private var openChatId: String? = nil

    private let tabTitles = ["对话", "模型", "插件", "升级", "设置"]

    var body: some View {
        ZStack {
            Color.appBackground.ignoresSafeArea()

            if let botId = openBotId {
                ChatView(botId: botId, initialChatId: openChatId, onBack: {
                    openBotId = nil
                    openChatId = nil
                })
            } else {
                VStack(spacing: 0) {
                    Group {
                        switch tab {
                        case 0:
                            BotsHomeView { botId, chatId in
                                openBotId = botId
                                openChatId = chatId
                            }
                        case 1:
                            ModelsView()
                        case 2:
                            PluginsView()
                        case 3:
                            UpgradeView()
                        default:
                            SettingsView()
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    Divider()

                    HStack(spacing: 0) {
                        ForEach(0..<tabTitles.count, id: \.self) { index in
                            Button(tabTitles[index]) {
                                tab = index
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 13.5, weight: tab == index ? .semibold : .regular))
                            .foregroundColor(tab == index ? .appAccent : .secondary)
                            .frame(maxWidth: .infinity, minHeight: 48)
                        }
                    }
                    .background(Color(UIColor.systemBackground).ignoresSafeArea(edges: .bottom))
                }
            }

            if let toast = store.toast {
                VStack {
                    Spacer()
                    Text(toast)
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Color.black.opacity(0.78))
                        .clipShape(Capsule())
                        .padding(.bottom, 70)
                }
                .allowsHitTesting(false)
            }
        }
    }
}

struct BotsHomeView: View {
    @EnvironmentObject var store: AppStore
    let onOpenBot: (String, String?) -> Void

    @State private var creating = false
    @State private var editingBot: BotConfig?
    @State private var deletingBot: BotConfig?

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(
                title: "对话",
                subtitle: "你的 Bot，点开就能聊",
                actionTitle: "新建 Bot",
                action: { creating = true }
            )
            ScrollView {
                VStack(spacing: 12) {
                    ForEach(store.data.bots) { bot in
                        botCard(bot)
                    }
                    Text("新建的 Bot 可以设置自己的性格、模型；所有对话保存在这台手机上。")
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
            BotEditorView(bot: nil)
        }
        .sheet(item: $editingBot) { bot in
            BotEditorView(bot: bot)
        }
        .alert(item: $deletingBot) { bot in
            Alert(
                title: Text("删除 Bot"),
                message: Text("删除“\(bot.name)”和它的全部对话？"),
                primaryButton: .destructive(Text("删除")) {
                    store.deleteBot(bot.id)
                },
                secondaryButton: .cancel(Text("取消"))
            )
        }
    }

    private func botCard(_ bot: BotConfig) -> some View {
        let chats = store.chats(for: bot.id)
        let boundModel = store.modelName(for: bot.modelId)
        return Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(bot.name)
                        .font(.system(size: 17, weight: .semibold))
                    Spacer()
                    Button("编辑") {
                        editingBot = bot
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundColor(.appAccent)
                }
                if !bot.desc.isEmpty {
                    Text(bot.desc)
                        .font(.system(size: 13.5))
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                }
                HStack(spacing: 8) {
                    Text(boundModel)
                        .font(.system(size: 12.5))
                        .foregroundColor(bot.modelId == nil ? .orange : .secondary)
                    Text("·")
                        .foregroundColor(.secondary)
                    Text("\(chats.count) 段对话")
                        .font(.system(size: 12.5))
                        .foregroundColor(.secondary)
                }
                HStack(spacing: 16) {
                    Button("开始对话") {
                        onOpenBot(bot.id, chats.first?.id)
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.appAccent)
                    Button("删除") {
                        deletingBot = bot
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 13.5))
                    .foregroundColor(.red)
                }
                .padding(.top, 2)
            }
        }
    }
}

struct BotEditorView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let bot: BotConfig?

    @State private var name: String = ""
    @State private var desc: String = ""
    @State private var systemPrompt: String = ""
    @State private var modelId: String? = nil
    @State private var temperature: Double = 0.7
    @State private var errorText: String = ""
    @State private var showDeleteConfirm = false
    @State private var initialized = false

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: bot == nil ? "新建 Bot" : "编辑 Bot", onClose: { dismiss() })

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        FieldLabel(text: "名称")
                        TextField("例如：小助手", text: $name)
                            .inputBox()
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        FieldLabel(text: "简介", optional: true)
                        TextField("显示在列表里的简介", text: $desc)
                            .inputBox()
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        FieldLabel(text: "系统提示词")
                        TextEditor(text: $systemPrompt)
                            .font(.system(size: 15))
                            .frame(minHeight: 110)
                            .inputBox(minHeight: 110)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        FieldLabel(text: "模型")
                        VStack(spacing: 0) {
                            selectRow(title: "不绑定模型", selected: modelId == nil) {
                                modelId = nil
                            }
                            ForEach(store.data.models) { model in
                                Divider()
                                selectRow(title: model.name + " · " + model.model, selected: modelId == model.id) {
                                    modelId = model.id
                                }
                            }
                        }
                        .background(Color.fieldBackground)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(Color(UIColor.separator).opacity(0.5), lineWidth: 0.5)
                        )
                        if store.data.models.isEmpty {
                            Text("还没有模型，请先到“模型”页添加。")
                                .font(.system(size: 12.5))
                                .foregroundColor(.orange)
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            FieldLabel(text: "温度")
                            Spacer()
                            Text(String(format: "%.1f", temperature))
                                .font(.system(size: 13))
                                .foregroundColor(.secondary)
                        }
                        Slider(value: $temperature, in: 0...2, step: 0.1)
                            .tint(.appAccent)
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

            HStack(spacing: 12) {
                if bot != nil {
                    Button("删除") {
                        showDeleteConfirm = true
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.red)
                }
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
            if let bot = bot {
                name = bot.name
                desc = bot.desc
                systemPrompt = bot.systemPrompt
                modelId = bot.modelId
                temperature = bot.temperature
            }
        }
        .alert("删除 Bot", isPresented: $showDeleteConfirm) {
            Button("取消", role: .cancel) {}
            Button("删除", role: .destructive) {
                if let bot = bot {
                    store.deleteBot(bot.id)
                }
                dismiss()
            }
        } message: {
            Text("会同时删除这个 Bot 的全部对话，无法恢复。")
        }
    }

    private func selectRow(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                    .font(.system(size: 15))
                    .foregroundColor(.primary)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                if selected {
                    Text("已选")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(.appAccent)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func save() {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanName.isEmpty {
            errorText = "请填写 Bot 名称"
            return
        }
        let ts = nowTS()
        let next = BotConfig(
            id: bot?.id ?? uid("bot-"),
            name: cleanName,
            desc: desc.trimmingCharacters(in: .whitespacesAndNewlines),
            systemPrompt: systemPrompt,
            modelId: modelId,
            temperature: temperature,
            disabledPlugins: bot?.disabledPlugins ?? [],
            createdAt: bot?.createdAt ?? ts,
            updatedAt: ts
        )
        store.upsertBot(next)
        dismiss()
    }
}
