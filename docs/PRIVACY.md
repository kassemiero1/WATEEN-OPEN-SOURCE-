# Privacy

Written from the code in this repository. If you find a difference, that's a bug: please report it.

## Kept on your phone

Band records, sleep, scores, food and drink logs, journal, lab results, cycle entries, workouts, routes and Coach chats are stored in the app on the phone. There's no Wateen account and no Wateen server, and the app contains no analytics or advertising code.

- API keys are in the iPhone's Keychain, on this device only. On Android they're encrypted with a key from the Android Keystore.
- On the iPhone, lab results and Coach chats use its strongest file protection: they can't be read while the phone is locked. Band data can be read after the first unlock, because syncing runs in the background.
- Band data is allowed into your iPhone's own iCloud or computer backup, if you have that on. On Android nothing goes into Google's backup or to a new phone by itself, so make backups in Wateen.

## What can leave the phone

| When | Where | What |
|---|---|---|
| You add an API key and use Coach, meal estimates or another AI feature | OpenAI, Anthropic, Google or OpenRouter, whichever you chose | Your question or photo, plus a summary of your recent data. For some features that includes health information |
| You scan or look up a barcode | Open Food Facts | The barcode |
| You use "Ask Claude about my data" | The app you share it to | A summary of 7 or 30 days |
| You set up the Claude connector | **Your own** Cloudflare account, then Claude when it asks | A summary of your last 90 days |
| You use the mic button | The phone's speech recognition, which may use Apple's servers, or on Android those of your speech app (often Google's) | What you said |
| You open an article or study | That website | A normal web visit |
| You allow Apple Health or Health Connect | That app on your phone | Water, caffeine and meals you log |
| You export or share something | Wherever you send it | That file or picture |

AI providers and other services handle what they receive under their own terms.

## Permissions

Bluetooth (the band), Apple Health or Health Connect, camera and photos (food), microphone and speech (dictation), location (only during a workout you start with route tracking on), notifications and alarms. The app is meant to work without the optional ones.

## Backups

A backup is a plain zip with your health data in it, and it isn't encrypted. Store it somewhere private.

## Sensitive people and places

Heart rate, sleep, cycle and lab data can reveal a great deal. Think before connecting them to an AI service, and don't use Wateen to monitor someone else without their free and informed agreement.
