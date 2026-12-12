# Backports: open gaps and members that differ from the real API

## Open gaps: declaration and reporting

The Swift overlays of the Backports are Swift targets of one component, `frameworks/Backports/src/Swift`, and their wrapper packages
(`revenant@appintents`, `revenant@activitykit`, `revenant@tipkit`, `revenant@widgetkit` and the others) are thin wrappers of those
targets. A member that the Backports do not provide yet is not stubbed with an empty symbol. It is declared as an open gap:

- **Declaring.** A Swift target calls `open_gap(name, cause)`, defined in `frameworks/Backports/src/Swift/xmake.lua`. An Objective-C
  library entry of `frameworks/Backports/xmake.lua` takes the same form through its `gap` field.
- **Building.** The gap raises in `before_build`. Configuring succeeds; building the target fails with
  `<name> is not yet backported to iOS <deployment>: <cause>; see the open gaps in frameworks/Backports/README.md`. A Swift target with a
  minimum raises the same way when the build targets an older iOS, and names that minimum.
- **Wrappers.** The wrapper package of a gap target raises the same message on load (`packages/m/musickit/xmake.lua` is one), so a
  consumer project fails when it configures.
- **Where the list is.** `frameworks/Backports/README.md` names each gap in backticks. The gaps that stop a build are under its
  "Lowering gaps" section. The members that are partly backported and build are under "Open gaps".
- **Check.** `./xmakew test -P . repository/open_gaps` runs `tools/open_gaps.lua`. It reads every `open_gap` name in
  `frameworks/Backports/src/Swift/xmake.lua` and fails when the README does not name that gap in backticks, or when the file declares no
  gap. A name in the README that no `open_gap` declares is not reported, because the README also names partly backported members.

Members that are implemented but do not do what the real API does are named in the "Limits" section of
`frameworks/Backports/README.md`, which states what each one does instead.

## Below OpenGLES on the iPhone 4S

The Metal backport draws through OpenGLES ES 2.0 (`frameworks/Backports/src/Metal`). The following facts come from a static reading of
the iOS 6.1.3 images of the iPhone 4S. Nothing has run on a device for them. They bound any change below the OpenGLES API:

- The GL images export no program-binary entry point (`glGetProgramBinary`, `glProgramBinary`, `glGetProgramBinaryOES`), and no binary
  shader format is named. An app cannot load precompiled GL shaders.
- Shaders are compiled at run time. The GLSL ES front end is in `libGLProgrammability`. The SGX543 back end (USSE code) runs at draw
  time, inside the driver `IMGSGX543GLDriver`. The driver caches the linearized PP stream in the `fscache` store, keyed by SHA-256, not
  USSE code.
- The kernel extension `com.apple.driver.IMGSGX543` checks vendor payloads and render commands (`copyAndValidateVendorPayload`,
  `validateRenderCommand`, `validateBind`), and it looks up the AMFI service. A command stream written from user space meets these
  checks. The names are known; the routines were not read.
- Each GL submission is an `IOConnect` call made by IOAccelerator. `glFinish` is one submission and one wait.

