# Carry a framework and order the Backports in an application

Two things an application that links a prebuilt engine and the Backports package needs: the framework the engine package installs has to be in the bundle where the import check can see it, and the Backports libraries have to come before the other libraries of the link line.

## Carry a framework from a package

`app.frameworks` names packages. A package that installs a `.framework` under `bundle/Frameworks/` has it placed in the bundle's `Frameworks` folder as `Name.framework/Name`, next to the plain libraries of the package. The framework keeps its install name, which has to be `@executable_path/Frameworks/Name.framework/Name`, so an application that links it by that name loads it from its own bundle.

```lua
target("Host")
    add_rules("revenant::app")
    add_packages("webkit-engine-prefixed")
    set_values("app.frameworks", "webkit-engine-prefixed")
```

The import check reads the placed framework as an image of the application. Without it the check refuses the application with `loads @executable_path/Frameworks/Name.framework/Name, which neither the device nor this build provides`, because a framework copied through `app.resources` is not an image the application declares. A package that installs neither a library nor a framework under `bundle/Frameworks/` is refused when the application is built.

## Order the Backports ahead of the other libraries

An application that requires the `backports` package has that package's libraries ordered ahead of the other libraries its link line gets from the target and its packages. A package sets `REVENANT_LINK_FIRST=1` to ask for this, and `backports` does. The `app` rule does this with `linkorders`, which xmake applies to a target linked as C, C++ or Objective-C. It does not apply them to a target linked by Swift (xmake's linker kind `scld`): that link line keeps the target's own libraries ahead of the packages', and names the package libraries in the order of the target's packages. There the `swift` rule moves `swift-runtime` and `libcxx` behind every other package whenever the target names `swift-runtime`, so their `-lc++` and `-lapple-compat` follow the Backports in an app and in a `daemon`. The linker takes a symbol from the first library of the command line that provides it, and two libraries behind the Backports provide symbols that a Backports library exports too:

| Symbol | Other provider | Backports first | Other provider first |
| --- | --- | --- | --- |
| `_os_unfair_lock_lock`, `_os_unfair_lock_unlock` | libc++, which re-exports them from libc++abi | bound to `libSystemBackports` | bound to `libc++` |
| `_os_signpost_enabled` | `libapple-compat.a` | bound to `libFoundationBackports` | the archive's definition is linked into the program |

The Swift runtime libraries do not decide this. They re-export no system framework, and a symbol that both a runtime library and a Backports library export is a weak definition in the Backports library, which loses to the runtime's definition in either order.

The Backports libraries also have to come before the system frameworks: with `-framework CoreFoundation` first, `_CFRunLoopTimerSetTolerance` binds to CoreFoundation, where the iOS 6 release leaves it NULL. xmake puts the libraries ahead of the frameworks without `linkorders`.

Nothing is declared in the application: the order follows from the `backports` package. The import check reports `link libXBackports.dylib before X` when a weak import is bound to a library of the device's shared cache that does not export it while a Backports library does; an image that is not linked from source is rebound with [revenant.rebind](rebind.md). It does not see a symbol bound to libc++ or taken from `libapple-compat.a`.

Libraries taken as source targets with `add_deps` follow the target's package libraries, so a Swift target that takes the Backports that way still binds `_os_unfair_lock_lock` and `_os_unfair_lock_unlock` to libc++.
