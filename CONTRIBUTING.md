# Contributing

Issues and pull requests are welcome. For anything larger than a small fix, open an issue
first so we can agree on the approach.

## Setup

Requirements: macOS with Xcode 27 (iOS 26+ SDK) and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen
xcodegen generate
open Scriptpath.xcodeproj
```

`Scriptpath.xcodeproj` is generated from `project.yml` and is not committed: change targets,
settings and packages in `project.yml`, then run `xcodegen generate` again.

To run on a device, set your own team in Xcode (Signing & Capabilities) or change
`DEVELOPMENT_TEAM` in `project.yml` locally. Voice scrolling needs a real iPhone: the simulator
has no on-device speech models, so there the prompter follows a simulated reader.

## Tests

```bash
xcodebuild test -project Scriptpath.xcodeproj -scheme Scriptpath \
  -destination 'platform=iOS Simulator,name=iPhone 17'
```

Any recent iPhone simulator works. The `ScriptCore` package also runs on macOS, which is the
quickest loop for the alignment logic:

```bash
swift test --package-path Packages/ScriptCore
```

The tests cover script markup, word normalization per language, following a reader through a
script (skips, ad-libs, repeats, numbers read as words), reading pace, take clip ranges, SRT
output and the prompter engine in each scrolling mode.

Lint before a PR; the rules live in `.swiftlint.yml`:

```bash
scripts/lint.sh
```

## Debug launch arguments

Debug builds only, used for screenshots; they have no UI. `-demo` loads a sample library instead
of your scripts, and the `SCREEN` environment variable opens a screen directly:

- `onboarding-1` … `onboarding-8`
- `library`, `script`, `script-language`, `record`, `take`
- `settings`, `settings-display`, `settings-languages`, `settings-app-language`, `settings-storage`

```bash
SIMCTL_CHILD_SCREEN=script xcrun simctl launch --terminate-running-process booted app.scriptpath -demo
```

Sample takes get a playable video when `take-1.mov`, `take-2.mov` … and matching `.jpg` thumbnails
are in the app's `Documents/demo-media` folder.

## Translations

UI strings live in `Scriptpath/Resources/Localizable.xcstrings` and permission prompts in
`InfoPlist.xcstrings`, in 34 languages. Add new strings in English through `String(localized:)`
or a `LocalizedStringKey`; fixes to a translation are welcome in the catalog directly.

## Principles

Keep the app's promises in every change:

- **On device.** No server of ours, no account, no analytics. Nothing leaves the phone unless
  the user saves or shares a take.
- **Free, no catch.** No watermark, no paywall, no trial.
- **Minimal copy.** Screens carry labels and actions, not marketing text.

## Pull requests

- One change per PR, with a short description of what and why.
- Run the tests, and attach before/after screenshots for UI changes.
- Comments in code explain what the code cannot say (an invariant, a workaround and its cause),
  not what changed.
