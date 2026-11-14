# Swift client (ShelfCheckKit)

`ShelfCheckKit/` is a Swift package holding the network layer for the ShelfCheck API:
models plus an async client. Screens (SwiftUI) live in the Xcode app, not here.
`Examples/` has sample SwiftUI code to copy into the app target.

## Test it (no Xcode, no server needed)

    cd swift/ShelfCheckKit
    swift test

This runs the unit tests, which decode sample API responses and check the requests the client builds.

## Test it against the real API

Start the API (`npm run dev`), then:

    SHELFCHECK_API_URL=http://localhost:3000 swift test                 # macOS / Linux
    $env:SHELFCHECK_API_URL="http://localhost:3000"; swift test         # Windows PowerShell

Without the variable, the live tests are skipped.

## Use it in the Xcode app

1. File > Add Package Dependencies... > Add Local... > choose `swift/ShelfCheckKit`
2. Add the `ShelfCheckKit` library to the app target
3. `import ShelfCheckKit` and call `ShelfCheckAPI()`

Teammates just `git pull`; nothing is copied by hand.