# DelayLogic for iOS

Put the Swift package at `ios/DelayLogic`. Use the shared rule pack and test cases directly so the same data drives each platform.

| Swift file | Function or job | TypeScript reference |
| --- | --- | --- |
| `Package.swift` | Export the `DelayLogic` library and add a `DelayLogicTests` target. | |
| `Sources/DelayLogic/ApprRules.swift` | Load `rules/ca-appr.json` from the app's shared resources. Look up each row by id and decode its value. | [appr.ts](../../shared/logic/appr.ts) |
| `Sources/DelayLogic/CalendarDay.swift` | Parse and format valid `YYYY-MM-DD` dates in the Gregorian calendar. | [calendarDay.ts](../../shared/logic/calendarDay.ts) |
| `Sources/DelayLogic/Delay.swift` | `delayMinutes(sched:actual:)` returns signed whole minutes, rounded down, or nil for invalid input. Use the arrival on the original ticket and the actual arrival on the replacement booking for cancellations. | [delay.ts](../../shared/logic/delay.ts) |
| `Sources/DelayLogic/Amount.swift` | `amountFor(_:)` returns amounts in CAD, the section, and the reason. For an unsure carrier size, return the large amount first. When a refunded booking has no actual arrival, pass nil for minutes. | [amount.ts](../../shared/logic/amount.ts) |
| `Sources/DelayLogic/Dates.swift` | `claimBy(_:)` returns a date and `leapDayAdjusted`. Use a 28 February anniversary for a 29 February incident, then subtract one day. `answerDue(_:)` takes the date the carrier received the claim. | [dates.ts](../../shared/logic/dates.ts) |
| `Sources/DelayLogic/Quote.swift` | `checkRead(_:noticeText:)` checks the reason class against the shared enum. Collapse Unicode whitespace to a single space, trim outer spaces, and treat curly and straight quotes alike. Keep case and other punctuation. | [quote.ts](../../shared/logic/quote.ts) |
| `Sources/DelayLogic/Compare.swift` | `compareReads(device:cloud:)` preserves the reads and returns `agree`, `differ`, or `pending`. Only `differ` needs a choice. | [compare.ts](../../shared/logic/compare.ts) |
| `Sources/DelayLogic/Letter.swift` | `fillLetter(_:slots:)` strips draft amounts and section references before filling slots. Block export for missing or unknown slots. Expose `builtInLetter` for use without signal. | [letter.ts](../../shared/logic/letter.ts) |
| `Sources/DelayLogic/Ics.swift` | `remindersIcs(caseId:claimBy:answerDue:generatedAt:)` writes calendar events that last all day. Use CRLF line endings and an event ID based on the case ID and reminder kind. Omit the answer event if the receipt date is unknown. | [ics.ts](../../shared/logic/ics.ts) |
| `Tests/DelayLogicTests/DelayDueFixtureTests.swift` | Replay each named case. Merge `amountDefaults` with each amount input before calling the function. | [delay_due.test.ts](../../shared/logic/delay_due.test.ts) |

## Shared files

- [Canada rule pack](../../shared/rules/ca-appr.json). Use the rule values for amounts, deadlines, and the notice timing condition. For each prompt example list, join the entries' `text` values with a semicolon and space. Keep the source labels available for the rule pack screen.
- [Case schema](../../shared/schemas/case.schema.json) and [domain enums](../../shared/schemas/domain_enums.json). The current case schema requires an actual arrival date and time. A refunded case without a replacement booking needs support for a missing actual arrival.
- [Reason prompt for both readers](../../shared/prompts/f1b_reason.txt) and [reason answer schema](../../shared/schemas/ai/f1b_reason.schema.json).
- [Letter prompt](../../shared/prompts/f6_letter.txt) and [letter answer schema](../../shared/schemas/ai/f6_letter.schema.json). Supply names and booking references on the device when filling the letter slots.
- [Golden cases](../../shared/fixtures/logic/delay_due.json). Read this file from the checkout or shared test resources.

On the Mac, add the package to `ios/project.yml` and pass the existing shared folder URL to the package. The app already bundles the folder. The app tests get its URL through `Rig.sharedURL` in `ios/DelayDueTests/TestSupport.swift`.
