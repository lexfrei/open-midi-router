# Building Open MIDI Router

Open MIDI Router requires macOS 14 or later, Swift 6 and Xcode 26 or later. Xcode 26 is the first version that compiles the Icon Composer application icon. The Makefile defines the build and verification commands. `MIDIRouter.xcodeproj` is committed and edited directly, in Xcode or as text. `App/Sources` and `App/UITests` are folder-synchronized groups: Swift files added to or removed from them join or leave their target without a project change.

## Application version

`MARKETING_VERSION` (the user-visible version) and `CURRENT_PROJECT_VERSION` (the build number) are project-level build settings in `MIDIRouter.xcodeproj/project.pbxproj`, set once in each of the Debug and Release project configurations. Targets do not override them. To release a new version, change both `MARKETING_VERSION` lines to the same value, for example:

```bash
sed -i '' 's/MARKETING_VERSION = 0.2.3;/MARKETING_VERSION = 0.2.4;/' MIDIRouter.xcodeproj/project.pbxproj
```

The App Store workflow fails unless both configurations hold the same numeric version and it runs from the matching `v<version>` tag. It overrides `CURRENT_PROJECT_VERSION` with its own build number, so the committed value only applies to local builds.

## Build the application

From the repository root:

```bash
make check
make app
open ".build/xcode/Build/Products/Release/Open MIDI Router.app"
```

`make app` builds a universal arm64/x86_64 application, verifies its ad-hoc signature and checks that its BSD license is included. It does not produce a Developer ID signature or notarization.

Use a separate build directory when preparing an artifact without replacing an existing build:

```bash
make app DERIVED="$PWD/.build/release"
```

Do not launch a second instance alongside an active application without checking its virtual-port identities and session settings.

## Mac App Store builds

The Mac App Store requires App Sandbox. `App/MIDIRouter.entitlements` enables the sandbox, Bluetooth for the system Bluetooth MIDI window, and read-write access to files chosen in open and save panels. Only the App Store targets apply it; `make app` and GitHub release builds stay unsandboxed, so existing sessions in `~/Library/Application Support/MIDI Router` keep working. A sandboxed build stores its session in `~/Library/Containers/dev.lexfrei.midi-router` instead.

```bash
make app-sandbox
make app-store TEAM_ID=<team id> BUILD_NUMBER=<build number>
```

`make app-sandbox` builds an ad-hoc-signed sandboxed application at `.build/sandbox/Build/Products/Release/Open MIDI Router.app` for local checks. `make app-store` archives the application, signs it with the `Apple Distribution` identity and the `MIDI Router Mac App Store` provisioning profile (override with `STORE_PROFILE`), and exports `.build/app-store/Open MIDI Router.pkg` signed with the `3rd Party Mac Developer Installer` identity. Both identities and the profile must be installed locally.

The App Store workflow runs when a GitHub release is published, except prereleases, or when it is started manually from a tag. It runs only from the tag `v<MARKETING_VERSION>` and has two jobs on separate runners. The `build` job builds with `make app-store` using `<run number>.<run attempt>` as the build number and stores the package as a workflow artifact kept for seven days. The `upload` job starts after it, does not check out the repository, downloads the package and uploads it to App Store Connect. Approve the `upload` job within seven days of the `build` job storing the package; once the artifact expires, the download fails and the release needs a full re-run. Submitting the build for review stays in App Store Connect.

The upload runs on its own runner so that a process left behind by build tools or package dependencies is not running on the machine where the App Store Connect API key is written to disk.

Build numbers come from the workflow run counter, and App Store Connect rejects a build number that is not higher than the last one uploaded. Upload builds only through the workflow; a manual upload with a higher `BUILD_NUMBER` blocks later workflow uploads until the run counter passes it. Re-running only the `upload` job sends the same build number again, so once App Store Connect has accepted that build, a new upload needs a full re-run of the workflow.

Both jobs run in the `app-store` environment, which requires the repository owner to approve each job and accepts only `v*` tags, so every release needs two approvals: one before the build and one before the upload. The secrets are environment secrets, so a workflow on another branch cannot read them. Each job receives only its own secrets:

| Secret | Job | Content |
| --- | --- | --- |
| `MAS_APP_CERT_P12` | `build` | Base64 of the `Apple Distribution` certificate and private key (`.p12`) |
| `MAS_INSTALLER_CERT_P12` | `build` | Base64 of the `3rd Party Mac Developer Installer` certificate and private key (`.p12`) |
| `MAS_CERT_PASSWORD` | `build` | Password of both `.p12` files |
| `MAS_PROVISIONING_PROFILE` | `build` | Base64 of the `MIDI Router Mac App Store` provisioning profile |
| `ASC_KEY_ID` | `upload` | App Store Connect API key ID (App Manager role) |
| `ASC_ISSUER_ID` | `upload` | App Store Connect API issuer ID |
| `ASC_KEY_P8` | `upload` | App Store Connect API private key (`.p8` text) |

Certificates and the profile expire after one year and must be renewed together with these secrets.

## Verify changes

| Command | Coverage |
| --- | --- |
| `make check` | Strict Swift formatting and all package tests |
| `make lint` | Strict Swift formatting only |
| `make format` | Apply Swift formatting |
| `make test` | Routing, persistence, CoreMIDI integration, application state and hidden-window rendering tests |
| `make race-check` | Package tests under Thread Sanitizer |
| `make ui-smoke` | Accessible controls and appearance captures without synthetic drag or keyboard events |
| `make ui-test` | Full XCTest UI suite, including pointer and keyboard delivery |
| `make run` | Launch the development application |

CoreMIDI tests create private virtual endpoints and supply an explicit endpoint inventory. They do not subscribe or route test traffic to physical devices. Hidden-window rendering tests check layout without activating the app; they do not establish native input delivery or VoiceOver behavior.

UI tests use isolated session files and Demo Mode. Session isolation does not isolate the desktop: XCTest launches windows in the logged-in GUI session. Use a dedicated macOS session when other applications must remain untouched. Native interaction tests use XCTest and assert the resulting UI state. UI targets disable parallel test workers because they share a desktop. Shortcut checks temporarily select an ASCII-capable input source and restore the previous source after each command. macOS must authorize UI automation; input failures fail the tests rather than silently skipping them.

The UI-test runner disables hardened runtime because an ad-hoc runner cannot load its test bundle with library validation. This exception does not apply to the application target.

## Dependencies

Routing uses Apple frameworks. Presentation uses the shared [ASCIIUI](https://github.com/lexfrei/ascii-ui) Swift package. Package versions are recorded in `Package.swift` and `Package.resolved` for the Swift package, and in `MIDIRouter.xcodeproj` with its `project.xcworkspace/xcshareddata/swiftpm/Package.resolved` for the application.

See [protocol support](protocol-support.md) for the routing contract and remaining verification limits.
