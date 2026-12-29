import Foundation

enum AIServiceError: LocalizedError {
    case missingBaseURL
    case invalidResponse
    case httpError(Int, String)

    var errorDescription: String? {
        switch self {
        case .missingBaseURL:
            return "请先在 AI 设置中填写有效的 Base URL（例如 https://api.openai.com/v1 或 http://localhost:11434/v1）。"
        case .invalidResponse:
            return "AI 服务返回了无法解析的响应。"
        case .httpError(let code, let body):
            return "AI 请求失败 (HTTP \(code))：\(body.prefix(300))"
        }
    }
}

struct AIToolCall: Sendable {
    let id: String
    let name: String
    let argumentsJSON: String
}

struct AICompletionResult: Sendable {
    let content: String?
    let toolCalls: [AIToolCall]
}

struct AIService {
    static var toolDefinitions: [[String: Any]] {
        [
        [
            "type": "function",
            "function": [
                "name": "list_open_files",
                "description": "列出当前工作区已打开的所有图片、PDF 和 DOCX 文件。",
                "parameters": [
                    "type": "object",
                    "properties": [:] as [String: Any]
                ]
            ]
        ],
        [
            "type": "function",
            "function": [
                "name": "ocr_current_document",
                "description": "使用 macOS 原生 Vision 框架对当前选中的图片或 PDF 进行离线文字识别（OCR），返回识别出的文本。对 PDF 可通过 pages 指定页码范围（如 '1-3, 5' 或 'current'），省略则识别全部页面。",
                "parameters": [
                    "type": "object",
                    "properties": [
                        "pages": [
                            "type": "string",
                            "description": "可选，仅对 PDF 生效：'current' 表示当前页，或 '1-3, 5' 表示指定页码，省略则提取全部页面。"
                        ]
                    ]
                ]
            ]
        ],
        [
            "type": "function",
            "function": [
                "name": "images_to_pdf",
                "description": "将当前工作区中打开的所有图片（或指定文件名列表的图片）合并转换为一个 PDF 文件，并自动在工作区中打开该 PDF。",
                "parameters": [
                    "type": "object",
                    "properties": [
                        "file_name": [
                            "type": "string",
                            "description": "导出的 PDF 文件名（例如 merged.pdf），可省略。"
                        ],
                        "preset": [
                            "type": "string",
                            "enum": ["A4", "Letter", "fitImage"],
                            "description": "纸张尺寸：A4、Letter 或 fitImage（适应图片原始尺寸）。默认 A4。"
                        ],
                        "orientation": [
                            "type": "string",
                            "enum": ["auto", "portrait", "landscape"],
                            "description": "页面方向：auto（自动）、portrait（纵向）、landscape（横向）。默认 auto。"
                        ],
                        "margin": [
                            "type": "number",
                            "description": "页边距（单位 pt，0 表示无边距，默认 24）。"
                        ]
                    ]
                ]
            ]
        ],
        [
            "type": "function",
            "function": [
                "name": "rotate_current_image",
                "description": "旋转当前正在查看的图片。",
                "parameters": [
                    "type": "object",
                    "properties": [
                        "degrees": [
                            "type": "integer",
                            "enum": [90, 180, 270, -90],
                            "description": "顺时针旋转角度（90、180、270 或 -90）。"
                        ]
                    ],
                    "required": ["degrees"]
                ]
            ]
        ],
        [
            "type": "function",
            "function": [
                "name": "print_current_document",
                "description": "呼出 macOS 原生系统打印对话框，打印当前选中的图片、PDF 或 DOCX 文档。",
                "parameters": [
                    "type": "object",
                    "properties": [:] as [String: Any]
                ]
            ]
        ],
        [
            "type": "function",
            "function": [
                "name": "read_current_docx",
                "description": "读取当前选中的 DOCX 文档的纯文本内容。",
                "parameters": [
                    "type": "object",
                    "properties": [:] as [String: Any]
                ]
            ]
        ],
        [
            "type": "function",
            "function": [
                "name": "write_docx",
                "description": "向当前打开的 DOCX 文档写入或追加内容；如果当前未打开 DOCX 或指定了 create_new=true，则新建一个 DOCX 文档并写入内容。",
                "parameters": [
                    "type": "object",
                    "properties": [
                        "content": [
                            "type": "string",
                            "description": "要写入的文档正文内容。"
                        ],
                        "mode": [
                            "type": "string",
                            "enum": ["append", "replace"],
                            "description": "append 为追加到末尾，replace 为替换全部内容。默认 append。"
                        ],
                        "create_new": [
                            "type": "boolean",
                            "description": "是否新建一个 DOCX 文件来保存内容。"
                        ],
                        "file_name": [
                            "type": "string",
                            "description": "新建 DOCX 时的文件名（例如 summary.docx）。"
                        ]
                    ],
                    "required": ["content"]
                ]
            ]
        ],
        [
            "type": "function",
            "function": [
                "name": "export_docx_to_pdf",
                "description": "将当前选中的 DOCX 文档导出为 PDF 并在工作区中打开。",
                "parameters": [
                    "type": "object",
                    "properties": [:] as [String: Any]
                ]
            ]
        ],
        [
            "type": "function",
            "function": [
                "name": "merge_pdfs",
                "description": "将当前工作区中打开的所有 PDF 合并为一个新的 PDF 文件并打开。",
                "parameters": [
                    "type": "object",
                    "properties": [
                        "file_name": [
                            "type": "string",
                            "description": "合并后的文件名（例如 merged.pdf），可省略。"
                        ]
                    ]
                ]
            ]
        ],
        [
            "type": "function",
            "function": [
                "name": "extract_pdf_pages",
                "description": "从当前选中的 PDF 中提取指定页码范围（例如 '1-3, 5'），另存为新的 PDF 并在工作区打开。",
                "parameters": [
                    "type": "object",
                    "properties": [
                        "pages": [
                            "type": "string",
                            "description": "1-indexed 页码范围，如 '1-3, 5'。"
                        ],
                        "file_name": [
                            "type": "string",
                            "description": "输出文件名，可省略。"
                        ]
                    ],
                    "required": ["pages"]
                ]
            ]
        ],
        [
            "type": "function",
            "function": [
                "name": "delete_pdf_pages",
                "description": "从当前选中的 PDF 中删除指定页码（例如 '2, 4'），另存为新的 PDF 并在工作区打开。",
                "parameters": [
                    "type": "object",
                    "properties": [
                        "pages": [
                            "type": "string",
                            "description": "要删除的 1-indexed 页码范围，如 '2, 4'。"
                        ],
                        "file_name": [
                            "type": "string",
                            "description": "输出文件名，可省略。"
                        ]
                    ],
                    "required": ["pages"]
                ]
            ]
        ],
        [
            "type": "function",
            "function": [
                "name": "pdf_to_docx",
                "description": "将当前选中的 PDF 提取文字（扫描页自动 OCR）并转换为可编辑的 DOCX 草稿在工作区打开。",
                "parameters": [
                    "type": "object",
                    "properties": [:] as [String: Any]
                ]
            ]
        ]
    ]
    }

