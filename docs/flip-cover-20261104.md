# Cover display layout

On Android, `compact-window.css` applies at widths up to 640 CSS pixels.
The toolbar scrolls horizontally. Its controls and the close buttons are
48 CSS pixels across. The panel body scrolls separately. On short screens,
the statistics move to the top right.

To verify a change, open Lessons at a narrow width and check that the full
toolbar, close button and last line of text are reachable. Resize to the
inner display and back. Check the controls on a device too, since browser
measurements in CSS pixels do not establish the physical target size.
