import Foundation
import ServiceManagement

@MainActor
final class StatusStore: ObservableObject {
    @Published private(set) var snapshot = DashboardSnapshot.empty
    @Published private(set) var isRefreshing = false
    @Published var refreshInterval: TimeInterval {
        didSet {
            UserDefaults.standard.set(refreshInterval, forKey: Self.refreshKey)
            scheduleTimer()
        }
    }

    private static let refreshKey = "refreshInterval"
    private let dataSource = LocalSessionDataSource()
    private var timer: Timer?

    init(snapshot: DashboardSnapshot = .empty, startsRefreshing: Bool = true) {
        self.snapshot = snapshot
        let saved = UserDefaults.standard.double(forKey: Self.refreshKey)
        refreshInterval = saved > 0 ? saved : 15
        guard startsRefreshing else { return }
        Task { [weak self] in
            self?.scheduleTimer()
            await self?.refresh()
        }
    }

    deinit {
        timer?.invalidate()
    }

    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        do {
            snapshot = try await dataSource.loadSnapshot()
        } catch {
            snapshot = DashboardSnapshot(
                currentSession: snapshot.currentSession,
                recentSessions: snapshot.recentSessions,
                usageWindows: snapshot.usageWindows,
                usageObservedAt: snapshot.usageObservedAt,
                planType: snapshot.planType,
                refreshedAt: Date(),
                errorMessage: error.localizedDescription
            )
        }
    }

    private func scheduleTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: refreshInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                await self?.refresh()
            }
        }
        timer?.tolerance = min(2, refreshInterval * 0.1)
    }
}

@MainActor
final class LaunchAtLoginController: ObservableObject {
    @Published private(set) var isEnabled = SMAppService.mainApp.status == .enabled
    @Published private(set) var errorMessage: String?

    func setEnabled(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            isEnabled = SMAppService.mainApp.status == .enabled
            errorMessage = nil
        } catch {
            isEnabled = SMAppService.mainApp.status == .enabled
            errorMessage = error.localizedDescription
        }
    }
}
