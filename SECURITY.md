# Security

## Reporting a vulnerability

Please report security problems privately through GitHub's
[private vulnerability reporting](../../security/advisories/new), not in a public issue.
Include the iOS version, the app version and steps to reproduce. You should hear back within a week.

## What the app touches

- **Network.** The app makes no network requests. There is no backend, account, analytics or
  ad SDK. Speech models are downloaded and managed by iOS, from Apple.
- **Microphone and speech.** Audio is recognized on device with Apple's SpeechAnalyzer and is
  never uploaded. While recording, the same audio goes into the take.
- **Camera and takes.** Takes are recorded into the app's own container. They go to Photos only
  when you tap Save, through the add-only Photos permission, or to another app when you share.
- **Storage.** Scripts and takes live in Application Support, inside the app's container.