    static func sendChat(
        config: AIConfig,
        messages: [[String: Any]],
        enableTools: Bool = true
    ) async throws -> AICompletionResult {
        let trimmedBase = config.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedBase.isEmpty else {
            throw AIServiceError.missingBaseURL
        }
        let endpointString = trimmedBase.hasSuffix("/")
            ? "\(trimmedBase)chat/completions"
            : "\(trimmedBase)/chat/completions"

        guard let url = URL(string: endpointString) else {
            throw AIServiceError.missingBaseURL
        }

        var body: [String: Any] = [
            "model": config.model,
            "messages": messages,
            "temperature": 0.3
        ]
        if enableTools {
            body["tools"] = toolDefinitions
            body["tool_choice"] = "auto"
        }

        let jsonData = try JSONSerialization.data(withJSONObject: body)

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !config.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            request.setValue("Bearer \(config.apiKey.trimmingCharacters(in: .whitespacesAndNewlines))", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = jsonData
        request.timeoutInterval = 120

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw AIServiceError.invalidResponse
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            let bodyText = String(data: data, encoding: .utf8) ?? ""
            throw AIServiceError.httpError(httpResponse.statusCode, bodyText)
        }

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let firstChoice = choices.first,
              let message = firstChoice["message"] as? [String: Any] else {
            throw AIServiceError.invalidResponse
        }

        let content = message["content"] as? String
        var parsedToolCalls: [AIToolCall] = []

        if let toolCalls = message["tool_calls"] as? [[String: Any]] {
            for call in toolCalls {
                let id = call["id"] as? String ?? UUID().uuidString
                if let fn = call["function"] as? [String: Any],
                   let name = fn["name"] as? String {
                    let args = fn["arguments"] as? String ?? "{}"
                    parsedToolCalls.append(AIToolCall(id: id, name: name, argumentsJSON: args))
                }
            }
        }

        return AICompletionResult(content: content, toolCalls: parsedToolCalls)
    }

