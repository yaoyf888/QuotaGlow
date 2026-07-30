import AppKit
import SwiftUI

enum DashboardPage: String, CaseIterable, Identifiable {
    case overview = "概览"
    case activity = "活动"

    var id: String { rawValue }
}

@MainActor
private final class DashboardUIState: ObservableObject {
    @Published var selectedPage: DashboardPage
    @Published var showsSettings: Bool

    init(selectedPage: DashboardPage, showsSettings: Bool) {
        self.selectedPage = selectedPage
        self.showsSettings = showsSettings
    }
}

struct DashboardView: View {
    @ObservedObject var store: StatusStore
    @Environment(\.pulsePreviewRendering) private var pulsePreviewRendering
    @StateObject private var launchAtLogin = LaunchAtLoginController()
    @StateObject private var uiState: DashboardUIState

    init(
        store: StatusStore,
        initialPage: DashboardPage = .overview,
        initialShowsSettings: Bool = false
    ) {
        self.store = store
        _uiState = StateObject(wrappedValue: DashboardUIState(
            selectedPage: initialPage,
            showsSettings: initialShowsSettings
        ))
    }

    var body: some View {
        ZStack(alignment: .top) {
            if pulsePreviewRendering {
                Color(red: 0.055, green: 0.065, blue: 0.078)
                    .ignoresSafeArea()
            } else {
                VisualEffectBackground()
                    .ignoresSafeArea()
            }

            VStack(spacing: 0) {
                header

                if !uiState.showsSettings {
                    pagePicker
                }

                if pulsePreviewRendering {
                    pageContent
                } else {
                    ScrollViewReader { proxy in
                        ScrollView(.vertical) {
                            Color.clear
                                .frame(height: 0)
                                .id("page-top")
                            pageContent
                        }
                        .scrollIndicators(.never)
                        .onChange(of: contentIdentity) { _ in
                            var transaction = Transaction()
                            transaction.disablesAnimations = true
                            withTransaction(transaction) {
                                proxy.scrollTo("page-top", anchor: .top)
                            }
                        }
                    }
                }
            }
        }
        .frame(width: 372, height: 560, alignment: .top)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Color.primary.opacity(0.10))
                .frame(height: 0.5)
        }
    }

    private var contentIdentity: String {
        uiState.showsSettings ? "settings" : uiState.selectedPage.rawValue
    }

    private var header: some View {
        HStack(spacing: 9) {
            ZStack {
                Circle()
                    .fill(Color.cyan.opacity(0.12))
                Image(systemName: "waveform.path.ecg")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.cyan)
            }
            .frame(width: 28, height: 28)
            .overlay(Circle().strokeBorder(.cyan.opacity(0.24), lineWidth: 0.5))

            VStack(alignment: .leading, spacing: 1) {
                Text("QuotaGlow")
                    .font(.system(size: 13, weight: .semibold))
                HStack(spacing: 5) {
                    StatusDot(state: store.snapshot.activityState)
                    Text(store.snapshot.activityState.label)
                    if let model = store.snapshot.currentSession?.model {
                        Text("·")
                        Text(model)
                            .lineLimit(1)
                    }
                }
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            headerControls
        }
        .frame(height: 52)
        .padding(.horizontal, 12)
        .background(Color.primary.opacity(0.025))
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color.primary.opacity(0.07))
                .frame(height: 0.5)
        }
    }

    @ViewBuilder
    private var headerControls: some View {
        if pulsePreviewRendering {
            headerButtons
        } else if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: 6) {
                headerButtons
            }
        } else {
            headerButtons
        }
    }

    private var headerButtons: some View {
        HStack(spacing: 6) {
            if store.isRefreshing {
                ProgressView()
                    .controlSize(.small)
                    .frame(width: 26, height: 26)
            } else {
                HeaderIconButton(symbol: "arrow.clockwise", help: "立即刷新") {
                    Task { await store.refresh() }
                }
            }

            HeaderIconButton(
                symbol: uiState.showsSettings ? "chevron.left" : "slider.horizontal.3",
                help: uiState.showsSettings ? "返回" : "设置"
            ) {
                uiState.showsSettings.toggle()
            }

            HeaderIconButton(symbol: "xmark", help: "关闭面板") {
                NSApplication.shared.keyWindow?.close()
            }
        }
    }

    private var pagePicker: some View {
        GeometryReader { proxy in
            let spacing: CGFloat = 2
            let itemWidth = (proxy.size.width - spacing) / 2

            ZStack(alignment: .leading) {
                InteractiveGlassSelection(cornerRadius: 6)
                    .frame(width: itemWidth, height: 25)
                    .offset(x: uiState.selectedPage == .overview ? 0 : itemWidth + spacing)
                    .allowsHitTesting(false)
                    .animation(
                        .interactiveSpring(response: 0.22, dampingFraction: 0.88),
                        value: uiState.selectedPage
                    )

                HStack(spacing: spacing) {
                    ForEach(DashboardPage.allCases) { page in
                        Button {
                            guard uiState.selectedPage != page else { return }
                            uiState.selectedPage = page
                        } label: {
                            Text(page.rawValue)
                                .font(.system(
                                    size: 10,
                                    weight: uiState.selectedPage == page ? .semibold : .medium
                                ))
                                .foregroundStyle(uiState.selectedPage == page ? .primary : .secondary)
                                .frame(width: itemWidth, height: 25)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(uiState.selectedPage == page ? .isSelected : [])
                    }
                }
            }
        }
        .frame(height: 25)
        .padding(2)
        .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.5)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }

    private var pageContent: some View {
        Group {
            if pulsePreviewRendering {
                pageBody
            } else if #available(macOS 26.0, *) {
                GlassEffectContainer(spacing: 10) {
                    pageBody
                }
            } else {
                pageBody
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
    }

    @ViewBuilder
    private var pageBody: some View {
        if uiState.showsSettings {
            settings
        } else if uiState.selectedPage == .overview {
            overview
        } else {
            activity
        }
    }

    private var overview: some View {
        VStack(spacing: 10) {
            if let error = store.snapshot.errorMessage {
                ErrorBanner(message: error)
            }

            SessionHero(session: store.snapshot.currentSession)

            if let session = store.snapshot.currentSession {
                TokenMetricsPanel(session: session)
                IntegrationSnapshotPanel(session: session)
            }

            UsagePanel(
                windows: store.snapshot.usageWindows,
                observedAt: store.snapshot.usageObservedAt,
                planType: store.snapshot.planType
            )
        }
    }

    private var activity: some View {
        VStack(spacing: 10) {
            if let session = store.snapshot.currentSession {
                IntegrationDetailPanel(session: session)
                ActivityTimelinePanel(events: session.timeline)
            }
            RecentSessionsPanel(sessions: store.snapshot.recentSessions)
        }
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionTitle(symbol: "slider.horizontal.3", title: "设置", detail: nil)

            VStack(alignment: .leading, spacing: 8) {
                Text("刷新频率")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                RefreshIntervalPicker(selection: $store.refreshInterval)
            }

            Divider()

            Toggle("登录时启动", isOn: Binding(
                get: { launchAtLogin.isEnabled },
                set: { launchAtLogin.setEnabled($0) }
            ))

            if let error = launchAtLogin.errorMessage {
                Text(error)
                    .font(.system(size: 10))
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()

            HStack {
                Label("本地只读", systemImage: "lock.shield")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("退出 QuotaGlow") {
                    NSApplication.shared.terminate(nil)
                }
            }
        }
        .padding(14)
        .pulseGlass(tint: .gray)
    }
}

