import SwiftUI

/// IMAXX for Apple TV (tvOS 17+). Same screens as the Flutter TV app
/// (lib/ui/tv) and the web TV app (tv/web): Home, Details, Player, Search,
/// My Space, Account/TV sign-in.
@main
struct ImaxxTVApp: App {
    @ObservedObject private var session = TVSession.shared
    @ObservedObject private var status = AppStatus.shared

    var body: some Scene {
        WindowGroup {
            Group {
                if let cover = status.cover {
                    StatusCover(cover: cover)
                } else if session.stage == .choosingProfile {
                    ProfilesView()
                } else {
                    TabView(selection: $session.tab) {
                        HomeView().tabItem { Text("Home") }.tag(TVSession.Tab.home)
                        SearchView().tabItem { Text("Search") }.tag(TVSession.Tab.search)
                        MyListView().tabItem { Text("My Space") }.tag(TVSession.Tab.mySpace)
                        AccountView().tabItem { Text("Account") }.tag(TVSession.Tab.account)
                    }
                }
            }
            .background(Theme.bg)
            .preferredColorScheme(.dark)
            .tint(Theme.gold)
            .fullScreenCover(item: $session.paywall, onDismiss: session.paywallClosed) { PaywallView(paywall: $0) }
            .background {
                Color.clear.fullScreenCover(item: $session.screenLimit, onDismiss: session.screenLimitClosed) { ScreenLimitView(limit: $0) }
            }
            .notice($session.notice)
            .task { await status.load() }
        }
    }
}
