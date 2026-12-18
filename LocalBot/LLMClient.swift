import Foundation

struct LLMError: LocalizedError {
    let message: String
    let status: Int
    let detail: String

    var errorDescription: String? { return message }
}

struct ToolCallItem: Hashable {
    var id: String
    var name: String
    var arguments: String
}

struct StreamResult {
    var content: String
    var reasoning: String
    var toolCalls: [ToolCallItem]
}

enum LLMClient {
    static func endpoint(for model: ModelConfig) -> URL? {
        var base = model.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while base.hasSuffix("/") { base.removeLast() }
        if base.isEmpty { return nil }
        if base.hasSuffix("/chat/completions") {
            return URL(string: base)
        }
        return URL(string: base + "/chat/completions")
    }

    static func isOpenCodeGo(_ model: ModelConfig) -> Bool {
        return model.preset == "opencode-go" || model.baseURL.contains("opencode.ai/inference/go")
    }

    static func randomToken() -> String {
        let raw = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        return String(raw.prefix(16))
    }

    static func headers(for model: ModelConfig, sessionId: String?, accept: String) -> [String: String] {
        var result: [String: String] = [
            "Content-Type": "application/json",
            "Accept": accept,
            "User-Agent": "localbot-ios/1.0",
        ]
        let key = model.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !key.isEmpty {
            result["Authorization"] = "Bearer " + key
        }
        for (name, value) in model.headers {
            let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
            let trimmedValue = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedName.isEmpty, !trimmedValue.isEmpty {
                result[trimmedName] = trimmedValue
            }
        }
        if isOpenCodeGo(model) {
            let sid = (sessionId?.isEmpty == false) ? sessionId! : "ses_" + randomToken()
            result["x-opencode-session"] = sid
        }
        return result
    }

