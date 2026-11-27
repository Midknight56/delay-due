# Delay Due

Delay Due helps you check what you can claim after a flight delay and when to claim it. You can draft a letter and save your deadlines to a calendar.

Try the practice case in the [judge guide](docs/JUDGES.md).

## Build it

Clone this repository from its source page and open a terminal in the checkout. The web and Android kit source is already included.

```sh
npm ci
npm --prefix web ci
```

For the web build, copy `.env.example` to `.env.local` in the app root and fill in your Firebase project and App Check settings.

```sh
npm --prefix web run build
```

For Android, install JDK 17 and the Android SDK for API 37. Set `ANDROID_HOME` to the SDK location or set `sdk.dir` in `android/local.properties`.
Put your Firebase Android settings file at `configs/delay-due/google-services.json` in the app checkout (copy `google-services.example.json` from that folder and fill it from your Firebase project). Without it, an Android build stops with one line naming that folder.
To use a different directory, pass `-Pdelaydue.configs=<absolute-directory>` to Gradle.
Keep these local settings files out of Git.

```sh
cd android
sh ./gradlew :app:assembleDebug
```

In PowerShell, run `.\gradlew.bat :app:assembleDebug` from the `android` folder.

Run `npm run test:shared`, `npm run typecheck`, and `npm run test:rules` from the app root to check the shared code and access rules.
The access tests use the Firestore emulator and need Java 21 or newer.

### iPhone

You need a Mac with Xcode (built and tested with Xcode 27.2) and XcodeGen (`brew install xcodegen`). The Xcode
project is not in the repo. XcodeGen makes it from `ios/project.yml`. The app needs iOS 26.0 or newer.

Firebase config: the real `GoogleService-Info.plist` is never in the repo. Copy the example, then fill it from your
own Firebase project (Project settings, Your apps, an iOS app with the bundle id `com.midknightltd.delaydue`):

```sh
cp ios/Config/GoogleService-Info.example.plist ios/Config/GoogleService-Info.plist
```

A build step copies that file into the built app. Without it the app still builds and opens, but Firebase does not
start, so no model answers and the app shows that no model is ready.

Make the project, then run the tests on a simulator:

```sh
cd ios
xcodegen
xcodebuild test -project DelayDue.xcodeproj -scheme DelayDue -destination 'platform=iOS Simulator,name=iPhone 17'
```

To run it, open `ios/DelayDue.xcodeproj` in Xcode, pick the `DelayDue` scheme and an iPhone simulator, and press Run. The
on device model is Apple Foundation Models, so on device answers need a device with Apple Intelligence turned on.

## An app's own shared files

Put app text in `shared/tables/strings.domain.en.json`, app events in
`shared/tables/events.domain.json`, and app workspace fields in
`shared/schemas/workspace_fields.schema.json`.
The shell reads these files along with its own. A text key, event name, or
workspace field name can appear only once across the shell and app files.

## Personal scan

Delay Due removes lines that may contain personal details before reading a flight notice.
On web and Android, the send check also reads `shared/tables/personal_codes.json`.
It checks for six character booking codes without regard to letter case.
An exception applies only when it matches the whole code, as with flight numbers such as `AC1234`.
The web build and Android app start require this file.

### Chart colours

In `shared/tables/theme.json`, add `series` next to the colour roles for a palette under `palettes`.

```json
"series": {
  "light": ["#006152", "#8B3472"]
}
```

Each list has 2 to 8 distinct `#RRGGBB` colours in chart order. Each colour must
have at least 3:1 contrast against the palette's `surface` in the mode where it
is used. Draw the chart on that surface. The tool checks every palette.

Add a `series.dark` list to set dark mode chart colours. When it is absent, dark
mode uses `series.light`, which must then pass on both surfaces. When the
palette has only light roles, both modes use the light surface.

When `series` is absent, each mode takes `accent`, `main`, `text`, and
`second_text` in that order. This starts with the palette's brand colours and
adds its strong foreground colours. `error` is left out, because a slice is not
an error. The shell skips repeats and colours below 3:1. If only one remains, it
adds a second shade: `text` mixed 40% towards `surface` (less if 40% falls under
3:1), so the two slices can be told apart.

- Web charts use `var(--series-1)` through `var(--series-N)`. Read
  `themeValue('--series-count')` for the active list length.
- Android charts call `AppTheme.seriesColors()` inside a composable to get the
  active list in chart order.
