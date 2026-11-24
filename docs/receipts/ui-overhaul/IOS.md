# Delay Due iPhone redesign

Each picture: the board frame, then the simulator in light, then dark (iPhone, iOS simulator).

| Screen | Picture |
| --- | --- |
| Cases, Open | ios-01-cases.png |
| Cases, Done | ios-01b-cases-done.png |
| Case | ios-02-case.png |
| Verdict | ios-03-verdict.png |
| Letter | ios-04-letter.png |

Launch flags (debug builds only): `-fresh -offline -seed -uiTest pictureCase`, then `-openCase 0`,
`-openSheet verdict` or `-openSheet letter -autoWrite`. The Done list: `-fresh -offline -seed -seedCases -filterDone`.

## What changed

- Fonts: Overpass and Overpass Mono (OFL 1.1), Material Symbols Sharp 400 icons (Apache 2.0), in NOTICE.
- A case is a boarding pass: radius 16, a 1.5 point edge, the flight in mono 26, a dashed tear line with half circle
  notches, and a stub with the days left.
- Open and Done are outlined buttons; the chosen one is filled ink with a check. New delay has an add icon.
- Case: Back and the chips in row 1, the tab bar stays. The six steps sit in one card on one unbroken line, each with a
  mark: done (green check), waiting (orange ring with "!", its words in orange) or not started (empty ring).
- Verdict: a stacked pass. The amount sits on the stub at mono 60 in the accent text colour. Why and Change answer sit
  side by side. Second reader shows the cloud off icon while it is off. Under Why, each section is a mono box; the
  sections this verdict uses sit in a green edged card with a check.
- Letter: Write is outlined with its icon. Edit, Copy and PDF are outlined with icons. Share is pinned at the bottom as
  the one orange button, so Mark as sent is outlined here.
- Case sheets: Close with its icon and the chips in row 1, the title under it.

## Where it differs from the board, and why

- Case keeps the flight and date pass above the steps. The board drops it, but the date shows nowhere else there, and
  the words do not change.
- The tab is still named Home (the board says Cases): the words do not change.
- The sent date keeps the system date control. The board draws its own field with a calendar icon.
- Step marks are my pick. Flight: a flight number. Words: notice text. Verdict: done with an amount, waiting while its
  line asks for something, empty with no line. Evidence: one item. Letter: a sent date. Reminders: answered.
- The days left stub shows only on an open case with a date, as the old days left chip did.
- The Verdict pictures are offline with no notice text, so Second reader and the reader lines do not show.
