import Foundation
import XCTest
@testable import QuotaGlow

final class SessionLogParserTests: XCTestCase {
    func testParsesContextUsageAndRateLimitWindows() throws {
        let jsonl = #"""
        {"timestamp":"2026-07-27T12:00:00.000Z","type":"event_msg","payload":{"type":"task_started","turn_id":"turn","model_context_window":258400}}
        {"timestamp":"2026-07-27T12:00:01.000Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":110000,"cached_input_tokens":70000,"output_tokens":15000,"reasoning_output_tokens":9000,"total_tokens":125000},"last_token_usage":{"total_tokens":42000},"model_context_window":258400},"rate_limits":{"primary":{"used_percent":35.0,"window_minutes":300,"resets_at":1785168000},"secondary":{"used_percent":62.0,"window_minutes":10080,"resets_at":1785600000},"plan_type":"plus"}}}
        """#

        let result = SessionLogParser.parse(data: Data(jsonl.utf8))

        XCTAssertEqual(result.contextTokens, 42_000)
        XCTAssertEqual(result.contextWindow, 258_400)
        XCTAssertEqual(result.totalTokens, 125_000)
        XCTAssertEqual(result.tokenBreakdown.input, 110_000)
        XCTAssertEqual(result.tokenBreakdown.cached, 70_000)
        XCTAssertEqual(result.tokenBreakdown.output, 15_000)
        XCTAssertEqual(result.tokenBreakdown.reasoning, 9_000)
        XCTAssertEqual(result.usageWindows.map(\.windowMinutes), [300, 10_080])
        XCTAssertEqual(result.planType, "plus")
        let now = try XCTUnwrap(result.lastActivityAt).addingTimeInterval(1)
        XCTAssertEqual(result.activityState(fileModifiedAt: now, now: now), .working)
    }

    func testCompleteTaskIsIdle() {
        let jsonl = """
        {"timestamp":"2026-07-27T12:00:00Z","type":"event_msg","payload":{"type":"task_started"}}
        {"timestamp":"2026-07-27T12:01:00Z","type":"event_msg","payload":{"type":"task_complete"}}
        """

        let result = SessionLogParser.parse(data: Data(jsonl.utf8))

        XCTAssertEqual(result.activityState(fileModifiedAt: Date(), now: Date()), .idle)
    }

    func testMissingRateLimitsDoesNotInventUsage() {
        let jsonl = """
        {"timestamp":"2026-07-27T12:00:01Z","type":"event_msg","payload":{"type":"token_count","info":{"last_token_usage":{"input_tokens":5000},"model_context_window":128000},"rate_limits":{"primary":null,"secondary":null,"plan_type":null}}}
        """

        let result = SessionLogParser.parse(data: Data(jsonl.utf8))

        XCTAssertEqual(result.contextTokens, 5_000)
        XCTAssertTrue(result.usageWindows.isEmpty)
        XCTAssertNil(result.usageObservedAt)
    }

    func testDetectsCurrentTurnSkillsMCPAndTools() {
        let jsonl = #"""
        {"timestamp":"2026-07-27T12:00:00Z","type":"turn_context","payload":{"effort":"xhigh","collaboration_mode":{"mode":"default"}}}
        {"timestamp":"2026-07-27T12:00:01Z","type":"event_msg","payload":{"type":"user_message","message":"redesign"}}
        {"timestamp":"2026-07-27T12:00:02Z","type":"response_item","payload":{"type":"custom_tool_call","name":"exec","status":"completed","input":"const docs = await tools.exec_command({cmd: \"sed -n '1,20p' /Users/me/.codex/skills/.system/openai-docs/SKILL.md\"});"}}
        {"timestamp":"2026-07-27T12:00:03Z","type":"response_item","payload":{"type":"custom_tool_call","name":"exec","status":"completed","input":"const repl = tools[\"mcp__node_repl__js\"]; await repl({});"}}
        {"timestamp":"2026-07-27T12:00:04Z","type":"response_item","payload":{"type":"custom_tool_call","name":"exec","status":"completed","input":"await tools.web__run({});"}}
        """#

        let result = SessionLogParser.parse(data: Data(jsonl.utf8))

        XCTAssertEqual(result.reasoningEffort, "xhigh")
        XCTAssertEqual(result.collaborationMode, "default")
        XCTAssertTrue(result.integrations.contains { $0.kind == .skill && $0.name == "openai-docs" })
        XCTAssertTrue(result.integrations.contains { $0.kind == .mcp && $0.name == "node_repl" })
        XCTAssertTrue(result.integrations.contains { $0.kind == .tool && $0.name == "Web" })
        XCTAssertTrue(result.timeline.contains { $0.title == "加载 Skill" })
        XCTAssertTrue(result.timeline.contains { $0.title == "调用 MCP" })
    }

    func testNewUserMessageClearsPreviousTurnIntegrations() {
        let jsonl = """
        {"timestamp":"2026-07-27T12:00:00Z","type":"response_item","payload":{"type":"custom_tool_call","name":"exec","input":"await tools.web__run({});"}}
        {"timestamp":"2026-07-27T12:01:00Z","type":"event_msg","payload":{"type":"user_message","message":"next"}}
        {"timestamp":"2026-07-27T12:01:01Z","type":"response_item","payload":{"type":"custom_tool_call","name":"exec","input":"await tools.exec_command({});"}}
        """

        let result = SessionLogParser.parse(data: Data(jsonl.utf8))

        XCTAssertFalse(result.integrations.contains { $0.name == "Web" })
        XCTAssertTrue(result.integrations.contains { $0.name == "Terminal" })
    }

    func testIgnoresToolNamesEmbeddedInsidePatchStrings() {
        let jsonl = #"""
        {"timestamp":"2026-07-27T12:00:00Z","type":"response_item","payload":{"type":"custom_tool_call","name":"exec","input":"const patch = \"let count = tools.count; let mcp = tools[\\\"mcp__fake__call\\\"]\"; await tools.apply_patch(patch);"}}
        """#

        let result = SessionLogParser.parse(data: Data(jsonl.utf8))

        XCTAssertTrue(result.integrations.contains { $0.name == "File Edit" })
        XCTAssertFalse(result.integrations.contains { $0.name == "count" })
        XCTAssertFalse(result.integrations.contains { $0.kind == .mcp })
    }
}
