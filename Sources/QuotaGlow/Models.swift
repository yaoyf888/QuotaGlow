import Foundation

enum ActivityState: String, Sendable {
    case working
    case waiting
    case idle
    case unknown

    var label: String {
        switch self {
        case .working: "运行中"
        case .waiting: "等待更新"
        case .idle: "已完成"
        case .unknown: "未连接"
        }
    }

    var symbolName: String {
        switch self {
        case .working: "bolt.fill"
        case .waiting: "clock.fill"
        case .idle: "checkmark.circle.fill"
        case .unknown: "antenna.radiowaves.left.and.right.slash"
        }
    }
}

struct UsageWindow: Identifiable, Equatable, Sendable {
    let id: String
    let usedPercent: Double
    let windowMinutes: Int
    let resetsAt: Date?

    init(kind: String, usedPercent: Double, windowMinutes: Int, resetsAt: Date?) {
        id = "\(kind)-\(windowMinutes)"
        self.usedPercent = min(max(usedPercent, 0), 100)
        self.windowMinutes = windowMinutes
        self.resetsAt = resetsAt
    }

    var title: String {
        switch windowMinutes {
        case 300: return "5 小时"
        case 1_440: return "每日"
        case 10_080: return "每周"
        case 43_200: return "30 天"
        default:
            if windowMinutes.isMultiple(of: 1_440) {
                return "\(windowMinutes / 1_440) 天"
            }
            if windowMinutes.isMultiple(of: 60) {
                return "\(windowMinutes / 60) 小时"
            }
            return "\(windowMinutes) 分钟"
        }
    }
}

struct TokenBreakdown: Equatable, Sendable {
    var input: Int = 0
    var cached: Int = 0
    var output: Int = 0
    var reasoning: Int = 0
    var total: Int = 0

    var cachePercent: Int? {
        guard input > 0 else { return nil }
        return Int((Double(cached) / Double(input) * 100).rounded())
    }
}

enum IntegrationKind: String, Equatable, Sendable {
    case mcp = "MCP"
    case skill = "SKILL"
    case tool = "TOOL"
}

struct IntegrationActivity: Identifiable, Equatable, Sendable {
    let kind: IntegrationKind
    let name: String
    let detail: String?
    let lastUsedAt: Date?

    var id: String { "\(kind.rawValue)-\(name)" }
}

enum TimelineEventKind: String, Equatable, Sendable {
    case task
    case reasoning
    case tool
    case response
}

struct TimelineEvent: Identifiable, Equatable, Sendable {
    let kind: TimelineEventKind
    let title: String
    let detail: String?
    let timestamp: Date

    var id: String {
        "\(timestamp.timeIntervalSince1970)-\(kind.rawValue)-\(title)"
    }
}

struct SessionSummary: Identifiable, Equatable, Sendable {
    let id: String
    let projectName: String
    let model: String
    let state: ActivityState
    let updatedAt: Date
    let startedAt: Date?
    let totalTokens: Int
    let contextTokens: Int?
    let contextWindow: Int?
    let tokenBreakdown: TokenBreakdown
    let reasoningEffort: String?
    let collaborationMode: String?
    let integrations: [IntegrationActivity]
    let timeline: [TimelineEvent]
    let availableToolCount: Int

    var contextFraction: Double? {
        guard let contextTokens, let contextWindow, contextWindow > 0 else { return nil }
        return min(max(Double(contextTokens) / Double(contextWindow), 0), 1)
    }

    var contextPercent: Int? {
        contextFraction.map { Int(($0 * 100).rounded()) }
    }

    var contextRemainingPercent: Int? {
        contextPercent.map { max(0, 100 - $0) }
    }
}

struct DashboardSnapshot: Equatable, Sendable {
    let currentSession: SessionSummary?
    let recentSessions: [SessionSummary]
    let usageWindows: [UsageWindow]
    let usageObservedAt: Date?
    let planType: String?
    let refreshedAt: Date
    let errorMessage: String?

    static let empty = DashboardSnapshot(
        currentSession: nil,
        recentSessions: [],
        usageWindows: [],
        usageObservedAt: nil,
        planType: nil,
        refreshedAt: .distantPast,
        errorMessage: nil
    )

    var menuBarText: String {
        guard let percent = currentSession?.contextRemainingPercent else { return "--" }
        return "\(percent)%"
    }

    var activityState: ActivityState {
        if recentSessions.contains(where: { $0.state == .working }) { return .working }
        return currentSession?.state ?? .unknown
    }
}

struct SessionLogState: Equatable, Sendable {
    var lastActivityAt: Date?
    var lastTaskStartedAt: Date?
    var lastTaskCompletedAt: Date?
    var currentTurnStartedAt: Date?
    var contextTokens: Int?
    var contextWindow: Int?
    var totalTokens: Int?
    var tokenBreakdown = TokenBreakdown()
    var reasoningEffort: String?
    var collaborationMode: String?
    var integrations: [IntegrationActivity] = []
    var timeline: [TimelineEvent] = []
    var availableToolCount = 0
    var usageWindows: [UsageWindow] = []
    var usageObservedAt: Date?
    var planType: String?

    func activityState(fileModifiedAt: Date, now: Date = Date()) -> ActivityState {
        let startedAfterCompletion: Bool
        if let start = lastTaskStartedAt {
            startedAfterCompletion = lastTaskCompletedAt.map { start > $0 } ?? true
        } else {
            startedAfterCompletion = false
        }

        if startedAfterCompletion {
            let activity = lastActivityAt ?? fileModifiedAt
            return now.timeIntervalSince(activity) < 300 ? .working : .waiting
        }

        if lastTaskCompletedAt != nil { return .idle }
        return now.timeIntervalSince(fileModifiedAt) < 90 ? .working : .unknown
    }
}
