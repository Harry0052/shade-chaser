# Manual test plan (physical devices)

Automated tests cover the rules, the save file and a scripted play-through.
They cannot judge feel, frame rate, sound or real fingers. Run this list on
real hardware before publishing. Mark each line PASS / FAIL and note the
device.

Suggested devices: one small Android phone (about 5.5", mid-range), one recent
iPhone with a notch or Dynamic Island, and one tablet if you intend to support
tablets.

## Install and first launch

- [ ] Fresh install starts with no network connection and reaches the home screen.
- [ ] Nothing important sits under the notch, status bar or home indicator.
- [ ] PLAY starts shadow training; the card disappears after about 3 seconds or on tap.
- [ ] The training street can be completed without being told what to do (watch a new player, do not coach).
- [ ] Overheating during training puts the runner back in the first shadow instead of ending the run.

## Core feel

- [ ] Dragging steers with no noticeable delay; the runner goes where the thumb points.
- [ ] A thumb resting still does not steer. Small unintended wobbles are ignored.
- [ ] Drag up sprints, drag down slows to a crawl, letting go keeps a slow jog.
- [ ] The thumb never hides the runner or the next shadow (try both hands).
- [ ] The shade you see is the shade that counts: stand half in a shadow edge and watch the meter's arrow.
- [ ] The heat meter can be read at a glance, including with the screen in bright light.
- [ ] Reaching shade at 90+ heat plays the relief splash; cool-blue footprints follow you out of every shadow.
- [ ] Carts: the edge warning gives enough time to stop. Vents are visible well before you reach them.
- [ ] Play 10 runs: every game over has an obvious cause shown on the result screen.
- [ ] Frame rate looks smooth for a 5-minute run (no growing stutter).

## Interruptions

- [ ] Phone call / notification shade during a run: the game is paused when you return.
- [ ] Press the home button mid-run, reopen: the pause menu is showing; Resume continues and heat has not changed.
- [ ] Force-close mid-run, reopen: home offers CONTINUE RUN near where you stopped.
- [ ] Android back button: pauses during play, closes dialogs, leaves the app from home.
- [ ] Rotate the device: the game stays in portrait.

## Settings

- [ ] Music and sound sliders change volume independently; both at zero is silent.
- [ ] Vibration off stops all vibration.
- [ ] Reduce motion removes the screen flash, shake and slow motion and freezes the menu background; the game is still fully playable.
- [ ] Larger text applies on the next screen and nothing is clipped.
- [ ] Auto-run makes sprinting the default pace as soon as the pause menu closes.
- [ ] How to play restarts shadow training.
- [ ] Reset progress asks first, then clears scores and unlocks but keeps settings.
- [ ] Privacy and Credits & licences open and scroll.

## Progress

- [ ] Collect water, end the run: drops shown on the result screen match the wallet on home.
- [ ] Open something on the city map: drops fall by exactly its cost; it is selected and visible in play.
- [ ] A locked item explains how many more bottles are needed.
- [ ] Parasol runs show "SCORE (PARASOL)" and never replace the main best.
- [ ] The journal's bars and ticks match what you have actually done.
- [ ] Close and reopen the app: best score, drops, unlocks, journal and settings are all still there.

## Sound (not yet reviewed by ear)

- [ ] Music loops without a gap or click.
- [ ] No effect is harsh, too loud relative to the others, or annoying after 5 minutes.
- [ ] Sound stops when the app goes to the background.

## Soak

- [ ] Play for 20 minutes including many quick retries: no crash, no slowdown, no stuck screen.
