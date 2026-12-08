# Building Timi Clock

Builds use stable Xcode 27.2 and the iOS 27.2 SDK. The app, widget and tests
continue to target iOS 18.0 and later. SDK selection does not change the
minimum supported iOS version or the app's 1.2 marketing version.

The GitHub build/test and TestFlight workflows run on `xcode-27` and select
`/Applications/Xcode_27.2.app/Contents/Developer` before generating the project.
The shared preflight script checks the pinned Xcode version and requires
matching iOS 27 device and simulator SDKs. Tests select an available iPhone
running the same iOS version as the selected simulator SDK. TestFlight also
checks the archived app and widget SDK metadata before export and upload.

## Local Mac build

Install Xcode 27.2, its iOS SDK/simulator and XcodeGen. Then run:

```sh
export DEVELOPER_DIR="/Applications/Xcode_$(cat .xcode-version).app/Contents/Developer"
python3 scripts/verify-toolchain.py
xcodegen generate
xcodebuild -project UsefulTravelClock.xcodeproj -scheme UsefulTravelClock \
  -configuration Release -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO build
```

To advance the stable Xcode 27 release, update `.xcode-version` and the
`options.xcodeVersion` value in `project.yml` together. Confirm that the
`xcode-27` runner image includes that version and its simulator before upload.
Do not silently fall back to older SDKs or a beta Xcode.

## Migration verification (November 18, 2026)

Configuration and preflight failure paths were checked locally on Windows.
This machine cannot compile or run iOS software. An actual Xcode 27 build,
the XCTest suite, and an iPhone smoke test remain pending until a Mac build.
Before releasing, check saved Home and tab preferences after upgrading, currency entry and swapping,
time comparison, and saving translations. Check iOS 18 fallback styling as well as iOS 27 appearance.
The Deferred directory contains the retired feature sources and tests outside the Xcode targets.

No GitHub push, workflow dispatch, TestFlight upload or screenshot upload was
performed as part of this local migration.

References: [Apple Xcode requirements](https://developer.apple.com/xcode/system-requirements)
and [GitHub's Xcode 27 runner image](https://github.com/actions/runner-images/blob/main/images/macos/xcode-27-arm64-Readme.md).
