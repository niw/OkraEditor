---
paths:
  - "**/*.swift"
---

# Coding Patterns

## Use value type `struct` or `enum` by default

Swift is unlike many other languages, specially optimized for value semantics.

Use `struct` or `enum` by default as long as there is an absolute necessity for reference types such as `class` or `actor`.


## `class` should have `actor` or must be `Sendable`

When using `class`, consider using `actor` if it has mutable state.
If not, give `Sendable` to it, or if it's a UI component such as a view model for `View`, give `@MainActor`.

There must not exist any `class` without `@MainActor` or `Sendable` eventually.

Yet in reality, it's not easy when it comes to some `AppKit` APIs.
This is the baseline of guidance for now.

```swift
// NG
final class C {
}

// OK
struct S: Sendable {
}

// OK
enum E: Sendable {
}

// OK
final actor A {
}

// OK
@MainActor
final class C {
}

// OK
final class C: Sendable {
}
```

## Singleton

All singleton patterns must have `actor` specification.

```swift
// NG
// This C.shared can be accessed anywhere, therefore unsafe.
public final class C {
    public let shared = C()
}

// OK
// This class is always accessed on the main thread.
// Singleton is always accessed on the main thread.
@MainActor
public final class S {
    public let shared = S()
}
```

If you absolutely need a singleton object that is not by default executed on the main thread, use the following pattern with a singleton specific own global actor.

```swift
// Either `Sendable` class, or `actor`.
public final class C: Sendable {
    @globalActor
    actor Actor: GlobalActor {
        static let shared = Actor()
    }

    // Give `@Actor` to any `static`.
    @Actor
    private static let shared = C()

    // ...
}
```


## `Task { ... }` inherits outer context

`Task {}` does not create a background thread.

If we want to run things in the background on `@MainActor` such as SwiftUI `View`, we need to detach it.
Keep slow synchronous work off the main actor by hopping to `Task.detached` and awaiting its value.

```swift
// SwiftUI `View` is `@MainActor`, therefore `MyView` is also `@MainActor`
struct MyView: View {
    var body: some View {
        Button("Push") {
            // Here is called on the main thread, obviously.

            Task {
                // Here is also called on the main thread.

                // This `someAsyncFunction` is called depending on how
                // `someAsyncFunction` is implemented, yet it doesn't matter
                // to the code in this `Task`.
                let result = try await someAsyncFunction()

                // Reentrant here after finishing `someAsyncFunction()` on the main thread.
                // This print() is called on the main thread.
                print(result)

                Task.detached {
                    // Here is called on a background thread.
                    // By default, any actor's default executor is always on a background thread.
                    // This print() is called on the background thread.
                    // Also, `result` is referenced from the background thread as well,
                    // Therefore, if it's a mutable reference type and not Sendable,
                    // the Swift compiler will warn you.
                    print(result)

                    Task { @MainActor in
                        // Here is called on the main thread, because its actor is MainActor.
                        print(result)
                    }
                }
            }
        }
    }
}
```

## Use the most narrowed access scope, avoid `public`

- Do not give `public` unless it's absolutely necessary.
- Give `private` by default, if possible.
- Do not use `fileprivate` unless it's absolutely necessary.


## Mark `Sendable` to all `public` value types (`struct` and `enum`) if they are Sendable

`public` value types are, even if implicitly Sendable, not marked as `Sendable`.

```swift
// NG
public struct S {
    public var s: String
    public var i: Int

    public init(s: String, i: Int) {
        self.s = s
        self.i = i
    }
}

// NG
public enum E {
    case success
    case error(code: Int)
}

// OK
public struct S: Sendable {
    public var name: String
    public var age: Int

    public init(name: String, age: Int) {
        self.name = name
        self.age = age
    }
}

// OK
public enum E: Sendable {
    case success
    case error(code: Int)
}
```


## Use `var` for all properties by default on `struct`

Please do not use `let` in `struct` by default.

```swift
// NG
struct S {
    let name: String
    let age: Int
}

// OK
struct S {
    var name: String
    var age: Int
}
```


## Give `final` to `class` and `actor`

If inheritance is not absolutely needed as API design, which is most cases, give `final`.

