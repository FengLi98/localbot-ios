import Foundation
import JavaScriptCore

// MARK: - 控制台输出行

struct ConsoleLine: Identifiable, Hashable {
    let id = UUID()
    let text: String
    let isError: Bool
    let time: Date
}

// MARK: - 插件安装器 / 控制台引擎

@MainActor
final class PluginConsole: ObservableObject {

    static let shared = PluginConsole()

    @Published var lines: [ConsoleLine] = []

    private let fm = FileManager.default

    var pluginsRoot: URL {
        let base = fm.urls(for: .documentDirectory, in: .userDomainMask).first ?? fm.temporaryDirectory
        let dir = base.appendingPathComponent("Plugins", isDirectory: true)
        if !fm.fileExists(atPath: dir.path) {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    // MARK: 输出

    func log(_ text: String, error: Bool = false) {
        lines.append(ConsoleLine(text: text, isError: error, time: Date()))
        if lines.count > 300 { lines.removeFirst(lines.count - 300) }
    }

    func clear() {
        lines.removeAll()
    }

    // MARK: 命令分发

    func run(_ raw: String, store: AppStore) {
        let input = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if input.isEmpty { return }
        log("> " + input)

        let parts = input.components(separatedBy: " ")
        let cmd = parts[0].lowercased()
        let rest = parts.dropFirst().joined(separator: " ").trimmingCharacters(in: .whitespaces)

        do {
            switch cmd {
            case "help":
                log("""
                命令：
                list                 列出已装插件
                install             从“文件”选一个插件 zip 安装
                install-text        粘贴 JS 代码建一个临时插件
                enable <id>          启用插件
                disable <id>         停用插件
                remove <id>          卸载插件
                run <id> [参数]      执行插件 run(input)
                eval <js代码>        直接执行一段 JS（真执行）
                reload               重新扫描插件目录
                clear                清空输出
                """)
            case "list":
                listPlugins()
            case "install":
                log("在控制台里点“导入 zip”选文件；命令行 install 需要文件选择器。")
            case "install-text":
                log("在控制台里点“粘贴代码”按钮来建插件。")
            case "enable":
                try setEnabled(id: rest, enabled: true)
            case "disable":
                try setEnabled(id: rest, enabled: false)
            case "remove":
                try remove(id: rest)
            case "reload":
                log("已重新扫描：" + "\(scanPlugins().count) 个插件")
            case "run":
                let pieces = rest.split(separator: " ", maxSplits: 1).map(String.init)
                guard let pid = pieces.first, !pid.isEmpty else {
                    log("用法：run <id> [参数]", error: true); return
                }
                let arg = pieces.count > 1 ? pieces[1] : ""
                let out = store.executePlugin(pid, input: arg)
                log(out.isEmpty ? "(无输出)" : out)
            case "eval":
                let out = evalJS(rest)
                log(out.isEmpty ? "(无输出)" : out)
            default:
                // 直接输入一段 JS，当 eval 执行
                if input.contains("(") || input.contains("=") || input.contains(";") {
                    let out = evalJS(input)
                    log(out.isEmpty ? "(无输出)" : out)
                } else {
                    log("未知命令：\(cmd)（help 看帮助）", error: true)
                }
            }
        } catch {
            log("错误：" + error.localizedDescription, error: true)
        }
    }

    // MARK: 插件目录

    struct PluginMeta {
        var id: String
        var name: String
        var version: String
        var entry: String
        var enabled: Bool
        var desc: String
    }

    func scanPlugins() -> [PluginMeta] {
        var result: [PluginMeta] = []
        guard let dirs = try? fm.contentsOfDirectory(at: pluginsRoot, includingPropertiesForKeys: nil) else { return result }
        for d in dirs where d.hasDirectoryPath {
            let meta = d.appendingPathComponent("plugin.json")
            if let data = try? Data(contentsOf: meta),
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                result.append(PluginMeta(
                    id: (obj["id"] as? String) ?? d.lastPathComponent,
                    name: (obj["name"] as? String) ?? d.lastPathComponent,
                    version: (obj["version"] as? String) ?? "1.0",
                    entry: (obj["entry"] as? String) ?? "main.js",
                    enabled: (obj["enabled"] as? Bool) ?? true,
                    desc: (obj["description"] as? String) ?? ""
                ))
            } else {
                result.append(PluginMeta(id: d.lastPathComponent, name: d.lastPathComponent,
                                         version: "?", entry: "main.js", enabled: true, desc: ""))
            }
        }
        return result.sorted { $0.id < $1.id }
    }

    private func listPlugins() {
        let list = scanPlugins()
        if list.isEmpty { log("还没有插件"); return }
        for p in list {
            log("\(p.id)  \(p.name)  v\(p.version)  \(p.enabled ? "启用" : "停用")  \(p.desc)")
        }
    }

    private func setEnabled(id: String, enabled: Bool) throws {
        guard !id.isEmpty else { throw NSError(domain: "console", code: 1, userInfo: [NSLocalizedDescriptionKey: "用法：enable/disable <id>"]) }
        let meta = pluginsRoot.appendingPathComponent(id, isDirectory: true).appendingPathComponent("plugin.json")
        guard fm.fileExists(atPath: meta.path) else {
            throw NSError(domain: "console", code: 2, userInfo: [NSLocalizedDescriptionKey: "没有这个插件：\(id)"])
        }
        var obj = (try? JSONSerialization.jsonObject(with: Data(contentsOf: meta)) as? [String: Any]) ?? [:]
        obj["enabled"] = enabled
        let data = try JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted])
        try data.write(to: meta, options: .atomic)
        log("已\(enabled ? "启用" : "停用")：\(id)")
    }

    private func remove(id: String) throws {
        guard !id.isEmpty else { throw NSError(domain: "console", code: 1, userInfo: [NSLocalizedDescriptionKey: "用法：remove <id>"]) }
        let dir = pluginsRoot.appendingPathComponent(id, isDirectory: true)
        guard fm.fileExists(atPath: dir.path) else {
            throw NSError(domain: "console", code: 2, userInfo: [NSLocalizedDescriptionKey: "没有这个插件：\(id)"])
        }
        try fm.removeItem(at: dir)
        log("已卸载：\(id)")
    }

    // MARK: 安装

    func installZip(from zipURL: URL) throws {
        let tmp = fm.temporaryDirectory.appendingPathComponent("plugin_\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tmp, withIntermediateDirectories: true)

        try UnZip.extract(zip: zipURL, to: tmp)

        let root = try locatePluginRoot(tmp)
        let metaURL = root.appendingPathComponent("plugin.json")
        guard let metaData = try? Data(contentsOf: metaURL),
              let obj = try? JSONSerialization.jsonObject(with: metaData) as? [String: Any],
              let pid = obj["id"] as? String, !pid.isEmpty else {
            throw NSError(domain: "console", code: 4, userInfo: [NSLocalizedDescriptionKey: "插件包缺少有效的 plugin.json（需要 id 字段）"])
        }

        let entry = (obj["entry"] as? String) ?? "main.js"
        guard fm.fileExists(atPath: root.appendingPathComponent(entry).path) else {
            throw NSError(domain: "console", code: 5, userInfo: [NSLocalizedDescriptionKey: "找不到入口文件：\(entry)"])
        }

        let dest = pluginsRoot.appendingPathComponent(pid, isDirectory: true)
        if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
        try fm.copyItem(at: root, to: dest)
        try? fm.removeItem(at: tmp)

        log("已安装插件：\(pid)（\(obj["name"] as? String ?? pid)）")
    }

    private func locatePluginRoot(_ dir: URL) throws -> URL {
        if fm.fileExists(atPath: dir.appendingPathComponent("plugin.json").path) { return dir }
        let subs = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        for s in subs where s.hasDirectoryPath &&
            fm.fileExists(atPath: s.appendingPathComponent("plugin.json").path) {
            return s
        }
        return dir
    }

    /// 用粘贴的一段 JS 建一个临时插件
    func installTextPlugin(code: String, id: String) throws {
        let pid = id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "temp-\(Int(Date().timeIntervalSince1970))" : id
        let dest = pluginsRoot.appendingPathComponent(pid, isDirectory: true)
        try fm.createDirectory(at: dest, withIntermediateDirectories: true)
        let meta: [String: Any] = ["id": pid, "name": pid, "version": "1.0", "entry": "main.js", "enabled": true, "description": "控制台导入"]
        let data = try JSONSerialization.data(withJSONObject: meta, options: [.prettyPrinted])
        try data.write(to: dest.appendingPathComponent("plugin.json"), options: .atomic)
        try code.write(to: dest.appendingPathComponent("main.js"), atomically: true, encoding: .utf8)
        log("已建插件：\(pid)")
    }

    // MARK: 直接执行 JS

    func evalJS(_ code: String) -> String {
        guard let ctx = JSContext() else { return "JS 引擎不可用" }
        var outputs: [String] = []

        let printBlock: @convention(block) (String) -> Void = { s in
            outputs.append(s)
        }
        ctx.setObject(unsafeBitCast(printBlock, to: AnyObject.self), forKeyedSubscript: "nativeLog" as NSString)
        ctx.evaluateScript("""
        var console = { log: function(){ var a=[]; for (var i=0;i<arguments.length;i++) a.push(String(arguments[i])); nativeLog(a.join(' ')); } };
        """)

        ctx.exception = nil
        let start = Date()
        var result = ctx.evaluateScript(code)?.toString() ?? ""
        if let ex = ctx.exception {
            result = "JS 错误：" + (ex.toString() ?? "未知")
        }
        let ms = Int(Date().timeIntervalSince(start) * 1000)
        var all = outputs
        if !result.isEmpty { all.append(result) }
        if all.isEmpty { all.append("(执行完成，无返回值，\(ms)ms)") }
        else { all.append("[\(ms)ms]") }
        return all.joined(separator: "\n")
    }
}

