<div align="center">

![Scriptpath, a free voice teleprompter app for iPhone](docs/assets/hero-banner.jpg)

**Scriptpath is a free, open-source teleprompter app for iPhone that scrolls your script by voice.** It listens while you read to the front camera, moves the text at your pace, waits when you ad-lib and records the video. Speech recognition runs on the iPhone with Apple's SpeechAnalyzer, offline. No subscription, no watermark, no account, no upload.

A voice-activated teleprompter for talking-head videos on Reels, TikTok, YouTube Shorts and YouTube, a script reader for speeches, pitches and presentations, and a free alternative to subscription teleprompters such as PromptSmart, BIGVU and Teleprompter.com.

[![Download on the App Store](https://img.shields.io/badge/App%20Store-Download-7c6cff?style=for-the-badge&logo=apple&logoColor=white)](https://apps.apple.com/app/id6847059951)

[Website](https://jutsustudio.com/scriptpath/) · [Quick start](#quick-start) · [Screenshots](#screenshots) · [Features](#what-it-does) · [FAQ](#faq) · [Build from source](#build-from-source)

[![License: MIT](https://img.shields.io/badge/License-MIT-4f46e5.svg)](LICENSE)
[![Platform](https://img.shields.io/badge/platform-iOS%2026%2B-000000?logo=apple&logoColor=white)](#at-a-glance)
[![Built with SwiftUI](https://img.shields.io/badge/built%20with-SwiftUI-F05138?logo=swift&logoColor=white)](https://developer.apple.com/xcode/swiftui/)
[![On device: SpeechAnalyzer](https://img.shields.io/badge/on%20device-SpeechAnalyzer-7c6cff)](https://developer.apple.com/documentation/speech/speechanalyzer)
[![PRs Welcome](https://img.shields.io/badge/PRs-welcome-brightgreen.svg)](#contributing)

</div>

---

## At a glance

| | |
|---|---|
| Platform | iPhone, iOS 26 or later |
| Website | [jutsustudio.com/scriptpath](https://jutsustudio.com/scriptpath/) |
| Price | Free. No subscription, no in-app purchases, no ads |
| Speech recognition | On device: Apple's [SpeechAnalyzer](https://developer.apple.com/documentation/speech/speechanalyzer) with SpeechTranscriber, or DictationTranscriber where SpeechTranscriber has no model |
| Voice languages | Every language the iPhone can recognize on device. Each script's language is detected from its text |
| App languages | 34 |
| Scrolling | Voice, Speed (fixed words per minute) or Manual |
| Recording | Front camera, 1080p or 4K, HEVC where available |
| Output | The take as a QuickTime movie in its original quality, and its subtitles as an SRT file |
| Network | None from the app. iOS downloads the speech model for a language once, from Apple |
| License | MIT |

## Screenshots

Real screens from the app, running on an iPhone simulator.

<table>
  <tr>
    <td align="center" width="25%"><img src="docs/assets/ui-01-onboarding.jpg" alt="Scriptpath onboarding: a teleprompter app for iPhone that scrolls your script as you speak" width="200"><br><sub><b>Onboarding.</b> A teleprompter that follows your voice.</sub></td>
    <td align="center" width="25%"><img src="docs/assets/ui-02-how-it-works.jpg" alt="Demo take: the script scrolls with the speaker's voice and stops when they go off-script" width="200"><br><sub><b>How it works.</b> The text waits when you go off-script.</sub></td>
    <td align="center" width="25%"><img src="docs/assets/ui-03-try-it.jpg" alt="Try the voice-following teleprompter with your own voice before recording" width="200"><br><sub><b>Try it.</b> Read aloud, stop, and the text waits.</sub></td>
    <td align="center" width="25%"><img src="docs/assets/ui-04-library.jpg" alt="Script library with takes, best take and reading time for each script" width="200"><br><sub><b>Scripts.</b> Kept on the phone, with their takes.</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/assets/ui-05-script.jpg" alt="Script editor with section headings and pause marks for a video script" width="200"><br><sub><b>Write.</b> Sections with #, pauses with ||.</sub></td>
    <td align="center"><img src="docs/assets/ui-06-recording.jpg" alt="Recording with the front camera while the script scrolls under the lens and follows the voice" width="200"><br><sub><b>Record.</b> The script sits right under the lens.</sub></td>
    <td align="center"><img src="docs/assets/ui-07-take.jpg" alt="Take review with a trim timeline, split, delete clip, star, share and save to Photos" width="200"><br><sub><b>Take.</b> Trim, split, star, save or share.</sub></td>
    <td align="center"><img src="docs/assets/ui-08-scrolling.jpg" alt="Scrolling modes: voice, fixed speed or manual" width="200"><br><sub><b>Scrolling.</b> Voice, Speed or Manual.</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/assets/ui-09-settings.jpg" alt="Teleprompter settings: scrolling, reading speed, voice languages, display and recording" width="200"><br><sub><b>Settings.</b> Scrolling, display, recording.</sub></td>
    <td align="center"><img src="docs/assets/ui-10-text-and-column.jpg" alt="Text size, column width, column height and backdrop for the prompter text" width="200"><br><sub><b>Text and column.</b> Size, width, height, backdrop.</sub></td>
    <td align="center"><img src="docs/assets/ui-11-voice-language.jpg" alt="Voice language for a script, detected automatically from its text" width="200"><br><sub><b>Voice language.</b> Detected from the script's text.</sub></td>
    <td align="center"><img src="docs/assets/ui-12-voice-languages.jpg" alt="On-device speech languages available to download on this iPhone" width="200"><br><sub><b>Voice languages.</b> Downloaded once, then offline.</sub></td>
  </tr>
</table>

## Why Scriptpath

Most teleprompter apps scroll at a fixed speed, so you either chase the text or wait for it, and many of them lock voice scrolling or clean exports behind a subscription. Scriptpath listens instead, and does it on the phone.

- **It follows you, not a timer.** The script moves at your pace. Ad-lib or skip a line and it holds your place, then catches up when you are back on script.
- **Eyes on the lens.** The text sits in a narrow column right under the front camera, so you look at the viewer while you read.
- **Your voice stays on your phone.** Speech is recognized by Apple's on-device models. There is no Scriptpath server, no account and no analytics.
- **Free, with no catch.** No watermark, no subscription, no trial, no "Pro" mode.
- **Takes are safe.** Every take is written as you record, so a crash or a phone call doesn't lose it.

## What it does

- **Follow** your voice word by word: the current word is highlighted and what you have read fades. Prefer a steady scroll? Switch to Speed (words per minute) or Manual at any time.
- **Write** a script, paste one or import a text file. Start a line with `#` for a section, type `||` for a pause, put `[notes]` in brackets so they are shown but never expected, and `*stress*` words with asterisks.
- **Record** with the front camera in 1080p or 4K, after an optional 3-second countdown.
- **Trim** each take: Trim Silence cuts the pause before your first word and after your last, and the timeline splits the take at the playhead and drops the parts you don't need.
- **Keep** the best: star a take, save it to Photos or share it in the original quality, with SRT subtitles from the words you said.
- **Adjust** text size, column width and height, the backdrop behind the text and mirrored text for a beam-splitter rig.

## Quick start

**1. Install** Scriptpath from the [App Store](https://apps.apple.com/app/id6847059951), or [build it from source](#build-from-source).

**2. Allow the microphone and speech recognition.** The first time you read in a language, iOS downloads its speech model once; after that it works in airplane mode.

**3. Open a script and tap Record.** Read to the lens. The text follows your voice; stop talking and it waits.

## Privacy

- No backend, no account, no analytics, no ads, no tracking. The [privacy manifest](Scriptpath/Resources/PrivacyInfo.xcprivacy) declares no collected data.
- The app makes no network requests. Speech models are downloaded and managed by iOS.
- Scripts and takes stay in the app's own storage until you save or share a take.
- Saving to Photos uses the add-only permission: Scriptpath can't read your library.
- Found a vulnerability? Report it privately as described in [SECURITY.md](SECURITY.md).

## FAQ

### What is Scriptpath?

Scriptpath is a free teleprompter app for iPhone that scrolls your script by voice and records you with the front camera. The text sits right under the lens, so you read your script and still look at the viewer. It is built for talking-head videos on Reels, TikTok, YouTube Shorts and YouTube, and for rehearsing a speech, a pitch or a presentation.

### Is there a free teleprompter app for iPhone with no watermark?

Yes. Scriptpath is free on the App Store with no watermark, no subscription, no trial, no in-app purchases and no ads. It is also open source under the MIT License.

### Is there a teleprompter app that follows your voice?

Yes. Scriptpath is a voice-activated teleprompter: it recognizes your speech word by word and scrolls the script to the word you are saying. Voice scrolling is free, not a paid feature.

### What happens if I go off-script or skip a line?

Scriptpath holds your place while you ad-lib and moves on when it hears the script again. Skip a sentence or say it in your own words, and the prompter catches up.

### Does the teleprompter work offline?

Yes. Once iOS has downloaded the speech model for your language, voice scrolling, recording and trimming all work in airplane mode.

### Is my voice or video uploaded anywhere?

No. Speech is recognized on the iPhone by Apple's on-device models, and scripts and takes stay in the app until you save or share them yourself. Scriptpath has no server and no account.

### Can I record video while reading the script?

Yes. Scriptpath records with the front camera in 1080p or 4K while the script scrolls under the lens. Each take is saved as you record, and you can trim it, star the best one and save it to Photos.

### Can I set a fixed scrolling speed instead?

Yes. Speed mode scrolls at a fixed rate in words per minute, and Manual mode scrolls only when you swipe. You can switch modes at any time.

### Does it have a mirror mode for a teleprompter rig?

Yes. Mirror Text flips the script for a beam-splitter glass teleprompter rig.

### Can I get subtitles for my video?

Yes. Share Subtitles exports an SRT file from the words you said, timed to your trimmed take, ready for CapCut, Premiere Pro, DaVinci Resolve or YouTube.

### Which languages does voice scrolling support?

Scriptpath follows every language Apple's on-device speech recognition supports on your iPhone, and detects each script's language from its text. Settings › Voice Languages lists them. The app itself is translated into 34 languages.

### Is Scriptpath a free alternative to PromptSmart or BIGVU?

Yes. Scriptpath scrolls by voice like PromptSmart's VoiceTrack and records video like BIGVU, without a subscription or a watermark. It does not have cloud sync, an iPad app or a web editor.

### Is the teleprompter open source?

Yes. The full Swift and SwiftUI source of Scriptpath is in this repository under the MIT License, and you can [build it yourself](#build-from-source).

### Which iPhones are supported?

Any iPhone on iOS 26 or later.

### Is there an iPad, Android or web version?

No. Scriptpath is iPhone only.

## Build from source

Requirements: macOS with Xcode 27 and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen
xcodegen generate
open Scriptpath.xcodeproj
```

Run the `Scriptpath` scheme on an iPhone simulator or, after choosing your team in Signing & Capabilities, on your iPhone. The simulator has no on-device speech models, so voice scrolling there is driven by a simulated reader. Tests:

```bash
xcodebuild test -project Scriptpath.xcodeproj -scheme Scriptpath \
  -destination 'platform=iOS Simulator,name=iPhone 17'
```

Debug launch arguments for screenshots are in [CONTRIBUTING.md](CONTRIBUTING.md#debug-launch-arguments).

## How it works

```
Packages/ScriptCore/            platform-free logic, tested with swift test
  ScriptText.swift              script markup: words, sections, pauses, notes, emphasis
  Normalizer.swift              script and recognized words as comparable keys, per locale
  Aligner.swift                 follows the reader through the script from recognized words
  PaceModel.swift               reading pace in words per minute and the look-ahead
  Script.swift                  Codable scripts, takes and kept clip ranges
  Subtitles.swift               SRT from a take's recognized words, timed to the cut
Scriptpath/
  Speech/                       SpeechAnalyzer session, microphone feed, language catalog, simulated voice
  Prompter/                     PrompterEngine (voice, speed, manual) and the scrolling text view
  Capture/                      camera and microphone session, crash-safe take writer, export and sharing
  Storage/                      scripts and takes on disk, text import
  Features/                     SwiftUI screens: onboarding, library, script, recording, takes, settings
  Resources/                    string catalogs for 34 languages, assets, privacy manifest
ScriptpathTests/                prompter engine
```

The microphone has one owner: while recording, the capture session sends audio both to the take writer and to the speech feed. Takes are written as fragmented QuickTime movies, so everything up to the last fragment survives a crash. The scrolling view highlights only the words that changed and scrolls on a display link with a critically damped spring, so SwiftUI re-renders only when the cursor moves.

## Contributing

Issues and PRs are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) for setup, tests and code rules, and keep the app's promises: on device, free with no catch, minimal copy.

## Credits

- Speech recognition by Apple's [Speech framework](https://developer.apple.com/documentation/speech) (SpeechAnalyzer), on device.
- The person in the onboarding demo and in the sample takes on the screenshots is AI-generated and fictional.

## License

[MIT](LICENSE) © Scriptpath contributors
