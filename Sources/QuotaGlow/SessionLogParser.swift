import Foundation

enum SessionLogParser {
    static func parse(fileURL: URL, maximumBytes: Int = 4 * 1_024 * 1_024) throws -> SessionLogState {
        let handle = try FileHandle(forReadingFrom: fileURL)
        defer { try? handle.close() }

        let size = try handle.seekToEnd()
        let offset = size > UInt64(maximumBytes) ? size - UInt64(maximumBytes) : 0
        try handle.seek(toOffset: offset)
        guard var data = try handle.readToEnd(), !data.isEmpty else { return SessionLogState() }

        if offset > 0, let firstNewline = data.firstIndex(of: 0x0A) {
            data = data[data.index(after: firstNewline)...]
        }
        return parse(data: Data(data))
    }

    static func parse(data: Data) -> SessionLogState {
        var state = SessionLogState()

        for rawLine in data.split(separator: 0x0A, omittingEmptySubsequences: true) {
            guard
                let object = try? JSONSerialization.jsonObject(with: Data(rawLine)),
                let record = object as? [String: Any],
                let recordType = record["type"] as? String,
                let payload = record["payload"] as? [String: Any]
            else { continue }

            let timestamp = (record["timestamp"] as? String).flatMap(parseDate)
            if let timestamp { state.lastActivityAt = timestamp }

            switch recordType {
            case "event_msg":
                parseEventMessage(payload, timestamp: timestamp, into: &state)
            case "response_item":
                parseResponseItem(payload, timestamp: timestamp, into: &state)
            case "turn_context":
                parseTurnContext(payload, into: &state)
            case "session_meta":
                if let tools = payload["dynamic_tools"] as? [Any] {
                    state.availableToolCount = tools.count
                }
            default:
                break
            }
        }

        state.timeline = Array(state.timeline.suffix(8))
        state.integrations.sort { lhs, rhs in
            (lhs.lastUsedAt ?? .distantPast) > (rhs.lastUsedAt ?? .distantPast)
        }
        return state
    }

    private static func parseEventMessage(
        _ payload: [String: Any],
        timestamp: Date?,
        into state: inout SessionLogState
    ) {
        guard let eventType = payload["type"] as? String else { return }

        switch eventType {
        case "user_message":
            state.currentTurnStartedAt = timestamp
            state.integrations = []
            state.timeline = []
        case "task_started":
            state.lastTaskStartedAt = timestamp
            if let contextWindow = integer(payload["model_context_window"]) {
                state.contextWindow = contextWindow
            }
            appendTimeline(.task, title: "任务开始", detail: nil, timestamp: timestamp, into: &state)
        case "task_complete":
            state.lastTaskCompletedAt = timestamp
            appendTimeline(.task, title: "任务完成", detail: nil, timestamp: timestamp, into: &state)
        case "agent_reasoning":
            appendTimeline(.reasoning, title: "模型推理", detail: state.reasoningEffort, timestamp: timestamp, into: &state)
        case "agent_message":
            let phase = payload["phase"] as? String
            let title = phase == "final_answer" ? "生成最终回复" : "更新进度"
            appendTimeline(.response, title: title, detail: nil, timestamp: timestamp, into: &state)
        case "token_count":
            parseTokenCount(payload, timestamp: timestamp, into: &state)
        default:
            break
        }
    }

