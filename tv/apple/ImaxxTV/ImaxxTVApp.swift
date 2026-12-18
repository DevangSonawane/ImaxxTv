import SwiftUI

/// IMAXX for Apple TV (tvOS 17+). Same screens as the Flutter TV app
/// (lib/ui/tv) and the web TV app (tv/web): Home, Details, Player, Search,
/// My Space, Account/TV sign-in.
@main
struct ImaxxTVApp: App {
    var body: some Scene {
        WindowGroup {
            TabView {
                HomeView().tabItem { Text("Home") }
                SearchView().tabItem { Text("Search") }
                MyListView().tabItem { Text("My Space") }
                SignInView().tabItem { Text("Account") }
            }
            .background(Theme.bg)
            .preferredColorScheme(.dark)
            .tint(Theme.gold)
        }
    }
}
