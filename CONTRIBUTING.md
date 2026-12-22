# Contributing

Thank you. Three things first.

1. **The licence is Apache 2.0.** As its section 5 says, what you contribute is under the same licence unless you state otherwise. You keep your copyright, and there's no separate contributor agreement.
2. **Never post health data.** No exports, backups, raw band files, screenshots of real scores, serial numbers, keys or connector links. Use demo mode or made-up numbers.
3. **Only bring what you may share.** No WHOOP artwork, text, screenshots or decompiled code, and no code from projects with incompatible licences.

## Where help matters most

| Area | Examples |
|---|---|
| Tests | Time zones, daylight saving, gaps in the data, very short or long nights |
| Accessibility | Larger text, VoiceOver, contrast, Reduce Motion |
| Arabic | Natural Saudi wording and right-to-left layout ([style guide](docs/arabic-style.md)) |
| Design | Ideas that give Wateen its own look |
| Validation | Study design, statistics, privacy ([plan](docs/VALIDATION.md)) |
| Docs | Anything that confused you |

## Making a change

1. Open an issue before anything large, or anything touching calculations, saved data or privacy.
2. Keep each pull request to one subject.
3. Run `swift test --package-path Packages/WateenCore`, and build the app.
4. Add Arabic for every new piece of text in `Localizable.xcstrings`.

**Calculation changes** need the reason, a source (a paper or a clear derivation), a test, and results on data that wasn't used for tuning. "Closer on my nights" isn't enough by itself.

**Saved data** must keep opening in later versions. Never wipe or overwrite what couldn't be read.

**Privacy**: a change that sends anything new off the phone needs its own discussion first.

## How code reaches this repository

This is a cleaned copy, not a mirror. Changes made in the maintainer's personal repository come here only after: review → legal and IP check → tests → removal of personal data → approval. Useful changes made here can travel back the same way.
