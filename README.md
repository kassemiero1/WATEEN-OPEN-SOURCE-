<p align="center"><img src="docs/images/icon.png" width="112" alt="Wateen icon"></p>

# Wateen · وتين

**An app for iPhone and Android that reads a WHOOP 5.0 band over Bluetooth and works out sleep, recovery, strain and stress on the phone itself.** English and Arabic. No account, no Wateen server.

> **Unofficial.** Wateen isn't made, endorsed or supported by WHOOP, Inc. "WHOOP" is their trademark, used here only to say which band the app works with.
>
> **Not a medical device.** Every score is an estimate for personal interest. Don't use Wateen to diagnose, treat or make decisions about your health.
>
> **Open source under the [Apache License 2.0](LICENSE).** That covers Wateen's own work, not third-party material or trademarks. The project hasn't had a legal review: see [COPYRIGHT.md](COPYRIGHT.md).

<p align="center">
<img src="docs/images/today.jpg" width="24%" alt="Home: sleep, recovery and strain rings, and the day's activities">
<img src="docs/images/strain.jpg" width="24%" alt="Strain: the day so far and today's target">
<img src="docs/images/health-light.jpg" width="24%" alt="Health in light mode: Wateen Age and Pace of Aging">
<img src="docs/images/today-light.jpg" width="24%" alt="Home in light mode">
</p>
<p align="center"><sub>Screens from the app, filled with made-up demo data.</sub></p>

**[Install it on Android or iPhone](docs/INSTALL.md)**

| | iPhone | Android |
|---|---|---|
| Needs | iOS 17 or later | Android 10 or later |
| Code | Swift, `Wateen/` | Kotlin, `wateen-android/` |
| State | Used every day by one person | **Early test**, tried on very few phones |

Both are kept at the same version, and a check compares their calculations on every change.

## What it does

| Area | What you get |
|---|---|
| Sleep | Sleep and nap detection, stages, efficiency, sleep need and debt, a planner and a wake-up alarm |
| Recovery | A 1-99 score from HRV, resting heart rate, breathing rate and sleep, against your own baseline |
| Strain | A 0-21 score from time in heart-rate zones, workout detection, optional GPS route |
| Stress | A 0-3 reading each minute from heart rate and HRV, with guided breathing |
| Health | Vitals against your usual range, trends, and "Wateen Age", an estimate from published studies |
| Food and drink | Meals, macros, barcode lookup, water, and how much caffeine is still in your body |
| Coach | An AI chat about your data, off until you add **your own** API key |
| Lab | Method scoreboard, patterns and personal experiments |
| Also | Journal, strength training, cycle tracking, lab results, Ramadan mode, Hijri dates, widgets, backups, achievements |

## How accurate is it?

Honestly: **nobody knows yet for people in general.** Wateen's numbers have been compared with WHOOP's on **one person over about three weeks**, and its default constants were tuned on that same small set. That's enough to catch big mistakes, not to claim accuracy. The average gaps, and what's still wrong, are in [docs/VALIDATION.md](docs/VALIDATION.md#where-it-stands). Hard training (heart-rate zones 4-5) was barely covered. WHOOP's numbers are themselves estimates, so matching them isn't the same as being right.

If you import your own WHOOP export, Wateen tunes strain, recovery and sleep need to you, on your phone.

The most useful help is careful paired data from about 5-10 volunteers. Please read [docs/VALIDATION.md](docs/VALIDATION.md) first: **never attach health data to an issue or pull request.**

## How it works

1. **The band sends its records** over Bluetooth, and they're saved on the phone (`Wateen/Bluetooth`; on Android `app/band`).
2. **The calculations run on the phone**: sleep, recovery, strain, stress and sleep need (`Packages/WateenCore` in Swift, `wateen-android/shared` in Kotlin, both with tests).
3. **The app shows the results**, in the main app and the widgets (`Wateen/Features`, `WateenWidget`).

- [Architecture](docs/ARCHITECTURE.md): the folders and how data moves
- [Algorithms](docs/ALGORITHMS.md): every formula, its source and its limits
- [Privacy](docs/PRIVACY.md): what is stored, and exactly what can leave the phone

## Build it

Step by step, for people new to this: [docs/INSTALL.md](docs/INSTALL.md). In short, for the iPhone app you need a Mac with Xcode, [XcodeGen](https://github.com/yonaskolb/XcodeGen) and an iPhone on iOS 17 or later.

```bash
brew install xcodegen
xcodegen generate
open Wateen.xcodeproj
```

Set your own team and bundle identifier in `project.yml` before running on a phone. `com.wateen.app` and `group.com.wateen.app` belong to the original app; change both (the group also appears in the entitlements and in `Shared/`).

No band? Turn on demo mode in Settings to fill the app with made-up data. `Tools/FakeBand` turns a Mac into a test band that shares a live heart rate.

For Android, open `wateen-android` in Android Studio, or:

```bash
cd wateen-android && ./gradlew :app:installDebug
```

Run the calculation tests:

```bash
swift test --package-path Packages/WateenCore        # iPhone
(cd wateen-android && ./gradlew :shared:jvmTest)      # Android
wateen-android/parity/run.sh                          # both, compared
```

There are no ready-made downloads here.

## Known issues

- Only the WHOOP 5.0 is supported, through an unofficial protocol. A firmware update could break it at any time.
- The band and WHOOP's own app may compete for the connection.
- Sleep stages are the least certain output, and quiet rest can be mistaken for a nap.
- Short walks can be logged as activities.
- Backups are plain, unencrypted zip files. Keep them somewhere private.
- **Android:** few of its Bluetooth, alarm and background features have been tried on real phones, and some texts still say "this iPhone".
- Large screens still use some fixed text sizes.
- **The interface follows the layout of WHOOP's app closely.** The artwork, icons and text here are Wateen's own, but the resemblance is a legal risk. See [COPYRIGHT.md](COPYRIGHT.md).

## Roadmap

1. Legal review
2. Validation with volunteers who opt in
3. A visual identity further from WHOOP's
4. Encrypted backups
5. Larger text sizes and VoiceOver or TalkBack on every screen
6. A neutral layer for other bands

## Help out

Good places to start: tests for edge cases (time zones, daylight saving, missing data), accessibility, Arabic wording, documentation, and design ideas that move away from WHOOP's look. Read [CONTRIBUTING.md](CONTRIBUTING.md) first. Security problems go through [SECURITY.md](SECURITY.md), not a public issue.

## Thanks

The public research into the band's Bluetooth messages by NOOP, whoop-rs and OpenStrap, and the [whoop-formulas](https://github.com/majcheradam/whoop-formulas) project. Details and licences are in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
