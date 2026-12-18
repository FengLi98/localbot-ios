import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject var store: AppStore
    @State private var shareItems: [Any] = []
    @State private var showShare: Bool = false
    @State private var showImport: Bool = false
    @State private var showClearConfirm: Bool = false
    @State private var message: String = ""

    private var chatCount: Int {
        return store.data.chats.values.reduce(0) { $0 + $1.count }
    }

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "设置", subtitle: "本机数据与备份")
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Card {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("本地Bot")
                                .font(.system(size: 20, weight: .bold))
                            Text("版本 1.0 · 原生版")
                                .font(.system(size: 12.5))
                                .foregroundColor(.secondary)
                            Divider()
                            infoRow("模型", "\(store.data.models.count) 个")
                            infoRow("Bot", "\(store.data.bots.count) 个")
                            infoRow("对话", "\(chatCount) 段")
                            infoRow("自定义插件", "\(store.data.customPlugins.count) 个")
                        }
                    }

                    Text("数据")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.secondary)
                        .padding(.top, 4)

                    Card {
                        VStack(alignment: .leading, spacing: 10) {
                            PrimaryTextButton(title: "导出备份") {
                                exportBackup()
                            }
                            PrimaryTextButton(title: "导入备份") {
                                showImport = true
                            }
                            Text("备份包含模型 API Key、Bot、对话、插件和升级记录，请妥善保管。")
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                        }
                    }

                    if !message.isEmpty {
                        Text(message)
                            .font(.system(size: 13))
                            .foregroundColor(.secondary)
                    }

                    Button("清除所有数据") {
                        showClearConfirm = true
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.red)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Color.red.opacity(0.10))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                    Card {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("说明")
                                .font(.system(size: 14, weight: .semibold))
                            Text("所有数据保存在这台手机上；只有模型请求需要联网。")
                                .font(.system(size: 13))
                                .foregroundColor(.secondary)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
        }
        .sheet(isPresented: $showShare) {
            ShareSheet(items: shareItems)
        }
        .fileImporter(isPresented: $showImport, allowedContentTypes: [.json]) { result in
            importBackup(result)
        }
        .alert("清除所有数据", isPresented: $showClearConfirm) {
            Button("取消", role: .cancel) {}
            Button("清除", role: .destructive) {
                store.clearAllData()
                message = "已清除所有数据"
                store.showToast("已清除所有数据")
            }
        } message: {
            Text("会删除所有模型、Bot、对话、插件和升级记录，无法恢复。")
        }
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 13.5))
                .foregroundColor(.secondary)
            Spacer()
            Text(value)
                .font(.system(size: 13.5, weight: .medium))
                .foregroundColor(.primary)
        }
    }

    private func exportBackup() {
        do {
            let url = try store.backupFileURL()
            shareItems = [url]
            showShare = true
            message = ""
        } catch {
            message = "导出失败：" + error.localizedDescription
        }
    }

    private func importBackup(_ result: Result<URL, Error>) {
        switch result {
        case .failure(let error):
            message = "导入失败：" + error.localizedDescription
        case .success(let url):
            let accessing = url.startAccessingSecurityScopedResource()
            defer {
                if accessing {
                    url.stopAccessingSecurityScopedResource()
                }
            }
            do {
                let raw = try Data(contentsOf: url)
                try store.importBackupData(raw)
                message = "备份已导入"
                store.showToast("备份已导入")
            } catch {
                message = "导入失败：" + error.localizedDescription
            }
        }
    }
}
