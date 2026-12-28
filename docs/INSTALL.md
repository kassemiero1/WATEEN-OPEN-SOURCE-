# Install Wateen

There are no ready-made downloads here yet: you build your own copy, which is free. Then it installs like any other app.

> Wateen isn't made by WHOOP and isn't a medical device. The iPhone app is used daily by one person. **The Android app is an early test** and has been tried on very few phones.

**You need:** a WHOOP 5.0 band, and either an iPhone on iOS 17 or later or an Android phone on Android 10 or later.

- [Android](#android)
- [iPhone, with a Mac](#iphone-with-a-mac)
- [iPhone, without a Mac](#iphone-without-a-mac)
- [Connect the band](#connect-the-band)
- [Update](#update)

## Android

Works from Windows, Mac or Linux.

1. Install [Android Studio](https://developer.android.com/studio).
2. On this repository's page, choose **Code > Download ZIP** and unpack it.
3. In Android Studio, choose **Open** and pick the `wateen-android` folder. Keep the folders next to it: the app takes its texts and fonts from `Wateen/Resources`. Wait until it finishes loading.
4. On the phone, open **Settings > About phone** and tap **Build number** seven times. Then turn on **USB debugging** in Developer options.
5. Connect the phone with a cable and accept the question on its screen.
6. Press **Run** (the green triangle). Wateen installs and opens.
7. Allow Bluetooth and notifications. Say yes when Wateen asks to keep running in the background.

Without Android Studio, with the Android SDK and Java 17 installed:

```bash
cd wateen-android
./gradlew :app:installDebug
```

**Keep using the same computer.** Android only installs an update over the old app when both were signed with the same key, and that key is made on your computer. If you must change computers, make a backup in Wateen first.

## iPhone, with a Mac

1. Install Xcode, [Homebrew](https://brew.sh) and XcodeGen (`brew install xcodegen`).
2. Download this repository, open Terminal in its folder and run `xcodegen generate`.
3. Open `Wateen.xcodeproj`. For the app and the widget, choose your own team under **Signing & Capabilities** and change the bundle identifier. Change the App Group too: it appears in both entitlements files and in `Shared/`.
4. Connect the iPhone, choose it at the top of the window and press **Run**.
5. On the iPhone, turn on **Settings > Privacy & Security > Developer Mode**. It restarts.
6. If it won't open, go to **Settings > General > VPN & Device Management**, tap your Apple ID, then **Trust**.

## iPhone, without a Mac

GitHub builds the file in your own copy of this repository, and a sideloading tool puts it on the phone.

1. Sign in to GitHub and press **Fork** on this repository.
2. In your fork, open **Actions**, allow workflows, choose **Build an iPhone file** and press **Run workflow**.
3. When it finishes, open the run and download `Wateen-unsigned-ipa`. Unzip it. There are three versions inside:
   - `Wateen-unsigned.ipa`: everything
   - `Wateen-unsigned-nohealth.ipa`: without Apple Health
   - `Wateen-unsigned-nohealth-nowidget.ipa`: also without widgets
4. On a Mac or Windows computer, install a sideloading tool such as [iLoader](https://github.com/nab138/iloader). On Windows it also needs iTunes.
5. Connect the iPhone, unlock it and tap **Trust**. Sign in to the tool with your Apple ID, import the first file, and use the next one down if it won't install.
6. On the iPhone, trust your Apple ID and turn on Developer Mode, as in steps 5 and 6 above.

These tools are other people's work. You sign in to them with your Apple ID, so use a separate one if you prefer.

**With a free Apple ID the app stops opening after 7 days.** Install the file again over the app to renew it. Your data stays.

## Connect the band

1. Open Wateen and follow the setup.
2. Put the band in pairing mode (blinking blue light) and keep it close to the phone.
3. **Still using the WHOOP app?** Keep **Benchmark mode** on. Wateen then only listens and shows your live heart rate, and WHOOP keeps every night.
4. **Not using WHOOP any more?** Turn **Benchmark mode** off. Wateen then downloads your nights from the band, and clears them from the band once they're saved.
5. If you have WHOOP history, import it. In the WHOOP app, go to **App settings > Data export**, and WHOOP emails you the file. Wateen tunes itself to it on your phone.

The band can only be paired with one phone at a time. Close the WHOOP app if pairing fails.

## Update

1. Make a backup in Wateen: **Settings > Backup and restore**. It's a plain file with your health data in it, so keep it somewhere private.
2. Get the newest code. In a fork, press **Sync fork** first.
3. Build again and install **over** the old app.

**Never delete Wateen to fix a problem.** Deleting it deletes your data.

## Nothing works?

Try demo mode in Settings: it fills the app with made-up data and needs no band. If that works, the problem is the connection. Open an issue with your phone, its system version and what you saw, **without health data, serial numbers or screenshots of real scores**.
