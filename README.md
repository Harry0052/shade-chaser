# Shade Chaser

**[Play it in your browser](https://harry0052.github.io/shade-chaser/)**: on a computer it runs inside a phone frame (use the mouse as a finger); on a phone it opens full screen. No install, nothing to sign up for.


An original endless-arcade mobile game built with **Godot 4.7** and GDScript.

Run north through a sun-bleached city. Sunlight fills your heat meter; shade
empties it. Steer from shadow to shadow, grab water, mind the market carts and
steam vents, and chain shadow hops to multiply your score.

Portrait, one thumb, fully offline. No accounts, ads, analytics or purchases.

| Home | Training | Play | Too hot | Results | City map |
|---|---|---|---|---|---|
| ![Home](store/screenshots/01_home.png) | ![Training](store/screenshots/02_training.png) | ![Play](store/screenshots/03_hop_the_shadows.png) | ![Too hot](store/screenshots/05_too_hot.png) | ![Results](store/screenshots/06_results.png) | ![City map](store/screenshots/07_city_map.png) |

## Status

Release candidate for a first small launch. What that means precisely:

- **Verified here:** automated tests of the rules, save data and street
  content; an automated play-through that drives every screen with real touch
  events at four screen sizes (including a pixel-by-pixel check that the shade
  drawn on screen is the shade the rules use); a 20-minute random-input soak;
  and a debug Android build. Numbers and raw evidence are in
  [docs/TEST_REPORT.md](docs/TEST_REPORT.md).
- **Not verified here:** play on a physical phone or tablet, frame rate on real
  hardware, and how the sound actually sounds (it is synthesised by code and has
  not been listened to by a person). See [docs/MANUAL_TEST.md](docs/MANUAL_TEST.md)
  for the device checklist to run before publishing.
- **Needs you:** developer accounts, signing keys, a final bundle identifier and
  the store submission itself. See [docs/EXPORT.md](docs/EXPORT.md).

Known issues are listed, with priorities, in [docs/BUGS.md](docs/BUGS.md).

## How to play

| Input | Action |
|---|---|
| Drag anywhere | Steer. The thumb's offset from where it first touched is the stick. |
| Drag up / down | Sprint / slow to a crawl |
| Let go | Keep a slow jog straight ahead |

- **Sun heats, shade cools.** The meter at the top shows heat from 0 to 100 with
  a sun or parasol symbol and an up or down arrow, so it never relies on colour
  alone. At 100 the run ends.
- Every *new* shadow you enter is a **hop**. Hops chain into a streak that
  multiplies hop score (up to x10). Lingering more than 4 seconds in one shadow
  ends the streak.
- **Water bottles** take 30 off the meter and become drops you can spend.
- Reaching shade at 90 heat or more is a **relief**: bonus score and the game's
  signature splash.
- **Steam vents** and **market carts** end the run on contact. Carts only travel
  along marked lanes and announce themselves at the edge of the street.
- Pergola shadows switch on and off; their pips count down to the next switch.
- Drops open a second district, new shoes, and an optional parasol. The parasol
  is an assist (heat builds 18% slower) and keeps its own best score.
- **Auto-run** (Settings) makes sprinting the default pace.

## Run it

1. Install [Godot 4.7.x](https://godotengine.org/download) (standard build).
2. Open `project.godot` in the editor and press Play, or from a terminal:

```bash
godot --path .
```

On a desktop the mouse acts as a finger.

## Tests

```bash
godot --headless --path . --import
```

```bash
godot --headless --path . --script res://tests/run_tests.gd
```

The second command exits non-zero if any test fails. Run a subset with
`-- --only=<text>`, for example `-- --only=test_shade`.

The automated play-through needs a display (use `xvfb-run` on a headless box):

```bash
tools/run_bot.sh bot_smoke.gd /tmp/shade-shots 390x844
```

It writes screenshots and a `report.json` to the output folder and exits
non-zero on any failure or engine error. `tools/collect_evidence.sh` runs
everything and refreshes `docs/evidence/`.

## Project layout

```text
main.tscn               boot scene
scenes/                 home, game, results, map, journal (thin wrappers around scripts/ui)
scripts/core/           boot, palette, content loading, progression rules
scripts/game/           simulation, street director, auto-player (no rendering code)
scripts/ui/             screens, HUD and all drawing code
kit/                    shared foundation: save file, audio, screen flow, widgets, test tools
data/                   tuning.json, layouts.json (authored street chunks), catalog.json
assets/                 font (OFL), synthesised audio, icons
tests/                  headless tests and play-test bot scenarios
tools/                  content and asset tools (audio, icons, street report, evidence)
docs/                   test report, device test plan, export steps, store listing, bugs
```

How the blueprint's subsystems map to code:

| Subsystem | Where |
|---|---|
| RunnerMotor | `ShadeSim.set_input` / `_move` |
| ShadowArea polygons, ShadowMover | `ShadeDirector.build_chunk`, `shadow_polygon`, `shadow_offset`, `shadow_active` |
| SunExposureSampler | `ShadeSim.shade_at` (the same polygons the renderer draws) |
| HeatMeter | `ShadeSim._apply_heat` |
| PathChunkDirector | `ShadeDirector` (seeded, never repeats a chunk back to back) |
| FairnessPreview | `StreetView`: countdown pips and a dashed "returns here" outline for switching shade, a warning marker before a cart enters, chevrons on cart lanes; `tests/test_street.gd` proves every chunk has a shaded route and no hazard is ever hidden |

Game rules never touch nodes: `scripts/game/shade_sim.gd` is a fixed-step
simulation that the screens only read from. That is what makes the rules
testable without a display and identical at 30, 60 or 120 fps.

## Tuning and content

- All balance numbers live in `data/tuning.json`.
- Streets are authored in `data/layouts.json` as 760 px chunks: shadows
  (rectangles, circles, polygons; optionally drifting or switching), water,
  hazards, and a `chain` naming the stationary shadows that guarantee a route.
- After changing either file, re-check fairness:

```bash
godot --headless --path . --script res://tests/run_tests.gd -- --only=test_street
```

```bash
godot --headless --path . --script res://tools/street_report.gd
```

  The second command plays every pooled street with the reference auto-player
  and rewrites `docs/street_report.txt`.
- Sound is rendered by `tools/make_audio.py` (needs `numpy`, `scipy`,
  `soundfile`). Icons are rasterised from `icon.svg` by `tools/make_icons.gd`.

## Browser preview

The playable page linked at the top is the game's real web export (Godot,
single-threaded, so it runs on plain static hosting) inside a phone-frame page.
It lives on the `gh-pages` branch and is served by GitHub Pages. To rebuild it:

```bash
tools/make_web_preview.sh /tmp/preview
```

Then commit the contents of that folder to `gh-pages`. Progress in the browser
is saved in the browser's own storage.

## Credits and licences

Game design, code, art and audio in this repository are original to this
project. See [LICENSE.md](LICENSE.md) for terms and third-party notices
(Godot Engine, and the Outfit font under the SIL Open Font License). The design
brief this was built from is kept as [GAME_BLUEPRINT.md](GAME_BLUEPRINT.md).
