import CoreGraphics
import Foundation
import lib_greeter

@_cdecl("hello_length")
public func helloLength() -> Int32 {
    let greeter = Greeter()
    greeter.name = ProcessInfo.processInfo.processName
    // Data, the String bridge and a CGFloat take symbols of the Swift runtime's own overlays.
    let greeting: String = greeter.greeting()
    let bytes = Data(greeting.utf8)
    var length = (greeting as NSString).length + String(format: "%.0f", CGFloat(bytes.count)).count
    // A symbol of the Foundation overlay which no marker of Apple's moves.
    if #available(iOS 16, *) {
        length += URLComponents(string: greeting)?.encodedHost?.count ?? 0
    }
    return Int32(length)
}
