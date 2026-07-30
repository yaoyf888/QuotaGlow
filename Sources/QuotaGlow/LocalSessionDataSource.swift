import Foundation
import SQLite3

actor LocalSessionDataSource {
    private struct ThreadRow {
        let id: String
        let rolloutPath: String
        let updatedAt: Date
        let totalTokens: Int
        let model: String
        let cwd: String
    }

    private struct ParsedThread {
        let row: ThreadRow
        let log: SessionLogState
        let fileModifiedAt: Date

        func summary(now: Date) -> SessionSummary {
            let folderName = URL(fileURLWithPath: row.cwd).lastPathComponent
            return SessionSummary(
                id: row.id,
                projectName: folderName.isEmpty ? "未命名项目" : folderName,
                model: row.model.isEmpty ? "未知模型" : row.model,
                state: log.activityState(fileModifiedAt: fileModifiedAt, now: now),
                updatedAt: log.lastActivityAt ?? row.updatedAt,
                startedAt: log.currentTurnStartedAt ?? log.lastTaskStartedAt,
                totalTokens: log.totalTokens ?? row.totalTokens,
                contextTokens: log.contextTokens,
                contextWindow: log.contextWindow,
                tokenBreakdown: log.tokenBreakdown,
                reasoningEffort: log.reasoningEffort,
                collaborationMode: log.collaborationMode,
                integrations: log.integrations,
                timeline: log.timeline,
                availableToolCount: log.availableToolCount
            )
        }
    }

    private let clientHome: URL
    private let sqliteHome: URL
    private var cachedUsageWindows: [UsageWindow] = []
    private var cachedUsageObservedAt: Date?
    private var cachedPlanType: String?
    private var lastFullUsageScanAt: Date?

    init(environment: [String: String] = ProcessInfo.processInfo.environment) {
        let home = FileManager.default.homeDirectoryForCurrentUser
        clientHome = environment["CODEX_HOME"].map { URL(fileURLWithPath: $0) }
            ?? home.appendingPathComponent(".codex", isDirectory: true)
        sqliteHome = environment["CODEX_SQLITE_HOME"].map { URL(fileURLWithPath: $0) }
            ?? clientHome
    }

    func loadSnapshot(now: Date = Date()) throws -> DashboardSnapshot {
        let databaseURL = try locateStateDatabase()
        let rows = try loadThreads(databaseURL: databaseURL)
        guard !rows.isEmpty else {
            return DashboardSnapshot(
                currentSession: nil,
                recentSessions: [],
                usageWindows: cachedUsageWindows,
                usageObservedAt: cachedUsageObservedAt,
                planType: cachedPlanType,
                refreshedAt: now,
                errorMessage: nil
            )
        }

        let parsed = rows.prefix(6).map(parseThread)
        updateUsageCache(from: parsed.map(\.log))

        let needsFullUsageScan = cachedUsageWindows.isEmpty
            || lastFullUsageScanAt.map { now.timeIntervalSince($0) > 600 } ?? true
        if needsFullUsageScan {
            let remaining = rows.dropFirst(parsed.count).map(parseThread)
            updateUsageCache(from: remaining.map(\.log))
            lastFullUsageScanAt = now
        }

        let summaries = parsed.map { $0.summary(now: now) }
        return DashboardSnapshot(
            currentSession: summaries.first,
            recentSessions: Array(summaries.prefix(5)),
            usageWindows: cachedUsageWindows.sorted { $0.windowMinutes < $1.windowMinutes },
            usageObservedAt: cachedUsageObservedAt,
            planType: cachedPlanType,
            refreshedAt: now,
            errorMessage: nil
        )
    }

    private func parseThread(_ row: ThreadRow) -> ParsedThread {
        let url = URL(fileURLWithPath: row.rolloutPath)
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        let modifiedAt = attributes?[.modificationDate] as? Date ?? row.updatedAt
        let log = (try? SessionLogParser.parse(fileURL: url)) ?? SessionLogState()
        return ParsedThread(row: row, log: log, fileModifiedAt: modifiedAt)
    }

    private func updateUsageCache(from logs: [SessionLogState]) {
        guard let latest = logs
            .filter({ !$0.usageWindows.isEmpty && $0.usageObservedAt != nil })
            .max(by: { ($0.usageObservedAt ?? .distantPast) < ($1.usageObservedAt ?? .distantPast) })
        else { return }

        guard (latest.usageObservedAt ?? .distantPast) >= (cachedUsageObservedAt ?? .distantPast) else { return }
        cachedUsageWindows = latest.usageWindows
        cachedUsageObservedAt = latest.usageObservedAt
        cachedPlanType = latest.planType
    }

    private func locateStateDatabase() throws -> URL {
        let manager = FileManager.default
        let candidates = try manager.contentsOfDirectory(
            at: sqliteHome,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ).filter { url in
            url.lastPathComponent.hasPrefix("state_") && url.pathExtension == "sqlite"
        }

        guard let latest = candidates.max(by: { lhs, rhs in
            let left = (try? lhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let right = (try? rhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return left < right
        }) else {
            throw DataSourceError.stateDatabaseMissing(sqliteHome.path)
        }
        return latest
    }

    private func loadThreads(databaseURL: URL) throws -> [ThreadRow] {
        var database: OpaquePointer?
        let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX
        guard sqlite3_open_v2(databaseURL.path, &database, flags, nil) == SQLITE_OK, let database else {
            throw DataSourceError.databaseOpenFailed(databaseURL.path)
        }
        defer { sqlite3_close(database) }

        let query = """
        SELECT id, rollout_path, updated_at, tokens_used,
               COALESCE(model, ''), cwd
        FROM threads
        WHERE archived = 0
        ORDER BY updated_at DESC
        LIMIT 20
        """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, query, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw DataSourceError.queryFailed(String(cString: sqlite3_errmsg(database)))
        }
        defer { sqlite3_finalize(statement) }

        var rows: [ThreadRow] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            rows.append(ThreadRow(
                id: columnText(statement, 0),
                rolloutPath: columnText(statement, 1),
                updatedAt: Date(timeIntervalSince1970: TimeInterval(sqlite3_column_int64(statement, 2))),
                totalTokens: Int(sqlite3_column_int64(statement, 3)),
                model: columnText(statement, 4),
                cwd: columnText(statement, 5)
            ))
        }
        return rows
    }

    private func columnText(_ statement: OpaquePointer, _ index: Int32) -> String {
        guard let value = sqlite3_column_text(statement, index) else { return "" }
        return String(cString: value)
    }
}

enum DataSourceError: LocalizedError {
    case stateDatabaseMissing(String)
    case databaseOpenFailed(String)
    case queryFailed(String)

    var errorDescription: String? {
        switch self {
        case .stateDatabaseMissing(let path): "在 \(path) 中找不到本地会话状态库"
        case .databaseOpenFailed(let path): "无法只读打开 \(path)"
        case .queryFailed(let message): "本地会话状态查询失败：\(message)"
        }
    }
}
