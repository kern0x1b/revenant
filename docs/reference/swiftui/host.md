# Host probes

The programs in `frameworks/SwiftUI/tests/host/` compare values that only Apple's framework knows with the module's values.
They build and run on the **host**, macOS with the host's own Swift. They are not part of the module. Each program's
command is in its header.

## hostrenderer.swift

```
$ swiftc -O hostrenderer.swift -o hostrenderer && ./hostrenderer
colorMode=nonLinear rendersAsynchronously=false isOpaque=true
drawsPlatformViews=true prefersDisplayCompositing=false
maxDrawableCount=3 rbColorMode=nil
```

The program prints the seven defaults of `_RendererConfiguration.RasterizationOptions`. The module's type in
`frameworks/SwiftUI/src/Rasterizations.swift` must use the same defaults. The SDK interface declares the seven properties
and a bare `init()` without values, so the framework is the only source of the defaults. The type is underscored, which in
Swift is public, so the host can name it.

## springcmp.swift

Compares the module's `Spring` with Apple's `SwiftUI.Spring` over value, velocity, update and the `Animatable` forms of both,
for critical, under-damped and over-damped springs. The last line is `compared N numbers; worst difference ...`, after a
`DIFF` line for each number that is not Apple's.

It also compares the equality and hashing of springs and of the animations made of them, and, for
`Animation.interpolatingSpring`, the mass, stiffness and damping that Apple's animation holds (read by reflection), and the
values it answers. Those values are asked of `Animation.animate(value:time:context:)`, whose `AnimationContext` has no public
initializer. The program builds one in memory from an `AnimationState` and `EnvironmentValues`. If a later macOS changes the
layout of that struct, the values come out wrong or the program crashes; the held numbers and equalities stand alone.

The spring answers of `Animation.spring` and its named forms are asked in step order from one context, because the animation
integrates from the state it kept. `FluidTrack` is compared with its steps of 1/300 s, and with the step after which it answers
nothing. The program asks Apple's fluid spring step by step until the step at which it answers nothing, and the port's
`FluidTrack` finds the same step.

## retargetcmp.swift

Needs a window server. It compares a value that is told to go somewhere else while it is on its way: Apple's animation,
a `Shape` in an `NSHostingView` in a window that is not shown, against the port's `Passage` (`Flights.swift`). The program
records the data each is drawn with and the time, for the first animation begun from nothing and the second (or none) a
number of seconds into it. A record is matched if the port has it at any time within 3 ms of it, because the run loop gives
the moments and the fluid spring is a staircase of steps of 1/300 s.

`retargetcmp pins` prints the lines for `frameworks/SwiftUI/tests/main.swift` instead: the width of a bar at moments after
the second animation began.

A fluid spring that is delayed or sped up and told to go somewhere else is not matched by any rule. The port starts it from
the value's current position with no speed.
