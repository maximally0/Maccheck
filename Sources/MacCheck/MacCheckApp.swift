import SwiftUI
import MacCheckCore

@main
struct MacCheckApp: App {
    var body: some Scene {
        Window("MacCheck", id: "inspection") {
            Text("MacCheck \(MacCheckVersion.app)")
        }
    }
}