```swift
// NG
class C {
}

// NG
actor A {
}

// OK
final class C {
}

// OK
final actor A {
}
```


## Namespace with `enum`

Do not use `class` for namespace. If all functions of the `class` are `static`, it must not be `class` but a simple namespace.

If `class` instance doesn't have state (e.g. any properties) and has a singleton pattern, it's also a simple namespace.

```swift
// NG
public final class C {
    public static func f() {
    }

    public static func g() {
    }
}

// NG
public final class C {
    public let shared = C()

    func f() {
    }

    func g() {
    }
}

// OK
public enum C {
    public static func f() {
    }

    public static func g() {
    }
}
```


## Use `async` always from bottom to top

```swift
// OK
func f() async throws {
    let result = try await ... // Do something that takes time.
}

// NG
func f(_ completion: (String) -> Void) {
    Task {
        let result = try await ... // Do something that takes time.
        completion(result)
    }
}
```


## Wrap API without async with `withCheckedThrowingContinuation`

There are a variety of this API. Use the best one.

- `withCheckedContinuation(function:_:)`
- `withCheckedThrowingContinuation(function:_:)`

```swift
func f() async throws {
    try await withCheckedThrowingContinuation { continuation in
        apiThatTakesCompletionHandler(completion: { result, error in
            if let error {
                continuation.resume(throwing: error)
                return
            }
            continuation.resume(returning: result)
        })
    }
}
```


## Give `private` by default to `@State` and `@Environment`

As long as `@State` or `@Environment` is not used from `extension`, by default we should give `private` for these.
Not for `@Binding`.

```swift
// NG
struct MyView: View {
    @Environment(Injection.self)
    var injection
    @State
    var s: String

    var body: some View {
        // ...
    }
}

// OK
struct MyView: View {
    @Environment(Injection.self)
    private var injection
    @State
    private var s: String

    var body: some View {
        // ...
    }
}
```

## Use `@Observable` and `@State` instead of `@ObservableObject` and `@StateObject`

`@ObservableObject` and `@StateObject` are kind of deprecated old APIs and based on Combine, also trigger unnecessary updates on any changes on the object.

Follow the next pattern for any view model-like objects.

```swift
// `@Observable` is a generic callback API though, mostly specifically designed for SwiftUI `View` usage
// and it should be only used for that purpose, or it may have a lot of unnecessary difficulties.
// That means, since such `@Observable` should be used with SwiftUI `View`, which is `@MainActor`,
// therefore we should also mark any `@Observable` with `@MainActor`.
@MainActor
@Observable
final class ViewModel {
    // This property change can trigger View update.
    var name: String?

    // This wrapped property change also can trigger View update.
    var wrappedName: String {
        get {
            name ?? "default name"
        }
    }

    // Even if it's private(set), it can trigger View update.
    private(set) var privateName: String?

    func setPrivateName(_ name: String) {
        setPrivateName = name
    }

    // Any intermediate state for other tasks should be marked as
    // `@ObservationIgnored`, therefore any dependents will not
    // trigger View update.
    @ObservationIgnored
    private var intermediateState: String?
}
```

With `@Observable` object, it requires using `@Bindable` for binding read-write state.

```swift
struct MyView: View {
    @State
    private var viewModel = ViewModel()

    var body: some View {
        @Bindable
        var viewModel = viewModel

        TextEditor($viewModel.name)
    }
}
```

## Use `isolated deinit`.

Now, it is possible to access actor isolated properties with `isoalted deinit`.

```swift
// NG
@MainActor
class Renderer {
    private nonisolated(unsafe) var displayLink?: CADisplayLink

    // ...

    deinit {
        displayLink?.invalidate()
    }
}

// OK
@MainActor
class Renderer {
    private var displayLink?: CADisplayLink

    // ...

    isolated deinit {
        displayLink?.invalidate()
    }
}
```

## Do not use oneline `{ ... }` too much.

It's better to use multiline closure for better readability, especially when the closure is not a simple one.

```swift
// NG
Task { try await Task.sleep(for: .seconds(1.0)) }

// OK
Task {
    try await Task.sleep(for: .seconds(1.0))
}
```
