import SwiftUI

@main
struct PhoneLinkApp: App {
    @StateObject private var server = LinkServer()

    var body: some Scene {
        WindowGroup {
            ContentView().environmentObject(server)
        }
    }
}
