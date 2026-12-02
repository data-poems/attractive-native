# iPhone Duo hang and layout fix, 29 November 2026

A sweep of my apps on an iOS 27.2 Duo simulator found two faults in
Strangely Attractive (main at e317fa0, the source of the live 1.1.0):

1. **Book pose:** launched partly open with the inner screen sideways, the
   stage stayed black for 30 seconds and more, with only the six-item bar of
   the original layout.
2. **Open flat, sideways:** Tune showed twice: a cut-off Tune and Math pane
   under a squeezed attractor, and a full "Tune Lorenz" inspector column on
   the right.

The black stage was a frame from an app that had stopped drawing. Tune twice
has two causes: the same hang, and an inspector column brought back by scene
restoration (found on 30 November, below). The fix is in
[`DuoLayout.swift`](../Attractive/DuoLayout.swift) and
[`ContentView.swift`](../Attractive/ContentView.swift).

## Cause

`FoldClearance` padded the Duo control pane away from an active fold that
crossed it, and measured the fold again after padding. When the pane changed
size with its padding, the measured fold changed, so the padding changed, and
so on. SwiftUI kept laying out inside one pass, the main thread never
returned, and the screen kept its last frame.

Seen on a fresh simulator ("Attractive Duo 20261129"): partly open at 134°,
rotating from laptop (portrait) to book (landscape) hung the app every time.
For a moment the old laptop arrangement, a full-width control pane along the
bottom, straddled the new upright fold. A temporary log of the pane frame and
the padding showed it flip by a sixth of a point for good:

```
DBG pane (0.0, 458.5, 669.1666666666665, 458.5)
DBG clearance EdgeInsets(top: 0.0, leading: 0.0, bottom: 0.0, trailing: 213.66666666666652)
DBG pane (0.0, 458.5, 669.3333333333331, 458.5)
DBG clearance EdgeInsets(top: 0.0, leading: 0.0, bottom: 0.0, trailing: 213.83333333333314)
... (2,400 lines in a few seconds)
```

The app sat at about 115% CPU with a stretched snapshot of the laptop layout
on screen. A `sample` of the main thread showed it inside one rotation
`layoutIfNeeded`, re-rendering the hosting view, with layers piling up
additive animations (`UniqueAnimationKeyForLayer`, `animationForKey:`) that
made each pass slower.

A copy of the app still running on the sweep simulator was in the same state:
about 99% CPU for 40 minutes, the main thread inside the Tune inspector's
`UISplitViewController` column layout. That matches both sweep frames:

- **Book, black stage:** the first frame (original layout, before the fold
  query reports) was the last one drawn.
- **Flat, Tune twice:** the inspector's split view was mid-transition, laying
  out its Tune column, when the main thread stuck.

That reading of the two sweep frames is inferred. Only the rotation hang was
reproduced here. The 14 November App Review notes record the same picture once
("the Tune inspector beside a stacked split").

### Tune twice from a restored scene (30 November)

With the first fix (eaac68b) built in, the coordinating Duo session still saw
Tune twice on the long-used sweep simulator, launched straight into book pose.
The app drew and wasn't hung (about 19% CPU). The split was stacked into about
64% of the width beside a 340 pt "Tune Lorenz" column, which is the
inspector's ideal width.

Reproduced on the fresh simulator: open flat, tap Tune, press Home (the scene
saves its state), quit, bend to book, launch. The restored scene brings the
inspector's column back whatever `isPresented` says. With the inspector
attached at the root, its column sat beside the split. Holding `isPresented`
false didn't help, because SwiftUI never saw the inspector as shown, so it
never hid it. Main has the same root inspector.

**App Review, a hypothesis:** 1.1.0 (16) was rejected on 14 November for
"crashed on launch", with no log. A main-thread hang at launch on a real Duo
would be ended by the launch watchdog and reported as a crash. That fits, but
without Apple's log it isn't confirmed. 1.1.0 (17), the same source, went
live on 16 November.

## Fix

