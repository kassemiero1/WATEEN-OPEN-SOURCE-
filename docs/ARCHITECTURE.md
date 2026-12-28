# Architecture

| Folder | What's in it |
|---|---|
| `Packages/WateenCore` | All calculations and decoding in plain Swift, with tests. No screens, no Bluetooth |
| `Wateen/Bluetooth` | Connecting, syncing, storing band records, working out scores (`BandInsights`) |
| `Wateen/Features` | One folder per part of the app, in SwiftUI |
| `Wateen/Services` | Settings, Keychain, Apple Health, notifications, backups, AI, Claude connector |
| `Wateen/DesignSystem` | Colours, type, spacing, shared pieces |
| `Wateen/Resources` | Texts (English and Arabic), fonts, artwork |
| `Shared`, `WateenWidget` | The widget and Live Activities, and what they share with the app |
| `wateen-android/shared` | The same calculations in Kotlin, with tests. No Android code in them |
| `wateen-android/app` | The Android app in Jetpack Compose. It takes texts, fonts and artwork from `Wateen/Resources` when it's built |
| `wateen-android/parity` | Runs the same made-up days through the Swift and Kotlin calculations and compares every number |
| `WateenUITests` | Opens every screen, takes pictures, and checks the Arabic |
| `connector` | The optional Cloudflare worker that lets Claude read your summary |
| `Tools` | The fake test band, and the scripts that draw the artwork |

## From the band to a score

1. `WhoopBLETransport` connects and receives frames. `WhoopFrame` and `WhoopPackets` decode them.
2. `BandStore` saves one-second records on the phone.
3. `Epoch.build` turns records into 30-second blocks: heart rate, beat-to-beat gaps, movement, steps, skin temperature.
4. `SleepAnalyzer` finds sleep and its stages. `MainSleep` decides what is the night and what is a nap.
5. `BandInsights` works out baselines, recovery, strain, sleep need and stress, and publishes them to the screens.
6. `WhoopTuning` holds the adjustable constants. Importing a WHOOP export tunes some of them to that person.

## Storage

On the iPhone: logs of food and drink use SwiftData; band data and most lists are files; small settings are in UserDefaults; keys are in the Keychain. `SavedList` protects lists: a file that can't be read is kept aside, never overwritten.

On Android everything is in the app's private files, and API keys are encrypted with a key from the Android Keystore.

## The project files

`project.yml` describes the Xcode project; XcodeGen generates it. The `.xcodeproj` isn't stored in git.

## Artwork

`Tools/badge-art`, `Tools/intro-art` and `Tools/band-art` hold the drawings as code. Each `render.js` writes the pictures with Node and Playwright.
