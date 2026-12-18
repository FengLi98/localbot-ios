import SwiftUI
import UniformTypeIdentifiers

// MARK: - 插件控制台界面

struct PluginConsoleView: View {
    @EnvironmentObject var store: AppStore
    @StateObject private var console = PluginConsole.shared
    @Environment(\.presentationMode) private var presentation

    @State private var command: String = ""
    @State private var showFilePicker = false
    @State private var showPaste = false
    @State private var pasteText: String = ""
    @State private var pasteId: String = ""

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: "插件控制台", subtitle: "输入命令，或用按钮导入 zip / 粘贴 JS") {
                presentation.wrappedValue.dismiss()
            }

            // 快捷按钮
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ChipButton(title: "导入 zip", active: false) { showFilePicker = true }
                    ChipButton(title: "粘贴 JS", active: false) { showPaste = true }
                    ChipButton(title: "list", active: false) { console.run("list", store: store) }
                    ChipButton(title: "help", active: false) { console.run("help", store: store) }
                    ChipButton(title: "清空", active: false) { console.clear() }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
            }

            // 输出区
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 6) {
                    if console.lines.isEmpty {
                        Text("还没有输出。输入 help 看命令。")
                            .font(.system(size: 13))
                            .foregroundColor(.secondary)
                            .padding(.top, 12)
                    }
                    ForEach(console.lines) { line in
                        Text(line.text)
                            .font(.system(size: 12.5, design: .monospaced))
                            .foregroundColor(line.isError ? .red : .primary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color(UIColor.tertiarySystemFill).opacity(0.5))
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
            }
            .background(Color.appBackground)

            Divider()

            // 命令输入
            HStack(spacing: 8) {
                TextField("输入命令…", text: $command)
                    .font(.system(size: 13.5))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                    .onSubmit { send() }
                    .inputBox(minHeight: 40)
                Button("运行") { send() }
                    .buttonStyle(.plain)
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color.appAccent)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .background(Color.appBackground.ignoresSafeArea())
        .fileImporter(isPresented: $showFilePicker,
                      allowedContentTypes: [.zip, .archive, .item],
                      allowsMultipleSelection: false) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first { importZip(url) }
            case .failure(let err):
                console.log("选择文件失败：" + err.localizedDescription, error: true)
            }
        }
        .sheet(isPresented: $showPaste) {
            pasteSheet
        }
    }

    private var pasteSheet: some View {
        VStack(spacing: 12) {
            SheetHeader(title: "粘贴 JS 代码", subtitle: "直接建一个插件并写入 main.js") {
                showPaste = false
            }
            TextField("插件 id（可留空）", text: $pasteId)
                .font(.system(size: 13.5))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .inputBox(minHeight: 38)
                .padding(.horizontal, 16)
            TextEditor(text: $pasteText)
                .font(.system(size: 12.5, design: .monospaced))
                .frame(maxWidth: .infinity, minHeight: 220, maxHeight: 300)
                .padding(.horizontal, 12)
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Color(UIColor.separator).opacity(0.5), lineWidth: 0.5)
                        .padding(.horizontal, 16)
                )
                .padding(.horizontal, 16)
            HStack {
                Spacer()
                Button("取消") { showPaste = false }
                    .buttonStyle(.plain)
                    .foregroundColor(.secondary)
                Button("保存") {
                    let code = pasteText
                    let pid = pasteId
                    do {
                        try console.installTextPlugin(code: code, id: pid)
                    } catch {
                        console.log("保存失败：" + error.localizedDescription, error: true)
                    }
                    showPaste = false
                }
                .buttonStyle(.plain)
                .foregroundColor(.appAccent)
                .padding(.leading, 16)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
        }
        .background(Color.appBackground.ignoresSafeArea())
    }

    private func send() {
        let text = command
        command = ""
        console.run(text, store: store)
    }

    private func importZip(_ url: URL) {
        do {
            let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("src_\(UUID().uuidString).zip")
            try? FileManager.default.copyItem(at: url, to: tmp)
            try console.installZip(from: tmp)
            try? FileManager.default.removeItem(at: tmp)
        } catch {
            console.log("安装失败：" + error.localizedDescription, error: true)
        }
    }
}
