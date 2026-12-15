#!/usr/bin/env python3
"""Render the original prologue cue without plugins or external samples."""
from array import array
import math
from pathlib import Path
import sys
import wave

RATE = 22050
BEAT = 0.75
BARS = 12
FRAMES = round(RATE * BEAT * 4 * BARS)
DESTINATION = Path(__file__).resolve().parents[1] / "audio" / "prologue.wav"
ROOTS = (50, 50, 53, 55, 50, 48, 46, 48, 50, 53, 55, 50)
MELODY = (
    (0, 62, 1.8), (2.5, 65, 1.2), (5, 67, 2), (8, 69, 1.7), (10.5, 67, 1.4),
    (13, 65, 2.6), (17, 62, 1.7), (20, 60, 2.1), (23, 58, 1.6), (26, 60, 2.4),
    (29.5, 62, 1.2), (32, 65, 1.8), (34.5, 69, 1.4), (37, 67, 2.7),
    (41, 65, 1.6), (44, 62, 3.2),
)


def create_track():
    left = [0.0] * FRAMES
    right = [0.0] * FRAMES

    def note(beat, pitch, length, volume, pan, instrument):
        frequency = 440 * 2 ** ((pitch - 69) / 12)
        duration = length * BEAT
        start = round(beat * BEAT * RATE)
        left_gain = math.sqrt((1 - pan) / 2)
        right_gain = math.sqrt((1 + pan) / 2)
        for sample in range(round(duration * RATE)):
            time = sample / RATE
            phase = math.tau * frequency * time
            if instrument == "pluck":
                envelope = min(1.0, time / 0.012, (duration - time) / 0.06) * math.exp(-3.8 * time)
                sound = math.sin(phase) + 0.36 * math.sin(phase * 2) + 0.16 * math.sin(phase * 3)
            else:
                envelope = min(1.0, time / 0.23, (duration - time) / 0.27)
                wobble = 0.15 * math.sin(math.tau * 4.1 * time)
                sound = math.sin(phase + wobble) + 0.18 * math.sin(phase * 2 + wobble)
            index = (start + sample) % FRAMES
            level = sound * envelope * volume
            left[index] += level * left_gain
            right[index] += level * right_gain

    for bar, root in enumerate(ROOTS):
        beat = bar * 4
        note(beat, root - 12, 4.2, 0.065, -0.15, "breath")
        note(beat + 0.05, root, 1.9, 0.12, -0.5, "pluck")
        note(beat + 1.5, root + 7, 1.6, 0.075, 0.43, "pluck")
        note(beat + 3.0, root + 12, 1.8, 0.065, -0.3, "pluck")
    for beat, pitch, length in MELODY:
        note(beat, pitch, length, 0.155, 0.16, "breath")
        note(beat + 0.12, pitch + 12, 0.65, 0.035, -0.23, "pluck")

    delay = round(RATE * 0.215)
    mixed = array("h")
    for i, (l_sample, r_sample) in enumerate(zip(left, right, strict=True)):
        for audible in (l_sample + 0.22 * right[i - delay], r_sample + 0.22 * left[i - delay]):
            mixed.append(round(math.tanh(1.7 * audible) * 26000))
    if sys.byteorder != "little":
        mixed.byteswap()
    with wave.open(str(DESTINATION), "wb") as file:
        file.setparams((2, 2, RATE, FRAMES, "NONE", "not compressed"))
        file.writeframes(mixed.tobytes())


if __name__ == "__main__":
    create_track()
