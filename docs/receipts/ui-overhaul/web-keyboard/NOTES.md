# Keyboard open, web (25 Nov 2026)

320 x 568, text at 200%, 260 px keyboard (308 px of screen left), headless browser, not a real phone.
Test: `web/tests/e2e/keyboard-320.spec.ts`.

| Form | Text fields | Each field with focus | Main button |
| --- | --- | --- | --- |
| Flight | 7 | whole, nothing on it | Save flight reached by scrolling |
| Airline's words | 1 | whole, nothing on it | Confirm and read reached by scrolling |
| Evidence | 1 | whole, nothing on it | Add note reached by scrolling |
| Workspace details | 1 or more | whole, nothing on it | Save reached by scrolling |

No change to the app. Not tested, as none opens the keyboard: Setup (drop-down lists), Reminders (date pickers),
Rule pack (a file picker).

Control: with a 160 px bar planted over the bottom of each sheet, the test fails on every Flight field
("Flight number" 232 to 308 of 308, covered by the bar). So the test sees a cover when there is one.