    /// Streams Chat Completions via SSE, calling `onDelta` for each text token while also accumulating tool calls.
    static func sendChatStreaming(
        config: AIConfig,
        messages: [[String: Any]],
        enableTools: Bool = true,
        onDelta: @MainActor @Sendable (String) -> Void
    ) async throws -> AICompletionResult {
        let trimmedBase = config.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedBase.isEmpty else {
            throw AIServiceError.missingBaseURL
        }
        let endpointString = trimmedBase.hasSuffix("/")
            ? "\(trimmedBase)chat/completions"
            : "\(trimmedBase)/chat/completions"

        guard let url = URL(string: endpointString) else {
            throw AIServiceError.missingBaseURL
        }

        var body: [String: Any] = [
            "model": config.model,
            "messages": messages,
            "temperature": 0.3,
            "stream": true
        ]
        if enableTools {
            body["tools"] = toolDefinitions
            body["tool_choice"] = "auto"
        }

        let jsonData = try JSONSerialization.data(withJSONObject: body)

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !config.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            request.setValue("Bearer \(config.apiKey.trimmingCharacters(in: .whitespacesAndNewlines))", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = jsonData
        request.timeoutInterval = 120

        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw AIServiceError.invalidResponse
        }
        guard (200...299).contains(httpResponse.statusCode) else {
            var errData = Data()
            for try await b in bytes {
                errData.append(b)
                if errData.count > 1024 { break }
            }
            let bodyText = String(data: errData, encoding: .utf8) ?? ""
            throw AIServiceError.httpError(httpResponse.statusCode, bodyText)
        }

        var fullText = ""
        // index -> (id, name, args)
        var toolAccum: [Int: (id: String, name: String, args: String)] = [:]

        for try await line in bytes.lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("data:") else { continue }
            let payload = String(trimmed.dropFirst(5)).trimmingCharacters(in: .whitespaces)
            if payload == "[DONE]" { break }
            guard let payloadData = payload.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: payloadData) as? [String: Any],
                  let choices = json["choices"] as? [[String: Any]],
                  let delta = choices.first?["delta"] as? [String: Any] else {
                continue
            }

            if let chunk = delta["content"] as? String, !chunk.isEmpty {
                fullText += chunk
                await onDelta(chunk)
            }

            if let tcDeltas = delta["tool_calls"] as? [[String: Any]] {
                for tc in tcDeltas {
                    let idx = tc["index"] as? Int ?? 0
                    var entry = toolAccum[idx] ?? (id: UUID().uuidString, name: "", args: "")
                    if let id = tc["id"] as? String, !id.isEmpty {
                        entry.id = id
                    }
                    if let fn = tc["function"] as? [String: Any] {
                        if let name = fn["name"] as? String {
                            entry.name += name
                        }
                        if let args = fn["arguments"] as? String {
                            entry.args += args
                        }
                    }
                    toolAccum[idx] = entry
                }
            }
        }

        let sortedCalls = toolAccum.keys.sorted().compactMap { key -> AIToolCall? in
            guard let entry = toolAccum[key], !entry.name.isEmpty else { return nil }
            return AIToolCall(id: entry.id, name: entry.name, argumentsJSON: entry.args.isEmpty ? "{}" : entry.args)
        }

        return AICompletionResult(
            content: fullText.isEmpty ? nil : fullText,
            toolCalls: sortedCalls
        )
    }
}
