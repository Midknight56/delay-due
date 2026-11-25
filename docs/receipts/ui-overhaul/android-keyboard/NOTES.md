# Keyboard open, Android (25 Nov 2026)

320 x 568 dp, text at 200%, the phone's own bars (24 dp status, 48 dp navigation), the model download bar showing,
and a 260 dp keyboard (an ime inset; 308 dp of screen left above it). Robolectric, not a real phone.
Test: `android/app/src/test/java/com/midknightltd/delaydue/ui/KeyboardRoomTest.kt`.

| Form | Each text field with focus | Main button |
| --- | --- | --- |
| Flight | whole, above the keyboard, inside its scroll area, nothing pinned on it | Save flight above the keyboard |
| Airline's words | same | Confirm and read above the keyboard |
| Evidence | same | Add note above the keyboard |
| Workspace details (in More) | same | Save above the keyboard |

No change to the app: its root keeps `safeDrawingPadding()`, which takes the keyboard in.
Control: with that padding swapped for system bars only, all 4 forms fail (Flight's first field ends at 420 dp, the
keyboard starts at 308). So the test sees the keyboard.

## Update: whole height and page room (25 Nov 2026)

The test now also checks that each field and button shows at its full height, and that every page over the keyboard
keeps a quarter of the screen (142 dp). Airline's words failed: the pinned Confirm and read bar left the page 140 dp.
Fix, as the kit (b33a547) and CMH (d4af0c7): a pinned bar that would leave the page under a quarter of the screen
scrolls with the page. The tab rule (tabs hide while the keyboard is up) is not carried: More, the tab screen with a
field, passes without it. Picture: words-keyboard-before-after.png (left: pinned bar, page 140 dp; right: the bar is
part of the page).