    private static func parseResponseItem(
        _ payload: [String: Any],
        timestamp: Date?,
        into state: inout SessionLogState
    ) {
        guard payload["type"] as? String == "custom_tool_call" else { return }

        let fallbackName = payload["name"] as? String ?? "tool"
        let input = payload["input"].map { String(describing: $0) } ?? ""
        let executableCode = strippingJavaScriptLiterals(from: input)
        let toolNames = extractedToolNames(from: executableCode)
        let skills = toolNames.contains("exec_command")
            ? captures(in: input, pattern: #"(?:sed|cat|head|tail|bat|less)[^\n\"]{0,260}/([^/\"\s]+)/SKILL\.md"#)
            : []
        let mcpMatches = capturePairs(
            in: executableCode,
            pattern: #"mcp__([A-Za-z0-9_.-]+)__([A-Za-z0-9_.-]+)"#
        )

        for skill in skills {
            upsertIntegration(
                IntegrationActivity(kind: .skill, name: skill, detail: "已加载", lastUsedAt: timestamp),
                into: &state
            )
        }
        for (server, tool) in mcpMatches {
            upsertIntegration(
                IntegrationActivity(kind: .mcp, name: server, detail: humanized(tool), lastUsedAt: timestamp),
                into: &state
            )
        }
        for tool in toolNames where !tool.hasPrefix("mcp__") {
            guard let displayName = displayName(for: tool) else { continue }
            upsertIntegration(
                IntegrationActivity(kind: .tool, name: displayName, detail: nil, lastUsedAt: timestamp),
                into: &state
            )
        }

        if !skills.isEmpty {
            appendTimeline(.tool, title: "加载 Skill", detail: skills.joined(separator: " · "), timestamp: timestamp, into: &state)
        } else if !mcpMatches.isEmpty {
            let detail = mcpMatches.map { "\($0.0) / \(humanized($0.1))" }.joined(separator: " · ")
            appendTimeline(.tool, title: "调用 MCP", detail: detail, timestamp: timestamp, into: &state)
        } else if let tool = toolNames.compactMap(displayName(for:)).first {
            appendTimeline(.tool, title: "运行 \(tool)", detail: nil, timestamp: timestamp, into: &state)
        } else if fallbackName != "exec" {
            appendTimeline(.tool, title: "运行 \(humanized(fallbackName))", detail: nil, timestamp: timestamp, into: &state)
        }
    }

    private static func parseTurnContext(_ payload: [String: Any], into state: inout SessionLogState) {
        state.reasoningEffort = payload["effort"] as? String ?? state.reasoningEffort
        if let collaboration = payload["collaboration_mode"] as? [String: Any] {
            state.collaborationMode = collaboration["mode"] as? String ?? state.collaborationMode
        } else {
            state.collaborationMode = payload["collaboration_mode"] as? String ?? state.collaborationMode
        }
    }

    private static func parseTokenCount(
        _ payload: [String: Any],
        timestamp: Date?,
        into state: inout SessionLogState
    ) {
        if let info = payload["info"] as? [String: Any] {
            state.contextWindow = integer(info["model_context_window"]) ?? state.contextWindow
            if let lastUsage = info["last_token_usage"] as? [String: Any] {
                state.contextTokens = integer(lastUsage["total_tokens"])
                    ?? integer(lastUsage["input_tokens"])
                    ?? state.contextTokens
            }
            if let totalUsage = info["total_token_usage"] as? [String: Any] {
                state.totalTokens = integer(totalUsage["total_tokens"]) ?? state.totalTokens
                state.tokenBreakdown = TokenBreakdown(
                    input: integer(totalUsage["input_tokens"]) ?? 0,
                    cached: integer(totalUsage["cached_input_tokens"]) ?? 0,
                    output: integer(totalUsage["output_tokens"]) ?? 0,
                    reasoning: integer(totalUsage["reasoning_output_tokens"]) ?? 0,
                    total: integer(totalUsage["total_tokens"]) ?? 0
                )
            }
        }

        guard let limits = payload["rate_limits"] as? [String: Any] else { return }
        var windows: [UsageWindow] = []
        for key in ["primary", "secondary", "individual_limit"] {
            guard
                let limit = limits[key] as? [String: Any],
                let usedPercent = number(limit["used_percent"]),
                let windowMinutes = integer(limit["window_minutes"])
            else { continue }

            let resetDate = number(limit["resets_at"]).map(Date.init(timeIntervalSince1970:))
            windows.append(UsageWindow(
                kind: key,
                usedPercent: usedPercent,
                windowMinutes: windowMinutes,
                resetsAt: resetDate
            ))
        }

        guard !windows.isEmpty else { return }
        state.usageWindows = windows
        state.usageObservedAt = timestamp
        state.planType = limits["plan_type"] as? String
    }

    private static func appendTimeline(
        _ kind: TimelineEventKind,
        title: String,
        detail: String?,
        timestamp: Date?,
        into state: inout SessionLogState
    ) {
        guard let timestamp else { return }
        if let last = state.timeline.last,
           last.kind == kind,
           last.title == title,
           timestamp.timeIntervalSince(last.timestamp) < 4 {
            return
        }
        state.timeline.append(TimelineEvent(kind: kind, title: title, detail: detail, timestamp: timestamp))
    }

    private static func upsertIntegration(_ integration: IntegrationActivity, into state: inout SessionLogState) {
        if let index = state.integrations.firstIndex(where: { $0.id == integration.id }) {
            state.integrations[index] = integration
        } else {
            state.integrations.append(integration)
        }
    }

    private static func extractedToolNames(from input: String) -> [String] {
        let pattern = #"tools(?:\.([A-Za-z0-9_]+)|\[\"([A-Za-z0-9_]+)\"\])"#
        guard let expression = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(input.startIndex..., in: input)
        return expression.matches(in: input, range: range).compactMap { match in
            for group in 1...2 where match.range(at: group).location != NSNotFound {
                if let range = Range(match.range(at: group), in: input) {
                    return String(input[range])
                }
            }
            return nil
        }.uniqued()
    }

    private static func strippingJavaScriptLiterals(from input: String) -> String {
        enum Mode {
            case code
            case singleQuote
            case doubleQuote
            case template
            case lineComment
            case blockComment
        }

        let characters = Array(input)
        var output = characters
        var mode = Mode.code
        var preservesCurrentString = false
        var index = 0

        func isToolBracket(before position: Int) -> Bool {
            let start = max(0, position - 12)
            let suffix = String(characters[start..<position])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return suffix.hasSuffix("tools[")
        }

        while index < characters.count {
            let character = characters[index]
            let next = index + 1 < characters.count ? characters[index + 1] : "\0"

            switch mode {
            case .code:
                if character == "/", next == "/" {
                    output[index] = " "
                    output[index + 1] = " "
                    mode = .lineComment
                    index += 1
                } else if character == "/", next == "*" {
                    output[index] = " "
                    output[index + 1] = " "
                    mode = .blockComment
                    index += 1
                } else if character == "'" {
                    preservesCurrentString = isToolBracket(before: index)
                    if !preservesCurrentString { output[index] = " " }
                    mode = .singleQuote
                } else if character == "\"" {
                    preservesCurrentString = isToolBracket(before: index)
                    if !preservesCurrentString { output[index] = " " }
                    mode = .doubleQuote
                } else if character == "`" {
                    output[index] = " "
                    preservesCurrentString = false
                    mode = .template
                }
            case .singleQuote, .doubleQuote, .template:
                let closingCharacter: Character = mode == .singleQuote ? "'" : (mode == .doubleQuote ? "\"" : "`")
                if character == "\\" {
                    if !preservesCurrentString { output[index] = " " }
                    if index + 1 < characters.count {
                        if !preservesCurrentString { output[index + 1] = " " }
                        index += 1
                    }
                } else if character == closingCharacter {
                    if !preservesCurrentString { output[index] = " " }
                    mode = .code
                    preservesCurrentString = false
                } else if !preservesCurrentString, character != "\n" {
                    output[index] = " "
                }
            case .lineComment:
                if character == "\n" {
                    mode = .code
                } else {
                    output[index] = " "
                }
            case .blockComment:
                output[index] = character == "\n" ? "\n" : " "
                if character == "*", next == "/" {
                    output[index + 1] = " "
                    mode = .code
                    index += 1
                }
            }

            index += 1
        }

        return String(output)
    }

    private static func captures(in input: String, pattern: String) -> [String] {
        guard let expression = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(input.startIndex..., in: input)
        return expression.matches(in: input, range: range).compactMap { match in
            guard match.numberOfRanges > 1, let range = Range(match.range(at: 1), in: input) else { return nil }
            return String(input[range])
        }.uniqued()
    }

    private static func capturePairs(in input: String, pattern: String) -> [(String, String)] {
        guard let expression = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(input.startIndex..., in: input)
        return expression.matches(in: input, range: range).compactMap { match in
            guard
                match.numberOfRanges > 2,
                let first = Range(match.range(at: 1), in: input),
                let second = Range(match.range(at: 2), in: input)
            else { return nil }
            return (String(input[first]), String(input[second]))
        }
    }

    private static func displayName(for tool: String) -> String? {
        switch tool {
        case "exec_command": return "Terminal"
        case "apply_patch": return "File Edit"
        case "web__run": return "Web"
        case "view_image": return "Vision"
        case "image_gen__imagegen": return "Image Gen"
        case "write_stdin", "wait": return "Terminal"
        case "request_permissions", "update_plan", "list_mcp_resources",
             "list_mcp_resource_templates", "read_mcp_resource": return nil
        default:
            if tool.hasPrefix("codex_app__") { return "Desktop App" }
            if tool.hasPrefix("mcp__") { return nil }
            return nil
        }
    }

    private static func humanized(_ value: String) -> String {
        value
            .replacingOccurrences(of: "__", with: " / ")
            .replacingOccurrences(of: "_", with: " ")
    }

    private static func number(_ value: Any?) -> Double? {
        if let number = value as? NSNumber { return number.doubleValue }
        if let string = value as? String { return Double(string) }
        return nil
    }

    private static func integer(_ value: Any?) -> Int? {
        number(value).map { Int($0) }
    }

    private static func parseDate(_ value: String) -> Date? {
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: value) { return date }

        let standard = ISO8601DateFormatter()
        standard.formatOptions = [.withInternetDateTime]
        return standard.date(from: value)
    }
}

private extension Array where Element: Hashable {
    func uniqued() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}
