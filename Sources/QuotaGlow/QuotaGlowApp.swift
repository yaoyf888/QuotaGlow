import AppKit
import Darwin
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.accessory)
    }
}

@main
struct QuotaGlowApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store = StatusStore()

    init() {
        guard CommandLine.arguments.contains("--diagnose") else { return }

        let completion = DispatchSemaphore(value: 0)
        var exitCode = EXIT_SUCCESS
        Task.detached {
            do {
                let snapshot = try await LocalSessionDataSource().loadSnapshot()
                let session = snapshot.currentSession
                print("session=\(session?.id ?? "none")")
                print("state=\(session?.state.rawValue ?? "unknown")")
                print("model=\(session?.model ?? "unknown")")
                print("context=\(session?.contextTokens ?? 0)/\(session?.contextWindow ?? 0)")
                print("reasoning_effort=\(session?.reasoningEffort ?? "unknown")")
                print("integrations=\(session?.integrations.map { "\($0.kind.rawValue):\($0.name)" }.joined(separator: ",") ?? "")")
                print("timeline_events=\(session?.timeline.count ?? 0)")
                print("usage_windows=\(snapshot.usageWindows.count)")
                print("recent_sessions=\(snapshot.recentSessions.count)")
                fflush(stdout)
            } catch {
                fputs("diagnose_error=\(error.localizedDescription)\n", stderr)
                exitCode = EXIT_FAILURE
            }
            completion.signal()
        }
        completion.wait()
        exit(exitCode)
    }

    var body: some Scene {
        MenuBarExtra {
            DashboardView(store: store)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: store.snapshot.activityState.symbolName)
                Text(store.snapshot.menuBarText)
                    .monospacedDigit()
            }
        }
        .menuBarExtraStyle(.window)
    }
}