private struct SessionHero: View {
    let session: SessionSummary?

    var body: some View {
        Group {
            if let session {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        StateLabel(state: session.state)
                        Spacer()
                        if let startedAt = session.startedAt, session.state == .working {
                            TimelineView(.periodic(from: .now, by: 1)) { context in
                                Label(elapsed(from: startedAt, to: context.date), systemImage: "timer")
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                        } else {
                            Text(session.updatedAt, style: .relative)
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                        }
                    }

                    HStack(spacing: 16) {
                        ContextGauge(session: session)

                        VStack(alignment: .leading, spacing: 6) {
                            VStack(alignment: .leading, spacing: 2) {
                                Label("项目目录", systemImage: "folder")
                                    .font(.system(size: 9, weight: .medium))
                                    .foregroundStyle(.secondary)

                                Text(session.projectName)
                                    .font(.system(size: 17, weight: .semibold))
                                    .lineLimit(1)
                                    .help(session.projectName)
                            }

                            Text(session.model)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)

                            HStack(spacing: 6) {
                                if let effort = session.reasoningEffort {
                                    MetaTag(symbol: "brain.head.profile", text: effort.uppercased())
                                }
                                if let mode = session.collaborationMode {
                                    MetaTag(symbol: "person.crop.circle", text: mode.capitalized)
                                }
                            }
                        }
                        Spacer(minLength: 0)
                    }

                }
            } else {
                EmptyState(symbol: "antenna.radiowaves.left.and.right.slash", text: "未发现本地 AI 会话")
            }
        }
        .padding(12)
        .pulseGlass(tint: session?.state == .working ? .green : .gray)
    }

    private func elapsed(from start: Date, to now: Date) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(start)))
        let hours = seconds / 3_600
        let minutes = (seconds % 3_600) / 60
        let remainder = seconds % 60
        if hours > 0 { return String(format: "%d:%02d:%02d", hours, minutes, remainder) }
        return String(format: "%02d:%02d", minutes, remainder)
    }
}

