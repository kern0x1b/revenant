import SwiftUI

@main
struct SnapshotApp: App {
    var body: some Scene {
        WindowGroup {
            Screens.view(named: ProcessInfo.processInfo.environment["SCREEN"] ?? "")
                .frame(width: 320, height: 480)
                .background(Color.white)
                .clipped()
                .frame(width: 320, height: 480, alignment: .topLeading)
        }
    }
}
