# Delay Due iOS handoff

| Screen | iOS file | Work |
| --- | --- | --- |
| S02 Setup | `ios/DelayDue/Screens/S02Setup.swift` | Show Canada, Air Passenger Protection Regulations and CAD. Start saves one workspace named Delay Due. Keep the existing setup guard. |
| S03 Cases | `ios/DelayDue/Screens/S03Home.swift` | Show New delay, Open and Done, and a row with flight, date and state. Draw the empty ticket and clock with theme colors. Keep a place for days left to claim. |
| S04 Case | New `ios/DelayDue/Screens/S04Case.swift` | Show six blocks in order. Each says Not filled yet and opens its sheet. |
| S05 Flight | New `ios/DelayDue/Screens/S05Flight.swift` | Open an empty sheet titled Flight. |
| S06 Airline's words | New `ios/DelayDue/Screens/S06Words.swift` | Open an empty sheet titled Airline's words. |
| S07 Verdict | New `ios/DelayDue/Screens/S07Verdict.swift` | Open an empty sheet titled Verdict. |
| S08 Evidence | New `ios/DelayDue/Screens/S08Evidence.swift` | Open an empty sheet titled Evidence. |
| S09 Letter | New `ios/DelayDue/Screens/S09Letter.swift` | Open an empty sheet titled Letter. |
| S10 Reminders | New `ios/DelayDue/Screens/S10Reminders.swift` | Open an empty sheet titled Reminders. |

Wire the routes in `ios/DelayDue/DelayDueApp.swift` and `ios/DelayDue/UI/Nav.swift`. Share the empty sheet frame through `ios/DelayDue/Screens/SheetHost.swift`. Read the screen words from `shared/tables/strings.domain.en.json`. Use `ios/DelayDue/UI/Theme.swift` with `shared/tables/theme.json` and the existing mono face for flight numbers and dates.

Use `ios/DelayDue/Data/AppModel+Workspace.swift` for the first save. Add case storage through `ios/DelayDue/Data/LocalStore.swift` and `ios/DelayDue/Data/AppModel+Sync.swift`. Match `users/{uid}/workspaces/{wsId}/cases/{caseId}`. Use the kit's time ordered case IDs. Strip the fields in `shared/tables/device_only.json` from each outgoing write. Start drafts with `shared/tables/case_defaults.json`.

The workspace rules have no `pack` or `currency` field. Canada and CAD are fixed in Setup, and each case stores its pack. The case rules require `flight_no`, `incident_date`, `sched_arrival` and `actual_arrival` even for a blank draft. Use the blank values from the defaults table. Show pending labels for blank flight numbers and dates. Check the values before any later calculation.

Extend `ios/DelayDueTests/SetupOnceTests.swift`, `ios/DelayDueTests/ContrastTests.swift` and `ios/DelayDueUITests/ScreenTests.swift`. Check setup, case creation, all six sheets, the Open and Done filter, and the case data sent to sync.
