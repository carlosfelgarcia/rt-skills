# Simplicity: swift-app

The Swift forms of the rules in `rules/simplicity.md`.

- **Unneeded code**: an `#available` check at or below the deployment target, a `guard let` or `??` on a value that is never `nil`, an initializer the compiler would synthesize.
- **Reinvention**: hand-written code for what the standard library, Foundation or SwiftUI provides at the deployment target in the stack settings, such as `Dictionary(grouping:by:)`, `FormatStyle` or `ContentUnavailableView`. Name the API and the OS version it needs in `Checked`.
- **Tangled flow**: a pyramid of `if let` that `guard` flattens; a completion handler wrapped around an API that has an `async` version.
- **Extra state**: a `@State` or stored property that a computed property could give; an `onChange` that copies one state into another; a `@State` copy of a parent's value, where a `let` or `@Binding` works; `isLoading`, `error` and `data` side by side, where one enum rules out the impossible mixes.
- **Speculative Generality**: a protocol with one conformer and no test fake; a generic used with one type.
- **Middle Man**: a view model whose members only forward to the model.

**Keep**, as reasons that often hold: a stored value that saves heavy work in a `body`; a draft copy the user can cancel; a `Codable` key or SwiftData property that saved data already has; a protocol that a test fake or a preview conforms to; a type erasure or explicit type that the compiler needs.
