# iOS screen handoff

| Screen | Swift file | Behaviour to match |
| --- | --- | --- |
| S04 Case | `S04Case.swift` | Show the evidence count and the current reminder state. |
| S08 Evidence | `S08Evidence.swift` | List dated notes and photos. Keep the photo on this device. Show “Photo kept on the other device” when the note arrived through sync. |
| S10 Reminders | `S10Reminders.swift` | Show the claim deadline and the answer deadline. Start the receipt date at the sent date and allow edits. Move an answered case to Done. Share the calendar file. |
| S11 Rule pack | `S11Pack.swift` | Show all 12 rules with their exact quotes, sections, source links, read dates and pack version. Read a tariff file locally and preview the text before approving the cloud read. Queue it while offline. Count quotes that fail the exact text check. |
| S12 Tariff card | `S12Card.swift` | Show the topic, exact quote and page. Back returns to the rule pack. |
| S21 What goes up | `S21WhatGoesUp.swift` | Preview the exact tariff request and ask before each send. Offer Send when online while offline. |

Add the Rule pack entry to `S19More.swift` and the new destinations to `Nav.swift`. Use the existing case, event and card records, calendar logic and cloud consent.