private struct ContextGauge: View {
    let session: SessionSummary

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.primary.opacity(0.08), lineWidth: 6)
            Circle()
                .trim(from: 0, to: session.contextFraction ?? 0)
                .stroke(gaugeColor, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))

            VStack(spacing: 1) {
                Text("\(session.contextRemainingPercent ?? 0)%")
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                Text("剩余")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 72, height: 72)
        .accessibilityLabel("上下文剩余 \(session.contextRemainingPercent ?? 0)%")
    }

    private var gaugeColor: Color {
        switch session.contextFraction ?? 0 {
        case 0.85...: .red
        case 0.65...: .orange
        default: .cyan
        }
    }
}

private struct TokenMetricsPanel: View {
    let session: SessionSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(
                symbol: "number",
                title: "Token",
                detail: "总计 \(session.totalTokens.compactCount)"
            )

            HStack(spacing: 0) {
                TokenMetric(symbol: "arrow.down", label: "输入", value: session.tokenBreakdown.input)
                metricDivider
                TokenMetric(symbol: "memorychip", label: "缓存", value: session.tokenBreakdown.cached)
                metricDivider
                TokenMetric(symbol: "arrow.up", label: "输出", value: session.tokenBreakdown.output)
                metricDivider
                TokenMetric(symbol: "brain", label: "推理", value: session.tokenBreakdown.reasoning)
            }

            if let context = session.contextTokens, let window = session.contextWindow {
                HStack {
                    Text("上下文占用")
                    Spacer()
                    Text("\(context.compactCount) / \(window.compactCount)")
                        .fontDesign(.monospaced)
                }
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .pulseGlass(tint: .cyan)
    }

    private var metricDivider: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.08))
            .frame(width: 1, height: 36)
    }
}

private struct TokenMetric: View {
    let symbol: String
    let label: String
    let value: Int

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 3) {
                Image(systemName: symbol)
                Text(label)
            }
            .font(.system(size: 9, weight: .medium))
            .foregroundStyle(.secondary)
            Text(value.compactCount)
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
    }
}

private struct IntegrationSnapshotPanel: View {
    let session: SessionSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            SectionTitle(
                symbol: "point.3.connected.trianglepath.dotted",
                title: "本轮能力",
                detail: session.availableToolCount > 0 ? "\(session.availableToolCount) 个动态工具可用" : nil
            )

            if session.integrations.isEmpty {
                EmptyState(symbol: "circle.dotted", text: "本轮尚未调用外部能力")
            } else {
                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: 7),
                        GridItem(.flexible(), spacing: 7)
                    ],
                    alignment: .leading,
                    spacing: 7
                ) {
                    ForEach(session.integrations.prefix(8)) { integration in
                        IntegrationChip(integration: integration)
                    }
                }
            }
        }
        .padding(12)
        .pulseGlass(tint: .purple)
    }
}

