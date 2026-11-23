# Delay Due iOS handoff

| Screen | iOS files | Work |
| --- | --- | --- |
| S02 Setup | S02Setup.swift | Keep the saved Canada rule pack and CAD setting. |
| S03 Cases | S03Home.swift | Show the saved cases, current state and days left to claim. Keep draft values blank. |
| S04 Case | S04Case.swift, Nav.swift, SheetHost.swift | Add the case and its Flight, Airline's words and Verdict sheets. Show each block's saved status. |
| S05 Flight | S05Flight.swift, Records.swift, AppModel+Workspace.swift | Save the flight and arrival offsets. Allow an empty actual arrival for a cancellation. Keep the booking reference and passenger names on this device. Mark editable fields read from a paste. |
| S06 Airline's words | S06Words.swift, AppModel+AI.swift, PersonalScan.swift | Accept typing or a paste and save only after confirmation. Remove personal lines before reading the reason. Check the exact quote and retry a refused answer once. |
| S07 Verdict | S07Verdict.swift, AppModel+Jobs.swift, S21WhatGoesUp.swift | Use the rule pack for compensation and claim dates. Preview the cleaned text before sending a second read. Queue it when offline or limited. Keep the first answer and ask for a choice when the answers differ. |

Reuse the reason prompt and answer schema. Connect the case writes to AppModel+Sync.swift with booking details held by LocalStore.swift. Use shared fixtures to check the amount, dates and reason choices.

Check the 6 h 20 min case for $700 and a claim date. Check the preview and the sent text for personal details. Check that a rate limit keeps the first answer and that draft values stay hidden.
