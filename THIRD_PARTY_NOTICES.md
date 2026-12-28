# Third-party notices

The iPhone app has no third-party code packages. It uses Apple's frameworks and the material below. The Android app uses the libraries listed under Android.

## Fonts (included)

| Font | Copyright | Licence |
|---|---|---|
| Figtree | 2022 The Figtree Project Authors | SIL Open Font License 1.1 (`Wateen/Resources/Fonts/OFL-Figtree.txt`) |
| Barlow | 2017 The Barlow Project Authors | SIL Open Font License 1.1 (`Wateen/Resources/Fonts/OFL-Barlow.txt`) |
| El Messiri | 2015 The El Messiri Project Authors | SIL Open Font License 1.1 (`Wateen/Resources/Fonts/OFL-ElMessiri.txt`) |

## Android libraries (downloaded when it's built, except the Gradle wrapper)

| Library | Licence |
|---|---|
| AndroidX: Compose, Core, Activity, Camera, Health Connect | Apache 2.0 |
| Kotlin, kotlinx-datetime, kotlinx-serialization | Apache 2.0 |
| ZXing core (barcodes) | Apache 2.0 |
| Gradle wrapper (`wateen-android/gradle/wrapper`, included) | Apache 2.0 |
| Tests only: JUnit 4 | Eclipse Public License 1.0 |
| Tests only: Robolectric | MIT |
| Tests only: Roborazzi | Apache 2.0 |

## whoop-formulas (formula shape and numbers used)

The sleep score's S-curve in `WhoopTuning.swift` comes from https://github.com/majcheradam/whoop-formulas.

```
MIT License

Copyright (c) 2026 majcheradam

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## Studied, not included

| Project | Licence when checked (December 2026) | What was used |
|---|---|---|
| NOOP | PolyForm Noncommercial 1.0.0 | Facts about the band's Bluetooth messages, from its public notes |
| OpenStrap | AGPL-3.0 (analytics) | The same |
| whoop-rs | Check the project itself | The same |

Earlier private versions of Wateen compared its results against re-implementations of NOOP's and OpenStrap's methods. Those have been left out here. No file from these projects is knowingly included, but this hasn't been independently audited. If you work on those projects and see something that concerns you, please say so.

## Published research

The formulas cite their papers in the code and in [docs/ALGORITHMS.md](docs/ALGORITHMS.md). Articles linked in the app open on their publishers' own websites; their text isn't copied.

## Services

Food lookups use [Open Food Facts](https://world.openfoodfacts.org), whose database is under the Open Database License (ODbL).

## Trademarks

WHOOP is a trademark of WHOOP, Inc. Apple, iPhone and Apple Health are trademarks of Apple Inc. Android and Health Connect are trademarks of Google LLC. Claude, ChatGPT, Gemini and OpenRouter belong to their owners. None of them is connected with this project.