private struct IntegrationDetailPanel: View {
    let session: SessionSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(
                symbol: "point.3.connected.trianglepath.dotted",
                title: "能力活动",
                detail: "当前轮"
            )

            if session.integrations.isEmpty {
                EmptyState(symbol: "circle.dotted", text: "暂无 MCP、Skill 或工具活动")
            } else {
                ForEach(Array(session.integrations.prefix(10).enumerated()), id: \.element.id) { index, integration in
                    if index > 0 { Divider() }
                    HStack(spacing: 10) {
                        IntegrationIcon(integration: integration)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(integration.name)
                                    .font(.system(size: 12, weight: .medium))
                                    .lineLimit(1)
                                Text(integration.kind.rawValue)
                                    .font(.system(size: 8, weight: .bold))
                                    .foregroundStyle(color(for: integration.kind))
                            }
                            if let detail = integration.detail {
                                Text(detail)
                                    .font(.system(size: 10))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        Spacer()
                        if let lastUsed = integration.lastUsedAt {
                            Text(lastUsed, style: .relative)
                                .font(.system(size: 10))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .frame(minHeight: 34)
                }
            }
        }
        .padding(12)
        .pulseGlass(tint: .purple)
    }
}

private struct IntegrationChip: View {
    let integration: IntegrationActivity

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color(for: integration.kind))
                .frame(width: 6, height: 6)
            Text(integration.kind.rawValue)
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(color(for: integration.kind))
            Text(integration.name)
                .font(.system(size: 10, weight: .medium))
                .lineLimit(1)
        }
        .padding(.horizontal, 9)
        .frame(height: 26)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.07), in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.12), lineWidth: 0.5))
        .help(integration.detail ?? integration.name)
    }
}

private struct IntegrationIcon: View {
    let integration: IntegrationActivity

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(color(for: integration.kind))
            .frame(width: 28, height: 28)
            .background(color(for: integration.kind).opacity(0.10), in: RoundedRectangle(cornerRadius: 6))
    }

    private var symbol: String {
        switch integration.kind {
        case .mcp: "server.rack"
        case .skill: "sparkles"
        case .tool:
            switch integration.name {
            case "Terminal": "terminal"
            case "Web": "globe"
            case "File Edit": "square.and.pencil"
            case "Vision": "eye"
            case "Image Gen": "photo.badge.plus"
            default: "wrench.and.screwdriver"
            }
        }
    }
}

private struct UsagePanel: View {
    let windows: [UsageWindow]
    let observedAt: Date?
    let planType: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(
                symbol: "gauge.with.dots.needle.50percent",
                title: "额度",
                detail: planType?.uppercased()
            )

            if windows.isEmpty {
                EmptyState(symbol: "gauge.with.dots.needle.33percent", text: "暂未收到额度数据")
            } else {
                ForEach(Array(windows.enumerated()), id: \.element.id) { index, window in
                    if index > 0 { Divider() }
                    UsageWindowRow(window: window)
                }

                if let observedAt {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(Date().timeIntervalSince(observedAt) > 600 ? Color.orange : Color.green)
                            .frame(width: 5, height: 5)
                        Text("观测于 \(observedAt.formatted(.relative(presentation: .named)))")
                    }
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
                }
            }
        }
        .padding(12)
        .pulseGlass(tint: .orange)
    }
}

private struct UsageWindowRow: View {
    let window: UsageWindow

    var body: some View {
        VStack(spacing: 7) {
            HStack {
                Text(window.title)
                    .font(.system(size: 11, weight: .medium))
                Text("\(Int(window.usedPercent.rounded()))%")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                Spacer()
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(resetText(at: context.date))
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            QuotaBar(progress: window.usedPercent / 100, color: window.usedPercent >= 90 ? .red : .orange)
        }
    }

    private func resetText(at now: Date) -> String {
        guard let reset = window.resetsAt else { return "重置时间未知" }
        let remaining = max(0, Int(reset.timeIntervalSince(now)))
        if remaining == 0 { return "等待重置" }
        let days = remaining / 86_400
        let hours = (remaining % 86_400) / 3_600
        let minutes = (remaining % 3_600) / 60
        if days > 0 { return "\(days)天 \(hours)时后" }
        if hours > 0 { return "\(hours)时 \(minutes)分后" }
        return "\(minutes)分后"
    }
}

private struct QuotaBar: View {
    let progress: Double
    let color: Color

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(0.08))
                Capsule()
                    .fill(color)
                    .frame(width: proxy.size.width * min(max(progress, 0), 1))
            }
        }
        .frame(height: 5)
        .accessibilityValue("\(Int((progress * 100).rounded()))%")
    }
}

