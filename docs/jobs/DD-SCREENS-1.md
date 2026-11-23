# Job DD-SCREENS-1: the Boarding pass look, Setup, Cases and the Case page frame (web and Android)

Worktree: `C:\Users\adria\projects\delay-due-screens1` (branch `dd-screens-1`, from main cc6a9b5).

Read first: the spec `C:\Users\adria\projects\shipatonv2-fb-lead\docs\contest-plans-2026-11-16\firebase-buildhybridai-2026\SPEC-DELAY-DUE.md`
(sections 3, 4, 11 and 14), and the shared rules `...\WORK-PLAN-NEW-APPS.md` Part 1. For how a finished app of this kit
does the same things, read Count My Hours: `C:\Users\adria\projects\count-my-hours` (web `web/src/screens`, Android
`android/app/src/main/java/com/midknightltd/countmyhours/ui`, its `shared/tables/theme.json`, its e2e and layout
tests). Read the record shape in `shared/schemas/case.schema.json` and `shared/tables/collections.domain.json`
(another team owns those, `firebase/`, `configs/` and `tools/rules-test`: read, never edit; list any missing field).
A parallel job (DD-LOGIC) writes `shared/rules/`, `shared/logic/` delay, amount, dates, quote, compare, letter and ics
and the Android `logic/` ports: do not create or edit those files. This job shows no amounts or dates yet.

## What to build

1. Look: `shared/tables/theme.json` gets the three palettes from spec section 11, "Boarding pass" as the default
   (cool white #F4F7FB, ink blue #0A2A66, signal orange #F26B21, ok green #1E8E5A), "Departure board" and "Sky".
   Fill every role the kit theme needs; the theme tool must pass (3:1 on controls and series, 4.5:1 on text). Numbers
   in a mono face. If a spec colour fails a contrast rule, keep its look and shift it the least that passes, and list
   each change.
2. S02 Setup (web and Android): pick the rule pack (one row: Canada, "Air Passenger Protection Regulations") and the
   money (CAD); Start saves the workspace once (the shell's setup guard stays).
3. S03 Cases (home, replaces the placeholder home): "New delay" button; a row per case with flight number, date and
   state; filter Open (draft, verdict, sent) or Done (answered); empty state with one line and a picture made of
   shapes from the theme (no stock art). Days left to claim is left out until DD-LOGIC lands (a slot in the row the
   next job fills).
4. S04 Case: one scroll with 6 blocks in this order: Flight, Airline's words, Verdict, Evidence, Letter, Reminders.
   Each block shows its title, a one line state ("Not filled yet") and opens its sheet route; the sheets are empty
   placeholders this job (later jobs fill them). Web shows S03 and S04 side by side from 900 px wide.
5. Data: create, list and open cases through the kit's app collection API (the workspace path the firebase plan
   names), with the device only fields kept out of every write (the kit's device_only table).
6. Words: new screen keys go in `shared/tables/strings.domain.en.json` (keep the 6 tour keys as they are). Plain
   short words, no dashes, no airline names.
7. iOS: do not edit; list each screen and file in `docs/jobs/DD-SCREENS-1-IOS.md`.

## Red first

- web unit and e2e: setup once then Cases empty state; New delay makes a case and opens S04 with the 6 blocks in order;
  the filter moves an answered case to Done; side by side at 900 px; layout and a11y gates over the new routes
  (add them to `layout.routes.json`).
- Android unit (Compose): the same three journeys; the theme contrast test for each palette.
- A sync payload test: a case write holds no device only field.
Show each failing first.

## Done check (from the worktree root)

Hold the build lock through the kit helper, never by hand:
`node C:/Users/adria/projects/hybrid-kit-vendor/tools/build_lock.mjs run --owner "aw-shell-hours DD-SCREENS-1" -- ./gradlew ...`
(run it from `android/`).

```bash
npm run test:shared && npm run typecheck && npm --prefix web test
npm --prefix web run build:e2e && npm --prefix web run e2e
node tools/gates/layout_gate.mjs && node tools/gates/a11y_gate.mjs
cd android && ./gradlew :app:testDebugUnitTest
cd .. && npm run gates
```

Copy `.env.local` is not needed for these checks; if a check needs it, say which. Report the layout fault count.

## Must not

Touch `ios/`, `firebase/`, `configs/`, `tools/rules-test`, `docs/receipts`, `shared/schemas/*.schema.json`,
`shared/tables/*.domain.json` other than `strings.domain.en.json`, `shared/rules/`, `shared/logic/` files DD-LOGIC
owns, any secret, or the kit repo. No airline names. Commit or push. Never delete a gradle.lock you did not write.
