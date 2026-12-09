# CLAUDE.md

Native iOS app that recommends the order to post photos so a profile grid looks varied and intentional. Full requirements: `docs/requirements.md`.

## Stack
- Swift, SwiftUI, iPhone only, iOS 27+.
- Targets: app + Share Extension, sharing images through an App Group.
- Apple frameworks only: Vision, Core Image, Foundation Models, PhotosUI. Ask before adding any dependency.
- No network calls, no backend, no analytics or crash SDKs.

## How to work
- Minimal code. No over-abstraction: plain structs and functions, no protocols or layers "for later".
- Keep files small and named by what they do (`GridSimulation.swift`, `CellCropper.swift`).
- All thresholds and weights live in `Tuning.swift` as named constants.
- New Swift files: create them in `Gridcadence/` or `GridcadenceTests/`, as appropriate. These are Xcode synchronized folders, so new files are automatically included in their respective targets. Do not manually modify target membership.
- Never modify `.xcodeproj` or `.pbxproj` files. If a task requires a new target, capability, build setting, or other Xcode project configuration change, explain what needs to change and let me handle it in Xcode.
- Plan before coding anything non-trivial. Work on the current step only (spike first, app after).

## Device-only code
Vision requests and Foundation Models don't run in the Simulator. Don't try.
- Keep them behind thin functions that return plain values (metrics, strings).
- Test everything else with fixture metrics.
- When device output is needed, ask me to run it on my phone and paste the logs.

## Tests
- Swift Testing. Unit-test the pure logic: cell cropping, grid shift + pinned posts, permutation scoring.
- Fixture screenshots and photos are in `GridcadenceTests/Fixtures/`.
- Run: `xcodebuild test -project <Project>.xcodeproj -scheme <Scheme> -destination 'platform=iOS Simulator,name=<Simulator>'`

## Git
- Small commits with clear messages. Don't push unless I ask.