private struct ActivityTimelinePanel: View {
    let events: [TimelineEvent]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(symbol: "point.topleft.down.to.point.bottomright.curvepath", title: "活动时间线", detail: nil)

            if events.isEmpty {
                EmptyState(symbol: "clock.arrow.circlepath", text: "暂无活动记录")
            } else {
                ForEach(Array(events.reversed())) { event in
                    HStack(alignment: .top, spacing: 10) {
                        ZStack {
                            Circle()
                                .fill(color(for: event.kind).opacity(0.14))
                            Image(systemName: symbol(for: event))
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(color(for: event))
                        }
                        .frame(width: 24, height: 24)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(event.title)
                                .font(.system(size: 11, weight: .medium))
                            if let detail = event.detail {
                                Text(detail)
                                    .font(.system(size: 10))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        Spacer()
                        Text(event.timestamp, style: .relative)
                            .font(.system(size: 9))
                            .foregroundStyle(.tertiary)
                    }
                    .frame(minHeight: 28)
                }
            }
        }
        .padding(14)
        .pulseGlass(tint: .blue)
    }
}

private struct RecentSessionsPanel: View {
    let sessions: [SessionSummary]

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            SectionTitle(symbol: "rectangle.stack", title: "最近会话", detail: "\(sessions.count)")

            ForEach(Array(sessions.enumerated()), id: \.element.id) { index, session in
                if index > 0 { Divider() }
                HStack(spacing: 9) {
                    StatusDot(state: session.state)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(session.projectName)
                            .font(.system(size: 11, weight: .medium))
                            .lineLimit(1)
                        Text("\(session.model) · \(session.updatedAt.formatted(.relative(presentation: .numeric)))")
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    if let remaining = session.contextRemainingPercent {
                        Text("\(remaining)%")
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(minHeight: 32)
            }
        }
        .padding(14)
        .pulseGlass(tint: .gray)
    }
}

private struct SectionTitle: View {
    let symbol: String
    let title: String
    let detail: String?

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.secondary)
            Text(title)
                .font(.system(size: 11, weight: .semibold))
            Spacer()
            if let detail {
                Text(detail)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }
}

private struct StateLabel: View {
    let state: ActivityState

    var body: some View {
        HStack(spacing: 6) {
            StatusDot(state: state)
            Text(state.label)
                .font(.system(size: 10, weight: .semibold))
        }
    }
}

private struct StatusDot: View {
    let state: ActivityState

    var body: some View {
        ZStack {
            if state == .working {
                Circle()
                    .stroke(color.opacity(0.30), lineWidth: 2)
                    .frame(width: 11, height: 11)
            }
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
        }
        .frame(width: 11, height: 11)
        .accessibilityLabel(state.label)
    }

    private var color: Color {
        switch state {
        case .working: .green
        case .waiting: .orange
        case .idle: .secondary
        case .unknown: Color(nsColor: .tertiaryLabelColor)
        }
    }
}

private struct MetaTag: View {
    let symbol: String
    let text: String

    var body: some View {
        Label(text, systemImage: symbol)
            .font(.system(size: 8, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 7)
            .frame(height: 21)
            .background(Color.white.opacity(0.07), in: Capsule())
    }
}

private struct RefreshIntervalPicker: View {
    @Binding var selection: TimeInterval

