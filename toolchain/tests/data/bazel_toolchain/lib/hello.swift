import Foundation
import lib_greeter

@_cdecl("hello_length")
public func helloLength() -> Int32 {
    let greeter = Greeter()
    greeter.name = ProcessInfo.processInfo.processName
    return Int32(greeter.greeting().count)
}
