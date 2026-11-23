# Job DD-LOGIC: the rule pack and the plain code logic, shared with golden cases, replayed on Android

Worktree: `C:\Users\adria\projects\delay-due-logic` (branch `dd-logic`, from main cc6a9b5).

Read first, in full:
- The spec: `C:\Users\adria\projects\shipatonv2-fb-lead\docs\contest-plans-2026-11-16\firebase-buildhybridai-2026\SPEC-DELAY-DUE.md`
  (sections 4, 5, 6, 9 and 14 matter here).
- The official text check: `C:\Users\adria\projects\shipatonv2-fb-lead\docs\contest-plans-2026-11-16\firebase-buildhybridai-2026\build\lanes\DELAY-DUE-RULES-CHECK.md`
  (13 rows with the exact words, section numbers, the source URL and the read date).
- The record shape: `shared/schemas/case.schema.json` and `shared/schemas/domain_enums.json` (another team owns
  these and `firebase/`, `configs/`, `tools/rules-test`, `shared/tables/*.domain.json`: read them, do not edit them;
  if a field you need is missing, list it in your final message).

## What to build

1. `shared/rules/ca-appr.json`: the pack. One row per rule from the check file (rows 1 to 12): an id, the value, the
   section number, the exact quote, the source URL and the read date (22 Nov 2026). Also the pack name, version, the
   3 class definitions and the example lists the F1b prompt reads (`{pack.control_examples}` and the others; take
   them from the regulation's own words where it gives them, else plain examples, and mark which). Row 13 (denied
   boarding) is not in this pack.
2. `shared/logic/` in TypeScript, plain code only, no model:
   - `delay.ts`: `delayMinutes(sched, actual)` from date times with offsets; cancellation: new booking arrival minus
     the original ticket's arrival.
   - `amount.ts`: `amountFor({ minutes, carrierSize, toldDaysBefore, chosenClass, choseRefund, incidentType })`
     returns `{ amounts: number[] (one, or two for unsure size), section, reason }`; under 180 minutes or negative:
     no amount and the reason "No amount under section 19"; only class `control`; told `over_14` pays nothing; told
     `unsure` returns the amount with the condition line; refund instead of rebooking pays 19(2); cancellations per
     12(3)(d). Every number comes from the pack file, none written in the code.
   - `dates.ts`: `claimBy(incidentDate)` = incident date + 1 year - 1 day, with 29 Feb read as 28 Feb of the next
     year (and a flag so the screen can say so); `answerDue(receivedOn)` = received on + 30 days; plain calendar
     dates, no time zone drift.
   - `quote.ts`: `checkRead({ class, quote }, noticeText)`: the class is in the enum; the quote is found word for word
     in the notice (decide and write the normalising rule: spaces collapse, curly and straight quotes match, case
     stays); `not_stated` needs an empty quote; anything else is refused with a reason.
   - `compare.ts`: two reads (device, cloud) give `agree` (same class) or `differ` (both shown, a pick needed); a
     missing cloud read keeps the device read and says "Second reader not run yet".
   - `letter.ts`: fill `{{NAME}}`, `{{BOOKING}}`, `{{AMOUNT}}`, `{{SECTION}}` by code; strip any amount (`$` with
     digits) and any section number the model wrote outside the slots; report unfilled slots, and `canExport` is
     false while any is left; a short built in letter (plain template) for no signal.
   - `ics.ts`: a calendar file text for the claim by date and the answer due date (all day events, CRLF lines, a
     stable UID from the case id).
3. Golden cases in `shared/fixtures/logic/delay_due.json`, covering spec section 9 items 1, 2, 3, 6 and 7: the 6 tier
   boundaries (179, 180, 359, 360, 539, 540) x large and small; the eligibility matrix (4 classes x told over_14,
   14_or_less, unsure x refund yes or no); claim by for 29 Feb 2028 and 31 Dec; answer due across a month end and a
   year end, and received on later than sent on; the quote check (a quote not in the notice refused, a class outside
   the enum refused, not_stated with a quote refused, curly quotes matched); letter slots, stripped model amounts,
   unfilled slot blocks export; agree, differ, cloud missing.
4. TypeScript tests (`shared/logic/*.test.ts`, run by the repo's shared test command) read the golden file.
5. Android: `android/app/src/main/java/com/midknightltd/delaydue/logic/` Kotlin ports of the same functions, reading
   the pack from the shared assets the way other shared tables are read, and a unit test that replays the same golden
   file (the way CMH's `ShiftRules` test replays `shift_rules.json`: read
   `C:\Users\adria\projects\count-my-hours\android\app\src\test` for the pattern).
6. AI side files this team owns: `shared/prompts/f1b_reason.txt` (the exact text in spec section 5; F4 uses the same
   file) and `shared/prompts/f6_letter.txt`; answer schemas `shared/schemas/ai/f1b_reason.schema.json` ({class,
   quote}) and `shared/schemas/ai/f6_letter.schema.json` ({subject, body}). No screens and no router wiring in this job.
7. iOS: do not edit. List each function and file the iOS `DelayLogic` package needs in `docs/jobs/DD-LOGIC-IOS.md`.

## Red first

Write the golden file and the TypeScript and Kotlin tests first, show them failing (functions missing), then build.

## Done check (from the worktree root)

Hold the build lock through the kit helper, never by hand:
`node C:/Users/adria/projects/hybrid-kit-vendor/tools/build_lock.mjs run --owner "aw-shell-hours DD-LOGIC" -- ./gradlew ...`
(run it from `android/`). If the helper is missing there, write `aw-shell-hours DD-LOGIC` into
`C:\Users\adria\projects\gradle.lock` while it is free, and delete it only if it still holds that line.

```bash
npm run test:shared && npm run typecheck && npm --prefix web test
cd android && ./gradlew :app:testDebugUnitTest
cd .. && npm run gates
```

Every gate passes, or report the ones that fail and why (wiring for iOS is the Mac's).

## Must not

Touch `ios/`, `firebase/`, `configs/`, `tools/rules-test`, `docs/receipts`, `shared/schemas/*.schema.json` (the
record schemas), `shared/tables/*.domain.json`, any secret, or the kit repo. No airline names anywhere (spec row 34).
Commit or push. Never delete a gradle.lock you did not write.