    private let options: [(label: String, value: TimeInterval)] = [
        ("5 秒", 5),
        ("15 秒", 15),
        ("30 秒", 30),
        ("60 秒", 60)
    ]

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.value) { option in
                Button {
                    selection = option.value
                } label: {
                    Text(option.label)
                        .font(.system(size: 10, weight: selection == option.value ? .semibold : .medium))
                        .foregroundStyle(selection == option.value ? Color.primary : Color.secondary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 26)
                        .background {
                            if selection == option.value {
                                InteractiveGlassSelection(cornerRadius: 6)
                            }
                        }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.white.opacity(0.09), lineWidth: 0.5)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("刷新频率")
    }
}

private struct HeaderIconButton: View {
    @Environment(\.pulsePreviewRendering) private var pulsePreviewRendering
    let symbol: String
    let help: String
    let action: () -> Void

    @ViewBuilder
    var body: some View {
        if pulsePreviewRendering {
            button
                .background(Color.primary.opacity(0.07), in: Circle())
                .overlay(Circle().strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.5))
        } else if #available(macOS 26.0, *) {
            button
                .glassEffect(.regular.interactive(), in: Circle())
        } else {
            button
                .background(.thinMaterial, in: Circle())
                .overlay(Circle().strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.5))
        }
    }

    private var button: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .semibold))
                .frame(width: 26, height: 26)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

private struct InteractiveGlassSelection: View {
    @Environment(\.pulsePreviewRendering) private var pulsePreviewRendering
    let cornerRadius: CGFloat

    @ViewBuilder
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if pulsePreviewRendering {
            shape.fill(Color.primary.opacity(0.11))
        } else if #available(macOS 26.0, *) {
            Color.clear.glassEffect(.regular.interactive(), in: shape)
        } else {
            shape.fill(.thinMaterial)
        }
    }
}

private struct EmptyState: View {
    let symbol: String
    let text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
            Text(text)
        }
        .font(.system(size: 10))
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
    }
}

private struct ErrorBanner: View {
    let message: String

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text(message)
                .font(.system(size: 10))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .pulseGlass(tint: .orange)
    }
}

private struct VisualEffectBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .popover
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

private struct PulsePreviewRenderingKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var pulsePreviewRendering: Bool {
        get { self[PulsePreviewRenderingKey.self] }
        set { self[PulsePreviewRenderingKey.self] = newValue }
    }
}

private struct PulseGlassModifier: ViewModifier {
    @Environment(\.pulsePreviewRendering) private var pulsePreviewRendering
    let tint: Color?

    @ViewBuilder
    func body(content: Content) -> some View {
        if pulsePreviewRendering {
            content
                .background(Color.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(.white.opacity(0.14), lineWidth: 0.5)
                }
        } else if #available(macOS 26.0, *) {
            let glass = tint.map { Glass.regular.tint($0.opacity(0.045)) } ?? .regular
            content.glassEffect(glass, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        } else {
            content
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(.white.opacity(0.12), lineWidth: 0.5)
                }
        }
    }
}

private extension View {
    func pulseGlass(tint: Color? = nil) -> some View {
        modifier(PulseGlassModifier(tint: tint))
    }
}

private func color(for kind: IntegrationKind) -> Color {
    switch kind {
    case .mcp: .cyan
    case .skill: .purple
    case .tool: .green
    }
}

private func color(for kind: TimelineEventKind) -> Color {
    switch kind {
    case .task: .green
    case .reasoning: .purple
    case .tool: .cyan
    case .response: .orange
    }
}

private func symbol(for kind: TimelineEventKind) -> String {
    switch kind {
    case .task: "bolt.fill"
    case .reasoning: "brain"
    case .tool: "wrench.and.screwdriver"
    case .response: "text.bubble"
    }
}

private func color(for event: TimelineEvent) -> Color {
    if event.title.contains("MCP") { return .cyan }
    if event.title.contains("Skill") { return .purple }
    return color(for: event.kind)
}

private func symbol(for event: TimelineEvent) -> String {
    if event.title.contains("MCP") { return "server.rack" }
    if event.title.contains("Skill") { return "sparkles" }
    return symbol(for: event.kind)
}

private extension Int {
    var compactCount: String {
        let value = Double(self)
        if self >= 1_000_000 {
            return String(format: "%.1fM", value / 1_000_000)
        }
        if self >= 1_000 {
            return String(format: "%.1fK", value / 1_000)
        }
        return "\(self)"
    }
}
