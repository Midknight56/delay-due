# Delay Due

Delay Due helps you check what you can claim after a flight delay and when to claim it. You can draft a letter and save your deadlines to a calendar.

Try the practice case in the [judge guide](docs/JUDGES.md).

## Judging criteria at a glance

Delay Due is a hybrid AI app for an air passenger whose flight in Canada arrived late, built with Firebase AI Logic.
Gemini Nano reads the airline's notice on the device in Chrome and on Android, Apple Foundation Models read it on
iPhone, and Gemini models in the cloud give a
second reading and write the claim letter after you say yes.

**Technological Implementation:** "How well is the project built, and how effectively does it use Firebase AI Logic hybrid inference as part of the solution?"
Every model call goes through Firebase AI Logic, and each of the 6 features has its own inference mode. Reading a notice
picture and reading a pasted booking run ONLY_ON_DEVICE: the booking and the passenger names never leave this device.
Reading the reason in the airline's words runs PREFER_ON_DEVICE. A second reader of the same words runs ONLY_IN_CLOUD, so
two models can agree or differ. Reading an airline tariff file runs ONLY_IN_CLOUD from a queue that waits for signal, and
the claim letter runs PREFER_IN_CLOUD. Its facts include the reason in plain words. A failed cloud draft gets one retry.
When it uses the short letter, the app says "The app wrote a short letter for you." The ledger counts each answer by where it ran, read from the SDK's own `inferenceSource`; an answer with no reported source counts in no column.
Plain code owns everything that counts: the delay in minutes across time zones, the amount, the claim date and the answer
date, all read from a rule pack that quotes the regulation word for word with its section and source link. A model only
sorts the airline's stated reason into one of the regulation's classes, and must quote the words it used. Before any send
the app takes out lines with personal details, shows the exact words that will leave this device, and holds a send that
still holds a saved booking code or name. App Check guards every cloud call, and only a signed in user (a guest counts)
can reach the model: a call with no App Check token got HTTP 401, a call with no signed in user got HTTP 401, and a guest
with a token got HTTP 200. Proof: 35 of 35 Firestore rules tests pass, and 26 of them fail against a rules file that
allows everything; 152 shared logic, 469 web, 557 Android app and 324 kit tests pass, and 200 browser tests pass with 0 failed, and on iPhone 179 unit and 27 UI tests.

**Design:** "Does the project deliver a complete, coherent product experience, not just a technical proof of concept?"
It is a whole app on web, Android and iPhone: a first run tour, setup with the Canadian rule pack, a list of open and done cases,
and for each case the flight, the airline's words, a verdict with its sections, evidence notes and photos, a claim letter
you can edit, copy, share or save as a PDF, and reminders for the claim date and the airline's answer date with a
calendar file. It also has the rule pack with every quoted section, a tariff reader, the on device model status, a preview
of exactly what will leave the device before any send, a ledger of which side answered, and Delete my data. The look is a
boarding pass: navy ink, an orange call to action, and monospace numbers for times and amounts. 23 screen views at 6
sizes, 138 in all, pass an automatic layout check, 46 pass an accessibility check with 0 faults, and 24 screens still
fit at 320 px with text at 200%.

**Potential Impact:** "Does the project make a credible, specific case for solving a real problem for a real audience, and does the solution address it based on what's demonstrated?"
It is for a passenger whose flight in Canada arrived late. The Air Passenger Protection Regulations set the amounts: for a
large airline, "$400, if the arrival of the passenger's flight at the destination that is indicated on the original
ticket is delayed by three hours or more, but less than six hours", $700 from six hours and $1,000 from nine hours
(section 19(1)(a)), and $125, $250 or $500 for a small airline (section 19(1)(b)). The passenger "must file a request for
compensation with the carrier before the first anniversary of the day on which the flight delay or flight cancellation
occurred" (section 19(3)), and the airline must answer "within 30 days after the day on which it receives the request"
(section 19(4)). The amount depends on the stated reason, the length of the delay and the size of the airline, and the
notice is often read at a gate with poor signal. In the walk a judge can follow, a notice that says "Crew scheduling
error" on a flight 6 h 20 min late gives "Under section 19 this pays $700." and "Claim by Nov 22, 2027", with no signal.
Passengers need this help now. The Canadian Transportation Agency says "the backlog has now reached over 95,000
complaints", with 44,071 new complaints in 2025 to 2026 ([CTA](https://otc-cta.gc.ca/eng/transition-book-chair-2026/air-passenger-protection), 25 September 2026). The stated reason decides the
amount, and the Agency has said "The threshold for establishing that a crew shortage is not within the airline's control
is high" ([CTA decision](https://otc-cta.gc.ca/eng/content/canadian-transportation-agency-has-issued-a-decision-which-clarifies-when-crew-shortages-may), 12 July 2022).
We ran it on the wording the Agency itself gives as a disruption within the airline's control, "Staff and flight crew
scheduling and availability" ([CTA guide](https://otc-cta.gc.ca/eng/publication/types-and-categories-flight-disruption-a-guide)). On the guide's practice flight, 6 h 20 min late, the app read it on
this device as "within the airline's control" and showed "Under section 19 this pays $700."

**Quality of the Idea:** "Is this a creative, non-obvious use of Firebase AI Logic, and does the team show genuine understanding of the problem space?"
The model reads words, and the law does the math. The on device model reads the airline's notice and sorts its stated
reason into the regulation's own classes (within the airline's control, required for safety, outside its control), with
the quote it used. The rules then count the delay at the destination on the original ticket, across time zones, and the
claim date from section 19(3). A second reader in the cloud is asked only when you say yes, and the two can disagree in
front of you, so the passenger picks. The booking code and the names stay on this device and are added to the letter
there.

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
