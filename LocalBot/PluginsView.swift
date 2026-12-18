import SwiftUI
import UIKit

struct PluginsView: View {
    @EnvironmentObject var store: AppStore
    @State private var creating = false
    @State private var editingPlugin: CustomPlugin?
    @State private var deletingPlugin: CustomPlugin?
    @State private var showConsole = false

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(
                title: "插件",
                subtitle: "内置插件和自己编写的 JavaScript 插件",
                actionTitle: "新建插件",
                action: { creating = true }
            )
            Button("控制台：安装 / 运行插件") {
                showConsole = true
            }
            .buttonStyle(.plain)
            .font(.system(size: 14.5, weight: .semibold))
            .foregroundColor(.appAccent)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.bottom, 6)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("内置插件")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.secondary)
                    ForEach(builtinPlugins) { item in
                        pluginCard(
                            id: item.id,
                            name: item.name,
                            desc: item.desc,
                            custom: nil
                        )
                    }

                    Text("自定义插件")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.secondary)
                        .padding(.top, 6)

                    if store.data.customPlugins.isEmpty {
                        Card {
                            Text("还没有自定义插件。点右上角“新建插件”，写一个 JavaScript 函数，就能让模型调用它。")
                                .font(.system(size: 13))
                                .foregroundColor(.secondary)
                        }
                    }

                    ForEach(store.data.customPlugins) { plugin in
                        pluginCard(
                            id: plugin.id,
                            name: plugin.name,
                            desc: plugin.desc.isEmpty ? "自定义插件" : plugin.desc,
                            custom: plugin
                        )
                    }

                    Text("插件说明：自定义插件需要定义 function run(input, ctx)。ctx.now() 返回当前时间；ctx.getData(key) 和 ctx.setData(key, value) 用来保存插件数据；ctx.random() 返回 0 到 1 的随机数。")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                        .padding(.top, 4)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
        }
        .fullScreenCover(isPresented: $showConsole) {
            PluginConsoleView().environmentObject(store)
        }
        .sheet(isPresented: $creating) {
            PluginEditorView(plugin: nil)
        }
        .sheet(item: $editingPlugin) { plugin in
            PluginEditorView(plugin: plugin)
        }
        .alert(item: $deletingPlugin) { plugin in
            Alert(
                title: Text("删除插件"),
                message: Text("删除“\(plugin.name)”？"),
                primaryButton: .destructive(Text("删除")) {
                    store.deletePlugin(plugin.id)
                },
                secondaryButton: .cancel(Text("取消"))
            )
        }
    }

    private func pluginCard(id: String, name: String, desc: String, custom: CustomPlugin?) -> some View {
        let enabled = store.isPluginEnabled(id)
        return Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(name)
                        .font(.system(size: 16, weight: .semibold))
                    Spacer()
                    Button(enabled ? "已启用" : "已停用") {
                        store.togglePlugin(id)
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(enabled ? .green : .secondary)
                }
                Text(desc)
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
                if let custom = custom {
                    HStack(spacing: 16) {
                        Button("编辑") {
                            editingPlugin = custom
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundColor(.appAccent)
                        Button("删除") {
                            deletingPlugin = custom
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
}

struct PluginEditorView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let plugin: CustomPlugin?

    @State private var name: String = ""
    @State private var desc: String = ""
    @State private var code: String = ""
    @State private var errorText: String = ""
    @State private var initialized: Bool = false
    @State private var newId: String = uid("custom-")
    @State private var createdAt: Double = nowTS()

    private let defaultCode = """
function run(input, ctx) {
  return "你输入的是：" + input + "，当前时间：" + ctx.now();
}
"""

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: plugin == nil ? "新建插件" : "编辑插件", subtitle: "JavaScript 插件", onClose: { dismiss() })

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        FieldLabel(text: "名称")
                        TextField("例如：转大写", text: $name)
                            .inputBox()
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        FieldLabel(text: "说明", optional: true)
                        TextField("告诉模型这个插件能做什么", text: $desc)
                            .inputBox()
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        FieldLabel(text: "插件代码")
                        TextEditor(text: $code)
                            .font(.system(size: 13, design: .monospaced))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .frame(minHeight: 240)
                            .inputBox(minHeight: 240)
                    }

                    Text("插件需要定义 function run(input, ctx)，返回文本结果。\nctx.now()：当前时间字符串\nctx.getData(key) / ctx.setData(key, value)：读写插件自己的数据\nctx.random()：0 到 1 的随机数")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)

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
                if plugin != nil {
                    Button("删除") {
                        if let plugin = plugin {
                            store.deletePlugin(plugin.id)
                        }
                        dismiss()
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
            if let plugin = plugin {
                name = plugin.name
                desc = plugin.desc
                code = plugin.code
                newId = plugin.id
                createdAt = plugin.createdAt
            } else {
                code = defaultCode
            }
        }
    }

    private func save() {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanCode = code.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanName.isEmpty {
            errorText = "请填写插件名称"
            return
        }
        if cleanCode.isEmpty {
            errorText = "请填写插件代码"
            return
        }
        let next = CustomPlugin(
            id: plugin?.id ?? newId,
            name: cleanName,
            desc: desc.trimmingCharacters(in: .whitespacesAndNewlines),
            code: cleanCode,
            createdAt: plugin?.createdAt ?? createdAt
        )
        store.upsertPlugin(next)
        dismiss()
    }
}
