import Foundation
import JavaScriptCore

extension AppStore {
    func executePlugin(_ id: String, input: String) -> String {
        if builtinPlugins.contains(where: { $0.id == id }) {
            return runBuiltinPlugin(id, input: input)
        }
        guard let plugin = data.customPlugins.first(where: { $0.id == id }) else {
            return "找不到插件：\(id)"
        }
        return runCustomPlugin(plugin, input: input)
    }

    private func runBuiltinPlugin(_ id: String, input: String) -> String {
        switch id {
        case "calculator":
            return runCalculator(input)
        case "time":
            let f = DateFormatter()
            f.locale = Locale(identifier: "zh_CN")
            f.dateFormat = "yyyy年M月d日 EEEE HH:mm:ss"
            return f.string(from: Date())
        case "random":
            let numbers = input.components(separatedBy: CharacterSet.decimalDigits.inverted).filter { !$0.isEmpty }
            var upper = 100
            if let first = numbers.first, let parsed = Int(first), parsed >= 2 {
                upper = min(parsed, 1_000_000)
            }
            return "0 到 \(upper - 1) 之间的随机数：\(Int.random(in: 0..<upper))"
        case "notes":
            return runNotes(input)
        default:
            return "未知插件：\(id)"
        }
    }

    private func runCalculator(_ input: String) -> String {
        let allowed = CharacterSet(charactersIn: "0123456789+-*/(). %")
        let expr = String(input.unicodeScalars.filter { allowed.contains($0) })
        let trimmed = expr.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return "请输入数学表达式，例如 1+2*3"
        }
        guard let ctx = JSContext() else { return "计算器不可用" }
        let script = "(function(){ try { var v = (\(trimmed)); if (typeof v === 'number' && isFinite(v)) return String(v); return '表达式无效'; } catch (e) { return '表达式无效'; } })()"
        if let result = ctx.evaluateScript(script)?.toString(), !result.isEmpty {
            return result
        }
        return "表达式无效"
    }

    private func runNotes(_ input: String) -> String {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            let old = pluginDataValue(pluginId: "notes", key: "items")
            return old.isEmpty ? "还没有笔记" : old
        }
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日 HH:mm"
        let line = f.string(from: Date()) + " " + text
        let old = pluginDataValue(pluginId: "notes", key: "items")
        let next = old.isEmpty ? line : old + "\n" + line
        setPluginDataValue(pluginId: "notes", key: "items", value: next)
        return "已记下：" + text
    }

    private func runCustomPlugin(_ plugin: CustomPlugin, input: String) -> String {
        guard let ctx = JSContext() else { return "插件运行环境创建失败" }

        let nowBlock: @convention(block) () -> String = {
            let f = DateFormatter()
            f.locale = Locale(identifier: "zh_CN")
            f.dateFormat = "yyyy-MM-dd HH:mm:ss"
            return f.string(from: Date())
        }
        let getBlock: @convention(block) (String) -> String = { [weak self] key in
            return self?.pluginDataValue(pluginId: plugin.id, key: key) ?? ""
        }
        let setBlock: @convention(block) (String, String) -> Void = { [weak self] key, value in
            self?.setPluginDataValue(pluginId: plugin.id, key: key, value: value)
        }
        let randomBlock: @convention(block) () -> Double = {
            return Double.random(in: 0..<1)
        }

        ctx.setObject(unsafeBitCast(nowBlock, to: AnyObject.self), forKeyedSubscript: "nativeNow" as NSString)
        ctx.setObject(unsafeBitCast(getBlock, to: AnyObject.self), forKeyedSubscript: "nativeGetData" as NSString)
        ctx.setObject(unsafeBitCast(setBlock, to: AnyObject.self), forKeyedSubscript: "nativeSetData" as NSString)
        ctx.setObject(unsafeBitCast(randomBlock, to: AnyObject.self), forKeyedSubscript: "nativeRandom" as NSString)

        let helper = """
        var __ctx = {
          now: function () { return nativeNow(); },
          getData: function (key) { return nativeGetData(String(key)); },
          setData: function (key, value) { nativeSetData(String(key), String(value)); },
          random: function () { return nativeRandom(); }
        };
        """
        ctx.evaluateScript(helper)

        var literal = "\"\""
        if let encoded = try? JSONSerialization.data(withJSONObject: input, options: [.fragmentsAllowed]),
           let text = String(data: encoded, encoding: .utf8) {
            literal = text
        }

        let script = plugin.code + "\n;(function(){ try { var __r = run(" + literal + ", __ctx); return (__r === undefined || __r === null) ? '' : String(__r); } catch (e) { return '插件错误：' + e; } })()"
        ctx.exception = nil
        let result = ctx.evaluateScript(script)
        if let exception = ctx.exception {
            return "插件错误：" + (exception.toString() ?? "未知错误")
        }
        return result?.toString() ?? ""
    }
}