// MARK: - Zip 解压（zlib raw inflate）

import zlib

enum UnZipError: LocalizedError {
    case notZip
    case badLocalHeader
    case inflateFailed(Int32)
    var errorDescription: String? {
        switch self {
        case .notZip: return "不是可读的 zip 文件"
        case .badLocalHeader: return "zip 本地文件头损坏"
        case .inflateFailed(let c): return "解压失败（zlib \(c)）"
        }
    }
}

enum UnZip {

    static func extract(zip: URL, to dest: URL) throws {
        let data = try Data(contentsOf: zip)
        let n = data.count
        guard n > 22 else { throw UnZipError.notZip }

        // 找 EOCD 签名 0x06054b50
        var eocd = -1
        var i = n - 22
        let low = max(0, n - 65557)
        while i >= low {
            if data[i] == 0x50 && data[i+1] == 0x4b && data[i+2] == 0x05 && data[i+3] == 0x06 { eocd = i; break }
            i -= 1
        }
        guard eocd >= 0 else { throw UnZipError.notZip }

        let total = Int(u16(data, eocd + 10))
        let cdOffset = Int(u32(data, eocd + 16))
        guard cdOffset >= 0, cdOffset + 46 <= n else { throw UnZipError.notZip }

        var p = cdOffset
        for _ in 0..<total {
            guard p + 46 <= n else { throw UnZipError.notZip }
            let method = Int(u16(data, p + 10))
            let compSize = Int(u32(data, p + 20))
            let uncompSize = Int(u32(data, p + 24))
            let nameLen = Int(u16(data, p + 28))
            let extraLen = Int(u16(data, p + 30))
            let commentLen = Int(u16(data, p + 32))
            let localOff = Int(u32(data, p + 42))
            guard p + 46 + nameLen <= n else { throw UnZipError.notZip }
            let name = String(decoding: data.subdata(in: (p + 46)..<(p + 46 + nameLen)), as: UTF8.self)
            p += 46 + nameLen + extraLen + commentLen

            if name.hasSuffix("/") || name.contains("..") || name.hasPrefix("/") { continue }
            guard localOff + 30 <= n else { throw UnZipError.badLocalHeader }
            let lName = Int(u16(data, localOff + 26))
            let lExtra = Int(u16(data, localOff + 28))
            let start = localOff + 30 + lName + lExtra
            guard start + compSize <= n else { throw UnZipError.badLocalHeader }
            let comp = data.subdata(in: start..<(start + compSize))

            var out = comp
            if method == 8 {
                out = try inflateRaw(comp, expected: uncompSize)
            } else if method != 0 {
                throw UnZipError.inflateFailed(-1)
            }

            let outURL = dest.appendingPathComponent(name)
            let parent = outURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
            try out.write(to: outURL, options: .atomic)
        }
    }

