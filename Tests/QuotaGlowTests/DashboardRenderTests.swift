import AppKit
import SwiftUI
import XCTest
@testable import QuotaGlow

@MainActor
final class DashboardRenderTests: XCTestCase {
    func testRenderOverviewWhenRequested() throws {
        guard let outputPath = ProcessInfo.processInfo.environment["QUOTA_GLOW_RENDER_PREVIEW"] else {
            throw XCTSkip("Preview rendering was not requested")
        }
        try render(page: .overview, outputPath: outputPath)
    }

    func testRenderActivityWhenRequested() throws {
        guard let outputPath = ProcessInfo.processInfo.environment["QUOTA_GLOW_RENDER_ACTIVITY"] else {
            throw XCTSkip("Activity rendering was not requested")
        }
        try render(page: .activity, outputPath: outputPath)
    }

    func testRenderSettingsWhenRequested() throws {
        guard let outputPath = ProcessInfo.processInfo.environment["QUOTA_GLOW_RENDER_SETTINGS"] else {
            throw XCTSkip("Settings rendering was not requested")
        }
        try render(page: .overview, showsSettings: true, outputPath: outputPath)
    }

    private func render(
        page: DashboardPage,
        showsSettings: Bool = false,
        outputPath: String
    ) throws {
        let store = StatusStore(snapshot: sampleSnapshot(), startsRefreshing: false)
        let renderer = ImageRenderer(
            content: DashboardView(
                store: store,
                initialPage: page,
                initialShowsSettings: showsSettings
            )
                .environment(\.colorScheme, .dark)
                .environment(\.pulsePreviewRendering, true)
                .frame(width: 372, height: 560, alignment: .top)
        )
        renderer.proposedSize = ProposedViewSize(width: 372, height: 560)
        renderer.scale = 2

        let image = try XCTUnwrap(renderer.nsImage)
        let representation = try XCTUnwrap(image.tiffRepresentation)
        let bitmap = try XCTUnwrap(NSBitmapImageRep(data: representation))
        let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        try png.write(to: URL(fileURLWithPath: outputPath), options: .atomic)
    }

    private func sampleSnapshot() -> DashboardSnapshot {
        let now = Date()
        let timeline = [
            TimelineEvent(kind: .task, title: "任务开始", detail: nil, timestamp: now.addingTimeInterval(-754)),
            TimelineEvent(kind: .tool, title: "加载 Skill", detail: "openai-docs", timestamp: now.addingTimeInterval(-42)),
            TimelineEvent(kind: .tool, title: "调用 MCP", detail: "node_repl / js", timestamp: now.addingTimeInterval(-12)),
            TimelineEvent(kind: .reasoning, title: "模型推理", detail: "xhigh", timestamp: now)
        ]
        let integrations = [
            IntegrationActivity(kind: .skill, name: "openai-docs", detail: "已加载", lastUsedAt: now),
            IntegrationActivity(kind: .mcp, name: "node_repl", detail: "js", lastUsedAt: now),
            IntegrationActivity(kind: .tool, name: "Terminal", detail: nil, lastUsedAt: now),
            IntegrationActivity(kind: .tool, name: "Web", detail: nil, lastUsedAt: now)
        ]
        let current = SessionSummary(
            id: "preview",
            projectName: "QuotaGlow",
            model: "gpt-5.6-sol",
            state: .working,
            updatedAt: now,
            startedAt: now.addingTimeInterval(-754),
            totalTokens: 176_471,
            contextTokens: 104_600,
            contextWindow: 258_400,
            tokenBreakdown: TokenBreakdown(input: 151_800, cached: 91_200, output: 24_671, reasoning: 13_420, total: 176_471),
            reasoningEffort: "xhigh",
            collaborationMode: "default",
            integrations: integrations,
            timeline: timeline,
            availableToolCount: 12
        )
        let completed = SessionSummary(
            id: "previous",
            projectName: "api-client",
            model: "gpt-5.6-terra",
            state: .idle,
            updatedAt: now.addingTimeInterval(-3_600),
            startedAt: nil,
            totalTokens: 48_200,
            contextTokens: 32_400,
            contextWindow: 128_000,
            tokenBreakdown: TokenBreakdown(total: 48_200),
            reasoningEffort: "high",
            collaborationMode: "default",
            integrations: [],
            timeline: [],
            availableToolCount: 0
        )
        return DashboardSnapshot(
            currentSession: current,
            recentSessions: [current, completed],
            usageWindows: [
                UsageWindow(kind: "primary", usedPercent: 34, windowMinutes: 300, resetsAt: now.addingTimeInterval(7_420)),
                UsageWindow(kind: "secondary", usedPercent: 61, windowMinutes: 10_080, resetsAt: now.addingTimeInterval(296_000))
            ],
            usageObservedAt: now,
            planType: "plus",
            refreshedAt: now,
            errorMessage: nil
        )
    }
}
