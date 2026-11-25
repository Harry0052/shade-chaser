# Known issues and open risks

Priorities: **P0** blocks release, **P1** should be resolved before a public
launch, **P2** is polish. Nothing here is hidden behind a passing test.

## P0

None known.

## P1

| # | Issue | Why it matters | What to do |
|---|---|---|---|
| 1 | Never run on a physical phone or tablet. | Touch feel, frame rate, notch handling, vibration and battery use are unverified. Everything was tested with scripted touches on a software renderer. | Run `docs/MANUAL_TEST.md` on real devices. |
| 2 | Audio has not been listened to by a person. | All sounds and the music loop are synthesised by code and checked only numerically (levels, length, loop seam). They may sound harsh, dull or repetitive. | Listen on a phone speaker and headphones; tune `tools/make_audio.py` or replace files in `assets/audio`. |
| 3 | Bundle identifier is a placeholder (`com.harry0052.shadechaser`). | It cannot be changed after the first store upload. | Decide the final id before uploading. |
| 4 | Only a debug-signed APK was built. | Store builds need a release keystore (Android App Bundle) and a Mac with Xcode (iOS). | Follow `docs/EXPORT.md`. |
| 5 | Difficulty has only been played by scripts. | The reference auto-player survives every pooled street, which proves the streets are fair, not that the pace is fun for a person. Heat may feel too harsh or too gentle. | Watch new players; tune `heat_rise`, `heat_fall` and `camp_seconds` in `data/tuning.json`. |

## P2

| # | Issue | Notes |
|---|---|---|
| 6 | "Larger text" applies from the next screen, not instantly. | A toast says so. |
| 7 | Shape edges are not anti-aliased (the Compatibility renderer has no 2D MSAA). | Invisible on high-density phone screens; slightly visible on low-density tablets. |
| 8 | One music loop for the whole game. | A second loop for menus would add variety. |
| 9 | English only. | All text is in code; no localisation tables yet. |
| 10 | A resumed run restarts in the first shadow of the chunk it was saved in, with the hop streak reset. | By design (checkpoints are taken per chunk); up to 38 m is replayed. Score, water and distance carry over. |
| 11 | The debug APK manifest lists `android.permission.DUMP` (from Godot's debug template). | Confirm it is absent from the release build's manifest before upload. |
| 12 | Safe-area insets were only exercised with simulated values. | Real cut-out shapes should be checked on a notched device. |
| 13 | Two districts share the same hazards and rules. | Harbor Market has its own street layouts and colours but no unique mechanic yet. |
| 14 | On very wide windows (tablets in split view, desktop) the street keeps its phone width and the sides are filled with rooftops. | Intentional so the play field is the same for everyone. |
| 15 | The menu background (a live street) is frozen when Reduce motion is on. | Intentional. |
