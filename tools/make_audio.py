"""Renders every sound in assets/audio for Shade Chaser.

All audio is synthesised from scratch by tools/audiokit.py (no samples, no
third-party recordings), so it is original and reproducible:

    python3 tools/make_audio.py          # needs numpy, scipy, soundfile

Sound effects are 16-bit mono WAV; the music loop is stereo Ogg Vorbis.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np

import audiokit as ak

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio")
KEY = 69  # A4 - the theme is in A dorian, so every chime agrees with the music
fx = ak.SFX(key=KEY, voice="kalimba", scale="dorian")
wood = ak.SFX(key=KEY, voice="marimba", scale="dorian")
glass = ak.SFX(key=KEY + 12, voice="bell", scale="dorian")


def mono(parts):
    return ak._mono(parts)


SOUNDS = {
    # --- interface (tap layer)
    "tap": (wood.tap(), dict(loud_db=-19)),
    "back": (wood.back(), dict(loud_db=-19)),
    "toggle_on": (wood.toggle(True), dict(loud_db=-19, max_len=0.25)),
    "toggle_off": (wood.toggle(False), dict(loud_db=-19, max_len=0.25)),
    "equip": (fx.pickup(1), dict(loud_db=-17, max_len=0.3)),
    "locked": (wood.error(), dict(loud_db=-21, max_len=0.35)),
    "buy": (fx.unlock(), dict(loud_db=-15, verb=0.25)),
    "new_best": (fx.win(), dict(loud_db=-15, verb=0.3)),
    # --- the run (success layer)
    "shade_in": (mono([(fx.drop(), 0.0, 0.0), (glass.chime(0), 0.02, -12.0)]), dict(loud_db=-20, max_len=0.35)),
    "hop": (fx.mallet(2), dict(loud_db=-16, max_len=0.3)),
    "streak": (mono([(fx.mallet(2), 0.0, 0.0), (fx.mallet(4), 0.09, 0.0), (fx.mallet(7), 0.18, 0.0)]), dict(loud_db=-16, max_len=0.8, verb=0.15)),
    "water": (mono([(fx.splash(), 0.0, -4.0), (glass.pickup(3), 0.03, 0.0)]), dict(loud_db=-15, max_len=0.5)),
    "relief": (mono([(fx.splash(), 0.0, -2.0), (fx.whoosh(False), 0.0, -8.0), (glass.chime(2), 0.06, 0.0), (glass.chime(4), 0.16, 0.0), (glass.chime(7), 0.26, -1.0)]),
               dict(loud_db=-14, max_len=1.2, verb=0.35)),
    # --- the run (failure layer)
    "warn": (fx.warning(), dict(loud_db=-16, max_len=0.5)),
    "streak_lost": (wood.error(), dict(loud_db=-22, max_len=0.35)),
    "die": (mono([(fx.sizzle(), 0.0, -5.0), (fx.lose(), 0.06, 0.0)]), dict(loud_db=-15, max_len=1.3, verb=0.2)),
}

# Ambience layer: an unhurried, sun-drowsy plaza loop.
THEME = dict(
    bpm=104, root=57, mode="dorian", bars=16, seed=23, prog=[0, 0, 3, 3, 0, 6, 3, 4],
    reverb=dict(decay=1.5, bright=0.5, wet_db=-8), peak_db=-4.0,
    tracks=[
        dict(type="pad", gain=-24, send=0.55, kw=dict(cutoff=1500.0)),
        dict(type="bass", pattern="tres", gain=-12),
        dict(type="arp", inst="kalimba", pattern="broken8", gain=-15, oct=1, send=0.3),
        dict(type="melody", inst="marimba", style="sing", gain=-15, oct=1, send=0.3),
        dict(type="drums", pattern="bossa", gain=-15),
    ],
)


def main():
    os.makedirs(OUT, exist_ok=True)
    print(f"{'sound':16s} {'sec':>5s} {'peak':>7s} {'rms':>7s} {'centroid':>9s}")
    for name, (raw, opts) in SOUNDS.items():
        x = ak.finish_sfx(raw, **opts)
        assert np.isfinite(x).all() and len(x) > 200, name
        ak.save_wav(os.path.join(OUT, name + ".wav"), x)
        st = ak.stats(x)
        print(f"{name:16s} {st['sec']:5.2f} {st['peak_db']:7.1f} {st['rms_db']:7.1f} {st['centroid_hz']:9d}")
    song = ak.Song(THEME).render()
    assert np.isfinite(song).all()
    ak.save_ogg(os.path.join(OUT, "theme.ogg"), song)
    st = ak.stats(song)
    print(f"{'theme (music)':16s} {st['sec']:5.2f} {st['peak_db']:7.1f} {st['rms_db']:7.1f} {st['centroid_hz']:9d}")


if __name__ == "__main__":
    main()
