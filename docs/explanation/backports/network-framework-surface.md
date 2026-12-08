# The Network framework backport

The Network module is built from `frameworks/Backports/src/Network`. `NWPathMonitor.swift` defines
`public final class NWPathMonitor` (line 338). The same directory holds the endpoint, interface, connection, listener,
framer and TLS sources (`NWEndpoint.swift`, `NWConnection.swift`, `NWListener.swift`, `NWProtocolFramer.swift`,
`NWProtocolTLS.swift`), with the C and Objective-C code under them (`nw_connection.m`, `RevenantNWSupport.c`).

The module is built and installed by the package `revenant@network` (`packages/n/network/xmake.lua`, iphoneos only,
depends on `revenant@swift-runtime`). `import Network` resolves to that module, so a port that imports Network must
install the package.

## Path monitor

`NWPathMonitor` provides `init()`, `init(requiredInterfaceType:)`, `init(prohibitedInterfaceTypes:)`,
`pathUpdateHandler`, `currentPath` and `start(queue:)`. A path reports `status` and `usesInterfaceType(_:)`.

`usesInterfaceType(_:)` is an approximation. It compares the type that `NWPath` derives from the path flags and the
available interfaces (`NWPathMonitor.swift:79`): cellular when the path is expensive, otherwise the first of Wi-Fi,
wired Ethernet, loopback and other that an available interface has.

## Limits

- No test in the tree checks on a device that the members above behave as the system's do.
