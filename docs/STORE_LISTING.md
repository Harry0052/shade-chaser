# Store listing draft

Ready-to-paste text for Google Play and the App Store. Edit freely; nothing
here is submitted automatically.

## Name

Shade Chaser

## Subtitle (App Store, 30 characters max)

Beat the heat, hop the shadows

## Short description (Google Play, 80 characters max)

Dash from shadow to shadow across a sun-baked city before the heat gets you.

## Full description

The sun is out. Don't be.

Run through a sun-bleached city where every patch of shade is a lifeline.
Sunlight fills your heat meter, shadows drain it, and the next shadow is always
just a sprint away.

- ONE-THUMB CONTROLS: drag anywhere to steer, push up to sprint, pull down to slow.
- SUN HEATS, SHADE COOLS: one meter, readable at a glance, tells you everything.
- HOP THE SHADOWS: every new shadow extends your streak and multiplies your score.
- SHIFTING SHADE: drifting clouds and pergolas that switch on and off keep every street alive.
- WATCH THE STREET: market carts and steam vents are clearly marked, and always fair.
- THAT MOMENT OF RELIEF: dive into shade at the last second for a bonus and a splash.
- OPEN THE CITY: collect water to unlock Harbor Market, new shoes and a parasol.
- A ROUTE JOURNAL tracks how far, how long and how boldly you have run.
- PICK UP WHERE YOU LEFT OFF: close the app mid-run and continue later.

Plays fully offline. No ads. No in-app purchases. No account. No data collected.

Accessibility: reduce-motion mode, larger text, separate music and sound
volumes, optional vibration, an optional slower-heat parasol mode, and a heat
meter that uses symbols and arrows as well as colour.

## Keywords (App Store, 100 characters max)

runner,endless,arcade,shadow,sun,heat,dodge,one touch,offline,casual,city,top down

## Category

Games / Arcade (secondary: Casual)

## Age rating guidance

No violence, gambling, user content, purchases, ads or web access. Expect the
lowest rating band (4+ / Everyone). The game is not submitted as a
child-directed ("Kids category" / "Designed for Families") product.

## Privacy answers

- Data collected: none. Data shared: none.
- Privacy policy: use the public URL of `PRIVACY.md` in this repository.

## Screenshots

`store/screenshots/` holds seven 1290 x 2796 captures (the size the App Store
asks for on 6.7" iPhones; Google Play accepts them too):

1. `01_home.png` - title screen
2. `02_training.png` - first-run shadow training
3. `03_hop_the_shadows.png` - crossing the sun with a streak running
4. `04_streak.png` - cooling off in the shade
5. `05_too_hot.png` - the heat warning
6. `06_results.png` - run summary
7. `07_city_map.png` - districts, shoes and the parasol

They are captured from the real game by `tests/bot_store_shots.gd`. Stores also
want a 1024 x 1024 icon (`icon.png`) and, for Google Play, a 1024 x 500 feature
graphic, which is not made yet.

## Before submitting

Work through `docs/EXPORT.md` and `docs/MANUAL_TEST.md`. In particular the
bundle identifier in `export_presets.cfg` is a placeholder and becomes
permanent on first upload.
