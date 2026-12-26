# Restoring panels and keyboard focus on Android

Android may recreate the WebView on return to a cover display. The app
stores the order of open panels, scroll positions and a focus target in
local storage. It restores those values once per document when the activity
has saved state. A fresh launch discards them.

Restoration covers the menu, Equations, About and the Lessons browser.
It does not replay a lesson step or change simulation settings. The controls
remain usable when storage is full or unavailable.

## Keyboard checks

Open Lessons, scroll and move focus with Tab. Recreate the activity, then
press Escape without touching the screen. Confirm that the panel closes
and focus returns to the control that opened it. Repeat with nested panels.

See [the emulator checks](native-restoration-emulator-20261105.md).
Check TalkBack and physical folding separately.
