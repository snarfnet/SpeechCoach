import SwiftUI

@main
struct SpeechCoachApp: App {
    @StateObject private var store = SessionStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
        }
    }
}

struct ContentView: View {
    var body: some View {
        TabView {
            PracticeView()
                .tabItem {
                    Label(String(localized: "Practice"), systemImage: "mic.circle.fill")
                }
            HistoryView()
                .tabItem {
                    Label(String(localized: "History"), systemImage: "clock.fill")
                }
        }
        .tint(Color.scAccent)
    }
}
