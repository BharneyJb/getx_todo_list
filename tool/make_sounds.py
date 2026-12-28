"""Makes the reminder sounds: small stones struck like a marimba.

Needs numpy and ffmpeg. Run from the project folder:
    python3 tool/make_sounds.py
Android remembers a channel's first sound, so if you change these, also change
the channel ids in ReminderNotification.kt.
An iPhone only plays sounds under 30 seconds, and no Ogg files.
"""
import subprocess
from pathlib import Path

import numpy as np

RATE = 44100
ANDROID = Path("android/app/src/main/res/raw")
IOS = Path("ios/Runner/Sounds")


def strike(freq, gain=1.0, length=0.9):
    t = np.arange(int(RATE * length)) / RATE
    tone = sum(
        level * np.sin(2 * np.pi * freq * ratio * t) * np.exp(-t * decay)
        for ratio, level, decay in [(1, 1, 6), (2.76, 0.35, 14), (5.4, 0.18, 30)]
    )
    # The click of stone on stone.
    knock = np.random.default_rng(3).normal(size=t.size) * np.exp(-t * 260) * 0.35
    attack = np.minimum(t / 0.002, 1)
    return (tone + knock) * attack * gain


def place(track, sound, at):
    start = int(at * RATE)
    end = min(start + sound.size, track.size)
    track[start:end] += sound[: end - start]


def write(name, track):
    track = np.tanh(track / np.abs(track).max() * 1.4) * 0.92
    for output in [
        ["-c:a", "libvorbis", "-q:a", "4", ANDROID / f"{name}.ogg"],
        ["-c:a", "pcm_s16le", "-ar", "22050", IOS / f"{name}.wav"],
    ]:
        subprocess.run(
            ["ffmpeg", "-y", "-loglevel", "error", "-f", "f32le", "-ar", str(RATE),
             "-ac", "1", "-i", "-", *map(str, output)],
            input=track.astype("<f4").tobytes(), check=True,
        )


C, D, E, G, A, HIGH_C = 523.25, 587.33, 659.25, 783.99, 880.0, 1046.5

chime = np.zeros(int(RATE * 1.7))
for i, note in enumerate([E, G, HIGH_C]):
    place(chime, strike(note, 0.8 + 0.1 * i), i * 0.16)
write("pebble_chime", chime)

# Rings for 28 seconds, growing from a nudge to something hard to ignore.
ring = np.zeros(int(RATE * 28))
melody = [(0, E), (0.18, G), (0.36, HIGH_C), (0.72, A), (0.9, HIGH_C)]
for bar in range(16):
    volume = 0.4 + 0.6 * min(bar / 7, 1)
    for at, note in melody:
        place(ring, strike(note, volume), bar * 1.75 + at)
    if bar >= 4:
        place(ring, strike(C / 2, volume * 0.8), bar * 1.75)
write("pebble_ring", ring)
