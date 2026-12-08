# Where JavaScriptCore spends the start of a React Native host

The React Native host runs the application's bundle on JavaScriptCore. Before the first screen appears, the
start is spent almost entirely in the evaluation of the bundle.

## What starts when

The host starts React, creates the Expo app context, and then hands the whole bundle to `evaluateJavaScript`.
That call runs the application's `main`. The time at which the first screen is complete is not measured.

The first part of the start is React Native's own setup on the native side and runs almost nothing inside
JavaScriptCore. Almost all of the startup cost sits in the evaluation that follows.

## Parsing is the start

During the evaluation most of the JavaScript thread's time is spent inside JavaScriptCore's parser and
bytecode generator. Parsing happens in two passes over the same source. The first pass is the preparser
(`SyntaxChecker`), which checks the syntax of every function without building a tree. The second is the full
parse (`ASTBuilder`) of the top level and of what runs at once. The lexer is the largest single item. The whole
source is lexed before the first line runs, so the source size drives the start directly.

The engine parses functions lazily. A function that is called for the first time is parsed and compiled then,
so parsing does not end with the evaluation. After `main`, it is still the largest cost.

## Execution, garbage collection and the compiler threads

After `main`, the time moves to running the application and to the collector, whose marking runs on the
`Heap Helper Thread`. The compiler is not a large cost at start: the JIT worklist helper works in the DFG compiler,
and the JavaScript thread spends little time in JIT or DFG code. The compiler matters when code gets hot.

## What this means for the host

Startup on this bundle is a parsing problem first and a collection problem second. Any change that shrinks the
source the engine must lex, or that avoids the second parse of the top level, moves the start more than a change to
the interpreter or the compiler. Shipping bytecode instead of source removes the lexing and most of the lazy
parsing; the Hermes path does that with bytecode compiled on the Mac, see
[Hermes for the React Native host](../../reference/react-native/hermes.md).

A bytecode cache would also remove most of the parsing. The host does not load one. Any cache the host loads is
executed code, so it must be written where only the host can write it, and it must be checked against a digest of
the bundle before it is loaded: on iOS 6 every app runs as the `mobile` user, and `/var/tmp` is writable by any app.