    /// zlib raw inflate（无 zlib 头，纯 deflate）
    private static func inflateRaw(_ comp: Data, expected: Int) throws -> Data {
        let cap = max(expected, 1024)
        var out = Data(count: cap)
        var stream = z_stream()
        let initRes = inflateInit2_(&stream, -MAX_WBITS, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size))
        guard initRes == Z_OK else { throw UnZipError.inflateFailed(initRes) }
        defer { inflateEnd(&stream) }

        var produced = 0
        let status: Int32 = comp.withUnsafeBytes { (src: UnsafeRawBufferPointer) -> Int32 in
            guard let srcPtr = src.bindMemory(to: Bytef.self).baseAddress else { return Z_DATA_ERROR }
            stream.next_in = UnsafeMutablePointer(mutating: srcPtr)
            stream.avail_in = uInt(comp.count)
            var code: Int32 = Z_OK
            while true {
                if produced >= cap { break }
                let remaining = cap - produced
                out.withUnsafeMutableBytes { (dst: UnsafeMutableRawBufferPointer) in
                    let dstPtr = dst.bindMemory(to: Bytef.self).baseAddress!.advanced(by: produced)
                    stream.next_out = dstPtr
                    stream.avail_out = uInt(remaining)
                    code = inflate(&stream, Z_NO_FLUSH)
                    produced += remaining - Int(stream.avail_out)
                }
                if code == Z_STREAM_END { break }
                if code != Z_OK { break }
                if stream.avail_in == 0 && stream.avail_out == remaining { break }
            }
            return code
        }
        if status != Z_STREAM_END && status != Z_OK { throw UnZipError.inflateFailed(status) }
        out.count = produced
        return out
    }

    private static func u16(_ d: Data, _ o: Int) -> UInt16 {
        return UInt16(d[d.startIndex + o]) | (UInt16(d[d.startIndex + o + 1]) << 8)
    }
    private static func u32(_ d: Data, _ o: Int) -> UInt32 {
        return UInt32(d[d.startIndex + o]) | (UInt32(d[d.startIndex + o + 1]) << 8)
            | (UInt32(d[d.startIndex + o + 2]) << 16) | (UInt32(d[d.startIndex + o + 3]) << 24)
    }
}
