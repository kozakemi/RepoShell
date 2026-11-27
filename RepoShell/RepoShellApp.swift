import SwiftUI

@main
struct RepoShellApp: App {
    @StateObject private var store = RepoStore()

    init() { UserDefaults.standard.set(false, forKey: TerminalEnvironmentStore.pendingKey) }

    var body: some Scene {
        WindowGroup {
            Group {
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("--terminal-reset-qa") { TerminalResetQAView() }
                else if ProcessInfo.processInfo.arguments.contains("--list-qa") { ListQAView() }
                else if ProcessInfo.processInfo.arguments.contains("--gesture-qa") { GestureQAView() }
                else { regularContent }
                #else
                regularContent
                #endif
            }
            .tint(Color("AccentText"))
        }
    }
    @ViewBuilder private var regularContent: some View {
        Group {
            #if ISH_PROTOTYPE
            if ProcessInfo.processInfo.arguments.contains("--ish-prototype") {
                IshPrototypeView()
            } else {
                RepoListView().environmentObject(store)
            }
            #else
            RepoListView()
                .environmentObject(store)
            #endif
        }.onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
            RenderedGitCache.removeAll()
        }
    }

}