    private static func makeRequest(url: URL, headers: [String: String], body: [String: Any], timeout: TimeInterval) throws -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = timeout
        for (name, value) in headers {
            request.setValue(value, forHTTPHeaderField: name)
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body, options: [])
        return request
    }

    private static func parseError(_ data: Data, status: Int) -> LLMError {
        if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let err = object["error"] as? [String: Any] {
                if let message = err["message"] as? String, !message.isEmpty {
                    return LLMError(message: "接口返回 \(status)：\(message)", status: status, detail: message)
                }
            }
            if let message = object["error"] as? String, !message.isEmpty {
                return LLMError(message: "接口返回 \(status)：\(message)", status: status, detail: message)
            }
            if let message = object["message"] as? String, !message.isEmpty {
                return LLMError(message: "接口返回 \(status)：\(message)", status: status, detail: message)
            }
        }
        let text = (String(data: data, encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let short = String(text.prefix(200))
        return LLMError(message: "接口返回 \(status)" + (short.isEmpty ? "" : "：" + short), status: status, detail: String(text.prefix(500)))
    }

    private static func networkError(_ error: Error) -> LLMError {
        if let urlError = error as? URLError, urlError.code == .cancelled {
            return LLMError(message: "已停止", status: 0, detail: "")
        }
        return LLMError(message: "网络请求失败：\(error.localizedDescription)", status: 0, detail: "")
    }

    static func stream(
        model: ModelConfig,
        messages: [[String: Any]],
        tools: [[String: Any]]?,
        temperature: Double?,
        sessionId: String?,
        onDelta: @escaping @MainActor (String, String) -> Void
    ) async throws -> StreamResult {
        guard let url = endpoint(for: model) else {
            throw LLMError(message: "这个模型还没有填写有效的接口地址", status: 0, detail: "")
        }
        if model.model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw LLMError(message: "这个模型还没有填写模型名称", status: 0, detail: "")
        }

        var body: [String: Any] = [
            "model": model.model,
            "messages": messages,
            "stream": true,
        ]
        if let tools = tools, !tools.isEmpty {
            body["tools"] = tools
            body["tool_choice"] = "auto"
        }
        if let temperature = temperature {
            body["temperature"] = temperature
        }

        let request: URLRequest
        do {
            request = try makeRequest(
                url: url,
                headers: headers(for: model, sessionId: sessionId, accept: "text/event-stream"),
                body: body,
                timeout: 300
            )
        } catch {
            throw LLMError(message: "请求构造失败：\(error.localizedDescription)", status: 0, detail: "")
        }

        let sessionResult: (URLSession.AsyncBytes, URLResponse)
        do {
            sessionResult = try await URLSession.shared.bytes(for: request)
        } catch {
            throw networkError(error)
        }
        let bytes = sessionResult.0
        let response = sessionResult.1

        guard let http = response as? HTTPURLResponse else {
            throw LLMError(message: "接口没有返回有效的 HTTP 响应", status: 0, detail: "")
        }
        if !(200..<300).contains(http.statusCode) {
            var raw = Data()
            do {
                for try await byte in bytes {
                    raw.append(byte)
                    if raw.count > 200_000 { break }
                }
            } catch {
                // 忽略读取错误，用已读取的内容生成错误信息
            }
            throw parseError(raw, status: http.statusCode)
        }

        let contentType = (http.value(forHTTPHeaderField: "Content-Type") ?? "").lowercased()
        if !contentType.contains("text/event-stream") {
            var raw = Data()
            do {
                for try await byte in bytes {
                    raw.append(byte)
                }
            } catch {
                throw networkError(error)
            }
            let result = try parseFullResponse(raw)
            if !result.content.isEmpty || !result.reasoning.isEmpty {
                await onDelta(result.content, result.reasoning)
            }
            return result
        }

        var content = ""
        var reasoning = ""
        var toolMap: [Int: (id: String, name: String, args: String)] = [:]

        do {
            for try await rawLine in bytes.lines {
                if Task.isCancelled {
                    throw CancellationError()
                }
                let line = rawLine.hasSuffix("\r") ? String(rawLine.dropLast()) : rawLine
                if line.isEmpty || line.hasPrefix(":") { continue }
                guard line.hasPrefix("data:") else { continue }
                let payload = String(line.dropFirst(5)).trimmingCharacters(in: .whitespacesAndNewlines)
                if payload.isEmpty || payload == "[DONE]" {
                    if payload == "[DONE]" { break }
                    continue
                }
                guard let data = payload.data(using: .utf8),
                      let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                    continue
                }
                if let err = object["error"] {
                    let message: String
                    if let dict = err as? [String: Any], let text = dict["message"] as? String {
                        message = text
                    } else {
                        message = String(describing: err)
                    }
                    throw LLMError(message: message, status: 0, detail: message)
                }
                guard let choices = object["choices"] as? [[String: Any]], let choice = choices.first else { continue }
                let delta = (choice["delta"] as? [String: Any]) ?? [:]
                let piece = (delta["content"] as? String) ?? ""
                var reasoningPiece = ""
                if let text = delta["reasoning_content"] as? String {
                    reasoningPiece = text
                } else if let text = delta["reasoning"] as? String {
                    reasoningPiece = text
                }
                if !piece.isEmpty { content += piece }
                if !reasoningPiece.isEmpty { reasoning += reasoningPiece }
                if !piece.isEmpty || !reasoningPiece.isEmpty {
                    await onDelta(piece, reasoningPiece)
                }
                if let calls = delta["tool_calls"] as? [[String: Any]] {
                    for (position, call) in calls.enumerated() {
                        let index = (call["index"] as? Int) ?? position
                        var entry = toolMap[index] ?? (id: "", name: "", args: "")
                        if let id = call["id"] as? String, !id.isEmpty {
                            entry.id = id
                        }
                        if let fn = call["function"] as? [String: Any] {
                            if let name = fn["name"] as? String {
                                entry.name += name
                            }
                            if let args = fn["arguments"] as? String {
                                entry.args += args
                            } else if let argsObject = fn["arguments"] {
                                if let data = try? JSONSerialization.data(withJSONObject: argsObject, options: [.fragmentsAllowed]),
                                   let text = String(data: data, encoding: .utf8) {
                                    entry.args += text
                                }
                            }
                        }
                        toolMap[index] = entry
                    }
                }
            }
        } catch let error as LLMError {
            throw error
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw networkError(error)
        }

        let toolCalls = toolMap.keys.sorted().map { key -> ToolCallItem in
            let entry = toolMap[key] ?? (id: "", name: "", args: "")
            let cid = entry.id.isEmpty ? "call_" + randomToken() : entry.id
            return ToolCallItem(id: cid, name: entry.name, arguments: entry.args.isEmpty ? "{}" : entry.args)
        }.filter { !$0.name.isEmpty }

        return StreamResult(content: content, reasoning: reasoning, toolCalls: toolCalls)
    }

    private static func parseFullResponse(_ raw: Data) throws -> StreamResult {
        guard let object = try? JSONSerialization.jsonObject(with: raw) as? [String: Any] else {
            let text = (String(data: raw, encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            throw LLMError(message: "接口返回了无法识别的内容：" + String(text.prefix(160)), status: 0, detail: String(text.prefix(500)))
        }
        if object["error"] != nil {
            let err = parseError(raw, status: 0)
            throw LLMError(message: err.message.replacingOccurrences(of: "接口返回 0：", with: ""), status: 0, detail: err.detail)
        }
        guard let choices = object["choices"] as? [[String: Any]], let choice = choices.first else {
            throw LLMError(message: "接口返回中没有 choices", status: 0, detail: "")
        }
        let message = (choice["message"] as? [String: Any]) ?? (choice["delta"] as? [String: Any]) ?? [:]
        let content = (message["content"] as? String) ?? ""
        var reasoning = ""
        if let text = message["reasoning_content"] as? String {
            reasoning = text
        } else if let text = message["reasoning"] as? String {
            reasoning = text
        }
        var calls: [ToolCallItem] = []
        if let rawCalls = message["tool_calls"] as? [[String: Any]] {
            for (index, call) in rawCalls.enumerated() {
                let fn = (call["function"] as? [String: Any]) ?? [:]
                let name = (fn["name"] as? String) ?? ""
                var args = "{}"
                if let text = fn["arguments"] as? String {
                    args = text.isEmpty ? "{}" : text
                } else if let obj = fn["arguments"],
                          let data = try? JSONSerialization.data(withJSONObject: obj, options: [.fragmentsAllowed]),
                          let text = String(data: data, encoding: .utf8) {
                    args = text
                }
                let cid = (call["id"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? ("call_" + randomToken() + String(index))
                if !name.isEmpty {
                    calls.append(ToolCallItem(id: cid, name: name, arguments: args))
                }
            }
        }
        return StreamResult(content: content, reasoning: reasoning, toolCalls: calls)
    }

    static func test(model: ModelConfig) async throws {
        guard let url = endpoint(for: model) else {
            throw LLMError(message: "请填写有效的接口地址", status: 0, detail: "")
        }
        if model.model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw LLMError(message: "请填写模型名称", status: 0, detail: "")
        }
        let body: [String: Any] = [
            "model": model.model,
            "messages": [["role": "user", "content": "请只回复一个字：好"]],
            "stream": false,
        ]
        let sessionId = "ses_test_" + randomToken()
        let request: URLRequest
        do {
            request = try makeRequest(
                url: url,
                headers: headers(for: model, sessionId: sessionId, accept: "application/json"),
                body: body,
                timeout: 30
            )
        } catch {
            throw LLMError(message: "请求构造失败：\(error.localizedDescription)", status: 0, detail: "")
        }
        let dataResult: (Data, URLResponse)
        do {
            dataResult = try await URLSession.shared.data(for: request)
        } catch {
            if let urlError = error as? URLError, urlError.code == .timedOut {
                throw LLMError(message: "连接超时（30 秒），请检查网络或接口地址", status: 0, detail: "")
            }
            throw networkError(error)
        }
        let data = dataResult.0
        let response = dataResult.1
        guard let http = response as? HTTPURLResponse else {
            throw LLMError(message: "接口没有返回有效的 HTTP 响应", status: 0, detail: "")
        }
        if !(200..<300).contains(http.statusCode) {
            throw parseError(data, status: http.statusCode)
        }
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw LLMError(message: "接口返回了无法识别的内容", status: 0, detail: "")
        }
        if object["error"] != nil {
            let err = parseError(data, status: http.statusCode)
            throw LLMError(message: err.message, status: http.statusCode, detail: err.detail)
        }
        guard let choices = object["choices"] as? [[String: Any]], !choices.isEmpty else {
            throw LLMError(message: "接口返回格式不像 OpenAI 兼容接口（缺少 choices）", status: 0, detail: "")
        }
    }
}
