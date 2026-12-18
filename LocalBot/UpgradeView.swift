import SwiftUI
import UIKit

struct UpgradeView: View {
    @EnvironmentObject var store: AppStore
    @State private var packageText: String = ""
    @State private var message: String = ""
    @State private var isError: Bool = false
    @State private var showResetConfirm: Bool = false

    private let samplePackage = """
{
  "app": "localbot-ios",
  "version": "1.1",
  "note": "示例：新增转大写插件",
  "plugins": [
    {
      "id": "custom-uppercase",
      "name": "转大写",
      "description": "把输入的文字全部转成大写",
      "code": "function run(input, ctx) { return String(input).toUpperCase(); }"
    }
  ]
}
"""

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "升级", subtitle: "安装插件升级包")
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Card {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("升级包说明")
                                .font(.system(size: 15, weight: .semibold))
                            Text("原生 App 本体不能自己改写；升级包用于安装或更新自定义插件。安装升级会保留已有的模型、Bot、对话和设置。")
                                .font(.system(size: 13))
                                .foregroundColor(.secondary)
                            Text("升级包格式：app 为 localbot-ios，包含 version、note 和 plugins（id、name、description、code）。")
                                .font(.system(size: 12.5))
                                .foregroundColor(.secondary)
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        FieldLabel(text: "升级包 JSON")
                        TextEditor(text: $packageText)
                            .font(.system(size: 13, design: .monospaced))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .frame(minHeight: 180)
                            .inputBox(minHeight: 180)
                    }

                    HStack(spacing: 16) {
                        Button("粘贴") {
                            if let text = UIPasteboard.general.string, !text.isEmpty {
                                packageText = text
                                message = ""
                            } else {
                                message = "剪贴板里没有文本"
                                isError = true
                            }
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.appAccent)

                        Button("填入示例") {
                            packageText = samplePackage
                            message = ""
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.appAccent)

                        Spacer()

                        Button("安装升级包") {
                            install()
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(Color.appAccent)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }

                    if !message.isEmpty {
                        Text(message)
                            .font(.system(size: 13))
                            .foregroundColor(isError ? .red : .green)
                    }

                    HStack {
                        Text("升级记录")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.secondary)
                        Spacer()
                        Button("恢复内置") {
                            showResetConfirm = true
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 13))
                        .foregroundColor(.red)
                    }
                    .padding(.top, 6)

                    if sortedRecords.isEmpty {
                        Card {
                            Text("还没有升级记录。")
                                .font(.system(size: 13))
                                .foregroundColor(.secondary)
                        }
                    } else {
                        ForEach(sortedRecords) { record in
                            Card {
                                VStack(alignment: .leading, spacing: 5) {
                                    HStack {
                                        Text("版本 " + record.version)
                                            .font(.system(size: 14.5, weight: .semibold))
                                        Spacer()
                                        Text(formatDateTime(record.installedAt))
                                            .font(.system(size: 12))
                                            .foregroundColor(.secondary)
                                    }
                                    Text("插件 " + "\(record.pluginCount)" + " 个")
                                        .font(.system(size: 12.5))
                                        .foregroundColor(.secondary)
                                    if !record.note.isEmpty {
                                        Text(record.note)
                                            .font(.system(size: 13))
                                            .foregroundColor(.primary)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
        }
        .alert("恢复内置", isPresented: $showResetConfirm) {
            Button("取消", role: .cancel) {}
            Button("恢复", role: .destructive) {
                store.resetCustomizations()
                message = "已恢复内置插件"
                isError = false
                store.showToast("已恢复内置插件")
            }
        } message: {
            Text("会删除所有自定义插件、升级记录和插件数据；模型、Bot 和对话保留。")
        }
    }

    private var sortedRecords: [UpgradeRecord] {
        return store.data.upgradeHistory.sorted(by: { $0.installedAt > $1.installedAt })
    }

    private func install() {
        let raw = packageText.trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.isEmpty {
            message = "请先粘贴升级包 JSON"
            isError = true
            return
        }
        do {
            let data = Data(raw.utf8)
            let package = try JSONDecoder().decode(UpgradePackage.self, from: data)
            let count = try store.installUpgrade(package)
            message = "升级已安装：版本 " + package.version + "，新增/更新了 " + "\(count)" + " 个插件。"
            isError = false
            packageText = ""
            store.showToast("升级已安装")
        } catch {
            message = "安装失败：" + error.localizedDescription
            isError = true
        }
    }
}
