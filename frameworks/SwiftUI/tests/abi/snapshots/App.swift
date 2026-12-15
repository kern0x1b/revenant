import Foundation
import SwiftUI
import UIKit

@main
struct SnapshotApp: App {
    var body: some Scene {
        WindowGroup {
            let name = ProcessInfo.processInfo.environment["SCREEN"] ?? ""
            Screens.view(named: name)
                .frame(width: 320, height: 480)
                .background(Color.white)
                .clipped()
                .background(GeometryReader { proxy in
                    Color.clear.onAppear { Report.write(name: name, frame: proxy.frame(in: .global)) }
                })
                .frame(width: 320, height: 480, alignment: .topLeading)
        }
    }
}

enum Report {
    static func write(name: String, frame: CGRect) {
        let value: [String: Double] = ["x": Double(frame.minX), "y": Double(frame.minY),
                                       "width": Double(frame.width), "height": Double(frame.height),
                                       "scale": Double(UIScreen.main.scale)]
        guard let data = try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]) else { return }
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        try? data.write(to: documents.appendingPathComponent("\(name)-frame.json"))
    }
}
