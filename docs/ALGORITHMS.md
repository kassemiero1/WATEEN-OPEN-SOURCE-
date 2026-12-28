# Algorithms

Every score is an estimate. WHOOP doesn't publish its formulas, so these aren't WHOOP's: they're built from published research and Wateen's own rules, with constants tuned on **one person's** paired data (about three weeks). Treat the defaults as a starting point.

| Score | In short | Based on |
|---|---|---|
| Heart-rate zones | Share of heart-rate reserve above resting. Zone 1 from 40 %, then 60, 70, 80, 90 % | Karvonen 1957; max heart rate from Tanaka 2001 unless known |
| HRV | RMSSD over 5-minute stretches of light and deep sleep, averaged on a log scale | Standard RMSSD; Plews 2013 for the log scale |
| Resting heart rate | The middle (median) heart rate while asleep | Wateen |
| Breathing rate | Counts the small rise and fall in beat gaps that breathing causes | Respiratory sinus arrhythmia |
| Sleep and wake | Movement, heart rate and the band's own state flags | Wateen |
| Sleep stages | Deep in the calmest, earliest stretches; REM in the livelier later ones | Direction from Trinder 2001, Herzig 2017 |
| Recovery | `100 / (1 + e^-(0.35 + 0.9 z))`, z from HRV, resting heart rate, breathing and sleep against your last 30 nights | Weights are Wateen's; approach from Kiviniemi 2007, Plews 2013 |
| Strain | Each minute at 31 % of heart-rate reserve or more counts `e^(4 (share − 0.5))`, measured from your usual resting heart rate. Score: `3.39 + 5.46 × ln(1 + 0.027 × load)`, up to 21. Very light days follow an assumed curve down to 0 | Banister TRIMP for the idea; constants tuned |
| Sleep score | S-curve of hours slept against need, plus regularity and efficiency. Regularity compares the 24 hours before waking with each of the 4 days before, minute by minute | Shape from whoop-formulas (MIT); Sleep Regularity Index, Phillips 2017 |
| Sleep need | Your baseline + strain (`12.4 × (strain / 10)^2.68` minutes) + debt − naps. Debt is 9/14 of last night's shortfall, or half after a very short night, at most 127 minutes | Tuned |
| Stress | `0.5 + (heart rate − resting) / 30 + (usual ln RMSSD − now)`, 0 to 3 | Direction from Kim 2018; scale tuned |
| Calories | Resting burn from Harris-Benedict. Active burn `1.72 × share^2.5` of the most your body can burn, from about 30 % of heart-rate reserve | Harris-Benedict 1918; ACSM norms; constants tuned |
| Workouts | 12+ minutes at half of reserve or more, with enough total effort | Wateen |
| VO₂ max | Nes 2011, with Uth's ratio once a near-maximum heart rate is seen | HUNT study; Uth |
| Wateen Age | Long-term risk from habits turned into years, over the last weeks, with a pace that shows which way it's moving | Large published studies; the conversion is a simplification |

The full detail, with sources, is in the comments of `Packages/WateenCore/Sources/WateenCore/Analytics` and `Healthspan`. The Android app has the same formulas in `wateen-android/shared`.

Logged strength training is shown separately and **doesn't change strain**.

## The scoreboard

`Bakeoff` runs several versions of each metric on the same nights and compares them with a WHOOP export you imported, on your phone. Methods written after other projects' code aren't included here, because of their licences.

## Known weak spots

- Sleep stages, especially REM against light
- Strain at very high effort, and in the first hours of a day
- Steps: they read about a quarter low against WHOOP, and the cause isn't known
- Naps: a long quiet rest can be counted as one
- Wateen Age: its total has come close to WHOOP's, but its parts differ a lot
- People with irregular heart rhythms, or taking medicines that change heart rate: beat-to-beat measures may be meaningless
- The first few nights, before there's a baseline