- **Split only while the hinge is bent.** `detectsActiveFold` counts only
  active `.division` regions. Book and laptop poses get the split. Open flat,
  the inner display is one screen, so the attractor fills it with the original
  bar, and the flat-open split is gone.
- **No fold padding.** `FoldClearance` is removed from the control pane and
  the telemetry overlay. The arrangement already keeps both panes off the
  fold, and the 13 November checks found it added no padding in any settled
  pose. It only ever applied mid-transition, which is where it looped.
- **Tune once.** The Tune inspector is attached to the original layout only,
  not the root, so the split has no inspector to restore or show. Bending the
  hinge still closes the inspector and the Math sheet. Fold detection now
  reads the whole window rather than the inspector's content column.

## Checks (Xcode 27.2, iOS 27.2 Duo simulator, Debug build)

Poses set with the desktop app's iOS Simulator tool (`set_posture`,
`rotate`), not Device Hub. Inner screens from `simctl io <udid> screenshot
--display=LCD-1`, outer from `--display=1`.

| Pose or move | main e317fa0 | This fix |
|---|---|---|
| Folded, outer, launched | Original layout | Same |
| Open flat sideways | Split, Tune pane beside the attractor (launched, and opened from book) | One full-screen attractor, original bar (opened from outer, and from book) |
| Open flat upright | Split (from the code; not captured) | One full-screen attractor |
| Book, launched in pose | Split | Same split |
| Book, bent while running | Split (from the outer screen) | Split (from flat) |
| Laptop, launched or rotated from book | Split, attractor on top | Same |
| **Laptop rotated to book**, either way round | **Hangs** (115% CPU, frozen stretched frame) | Book split, about 23% CPU |
| Laptop to book with both chaos lenses on | | Book split, readout inside the attractor pane |
| Flat, tap Tune | | Inspector docks on the right, Tune once |
| Flat with Tune open, bend to book | | Inspector closes, split shows Tune once |
| Book back to flat, then closed | | Full screen, then outer; inspector stays closed |
| Folded outer, tap Tune | Sheet | Sheet |
| Tune open flat, Home, quit, launch in book | Inspector column beside a stacked split (eaac68b; the sweep's frame on main matches) | Split on the fold, Tune once |
| Same saved scene, launch open flat | | Restored inspector beside the full-screen attractor; one tap on Tune closes it |
| Restored book launch, then open flat | | Full screen, inspector closed |

![Before and after, by pose](iphone-duo-20261129/before-after.jpg)

![Tune shows once](iphone-duo-20261129/tune-once.jpg)

![Launched in book over a saved scene with Tune open](iphone-duo-20261129/restored-book.jpg)

The rows from "Flat, tap Tune" onward were checked with eaac68b on 29
November. On 30 November the follow-up build passed the restored-scene rows,
laptop to book, flat with Tune bent to book and back, and the outer screen
with its Tune sheet.

## Limits

- **Simulator only.** Not run on a phone. The hang depends on layout timing,
  so a device may reach it by other paths too. The fix removes the loop
  rather than the path.
- **The frozen doubled-Tune frame** (from the hang) wasn't reproduced. Its
  explanation is inferred from the sweep process's stack. The restored-scene
  version was reproduced and fixed.
- **Restored inspector when open flat:** a launch over a scene saved with
  Tune open still shows the inspector, as before. That's Tune once, and the
  Tune button closes it. iPad likely does the same; not checked.
- **Outer-screen bar (resolved 30 November):** the bar's background stopped
  at the safe area, short of the camera column and above the home indicator.
  Commits `9834ec2` and `14c20dd` extend the background to the bottom edge and
  let the attractor use the full outer screen.
- **3D camera reset:** bending the hinge or flattening it switches layouts and
  rebuilds the 3D view, so its camera angle resets. Before, unfolding and
  closing did that.
- **Tests:** the app target has none; `AttractiveCore` is unchanged and wasn't
  rerun.

## Rollback

Revert both commits: eaac68b (PR 13) and the follow-up that keeps the
inspector out of the split. Together they touch `DuoLayout.swift`,
`ContentView.swift`, comments in `scripts/capture-duo.sh`, and these docs.
