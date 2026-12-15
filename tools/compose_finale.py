#!/usr/bin/env python3
"""Synthesize the original opening score for chapter X."""

from pathlib import Path
import wave

import numpy as np


RATE = 32000
AUDIO = Path(__file__).resolve().parents[1] / "audio"

# Bass and inner voices. A pedal under the first phrase gives way to open fifths.
CHORDS = (
    (38, 50, 57, 64, 65), (38, 50, 57, 60, 65),
    (34, 46, 53, 57, 62), (39, 51, 55, 58, 65),
    (38, 50, 57, 64, 65), (36, 48, 55, 62, 64),
    (34, 46, 53, 60, 62), (33, 45, 52, 58, 61),
    (38, 50, 57, 60, 65), (38, 50, 57, 64, 67),
    (34, 46, 53, 57, 62), (39, 51, 55, 58, 65),
    (41, 48, 57, 60, 67), (36, 48, 55, 62, 64),
    (43, 50, 57, 58, 65), (34, 46, 53, 57, 62),
    (38, 50, 57, 60, 65), (39, 51, 55, 62, 65),
    (33, 45, 52, 58, 61), (38, 50, 57, 62, 64),
)
MELODY = (
    (0.25, 74, 1.65), (2.50, 69, 0.75), (3.50, 70, 0.48), (4.25, 75, 1.45),
    (6.00, 74, 2.45), (9.50, 65, 1.05), (11.00, 69, 1.05), (12.50, 67, 2.60),
    (16.25, 74, 1.35), (18.00, 77, 0.90), (19.25, 76, 0.48), (20.00, 72, 1.65),
    (22.75, 70, 1.80), (26.25, 69, 0.75), (27.50, 73, 1.40), (29.00, 74, 2.60),
    (32.25, 74, 1.40), (34.00, 69, 0.60), (35.00, 70, 0.78), (36.00, 75, 2.15),
    (38.75, 74, 2.65), (43, 77, 1.65), (45.75, 79, 1.80), (48.00, 81, 2.10),
    (50.75, 77, 0.85), (52.00, 76, 2.20), (55.25, 72, 0.78), (56.00, 74, 1.45),
    (58.25, 70, 1.70), (60.25, 69, 1.62), (63.00, 65, 0.66), (64.25, 74, 1.30),
    (66.00, 69, 0.66), (67.00, 70, 0.70), (68.00, 75, 1.64), (70.50, 74, 1.30),
    (72.50, 73, 1.40), (74.50, 69, 0.70), (76.00, 74, 3.40),
)



def smooth_envelope(time, duration, attack, release):
    rise = np.minimum(time / attack, 1.0)
    fall = np.clip((duration - time) / release, 0.0, 1.0)
    return np.sin(rise * np.pi / 2) ** 2 * np.sin(fall * np.pi / 2) ** 2


def create_track(filename, chords, melody, beat_seconds):
    total_frames = round(len(chords) * 4 * beat_seconds * RATE)
    dry = np.zeros((total_frames, 2), dtype=np.float64)
    rng = np.random.default_rng(10810)

    def place(beat, signal, volume, pan=0.0):
        frames = (round(beat * beat_seconds * RATE) + np.arange(signal.size)) % total_frames
        gains = np.sqrt(np.array([1.0 - pan, 1.0 + pan]) * 0.5)
        dry[frames, :] += signal[:, None] * gains * volume

    def note(beat, pitch, beats, volume, instrument, pan):
        duration = beats * beat_seconds
        time = np.arange(round(duration * RATE)) / RATE
        frequency = 440.0 * 2.0 ** ((pitch - 69) / 12)
        phase = np.pi * 2 * frequency * time
        if instrument == "bow":
            drift = 0.18 * np.sin(2 * np.pi * 4.6 * time)
            sound = np.sin(phase + drift) + 0.36 * np.sin(phase * 2 + drift)
            sound += 0.17 * np.sin(phase * 3 - drift) + 0.06 * np.sin(phase * 5)
            sound += 0.16 * np.sin(phase * 1.002)
            envelope = smooth_envelope(time, duration, 0.22, 0.52)
        elif instrument == "glass":
            sound = np.sin(phase) * np.exp(-2.2 * time)
            sound += 0.31 * np.sin(phase * 2.73) * np.exp(-3.9 * time)
            sound += 0.11 * np.sin(phase * 4.06) * np.exp(-7.0 * time)
            envelope = smooth_envelope(time, duration, 0.010, 0.18)
        else:
            vibrato = 0.22 * np.sin(2 * np.pi * 4.9 * time) * np.minimum(1.0, time * 3.0)
            sound = np.sin(phase + vibrato) + 0.18 * np.sin(phase * 2 + vibrato)
            sound += 0.05 * np.sin(phase * 3) + 0.026 * rng.standard_normal(time.size)
            envelope = smooth_envelope(time, duration, 0.085, 0.18)
        place(beat, sound * envelope, volume, pan)

    def drum(beat, volume, pan):
        time = np.arange(round(RATE * 0.62)) / RATE
        sweep = 52.0 * time + 0.48 * (1.0 - np.exp(-38 * time))
        sound = np.sin(2.0 * np.pi * sweep) * np.exp(-7.8 * time)
        sound += 0.22 * (rng.standard_normal(time.size)) * np.exp(-30.0 * time)
        envelope = smooth_envelope(time, 0.62, 0.012, 0.09)
        place(beat, sound * envelope, volume, pan)

    for bar, chord in enumerate(chords):
        beat = bar * 4
        upper = 12 <= bar < 16
        note(beat, chord[0], 4.38, 0.109 if upper else 0.131, "bow", -0.07)
        for voice, pitch in enumerate(chord[1:]):
            note(beat + voice * 0.04, pitch, 4.36, 0.044 if upper else 0.033,
                 "bow", (-0.68, 0.46, -0.36, 0.69)[voice])
        for position, voice, loudness, pan in ((0.75, 1, 0.074, -0.61), (2.25, 2, 0.059, 0.49),
                                                 (3.50, 3, 0.051, -0.32)):
            note(beat + position, chord[voice] + (12 if bar % 2 == 0 else 0), 1.70, loudness, "glass", pan)
        if 2 <= bar < 19 and not upper:
            drum(beat, 0.107 if bar % 4 == 0 else 0.080, -0.13)
            if bar % 2 == 1:
                drum(beat + 2.50, 0.055, 0.27)

    for beat, pitch, duration in melody:
        note(beat, pitch, duration, 0.136, "air", 0.12)
        if duration > 1.3:
            note(beat + 0.075, pitch - 12, duration, 0.034, "bow", -0.40)

    mix = dry.copy()
    for delay, level in ((0.11397, 0.16), (0.24153, 0.12), (0.43007, 0.085), (0.69161, 0.050)):
        mix += level * np.roll(dry[:, ::-1], round(delay * RATE), axis=0)
    mix = np.tanh(mix * 2.15)
    pcm = np.round(mix * (0.79 * 32767 / np.max(np.abs(mix)))).astype("<i2")
    with wave.open(str(AUDIO / filename), "wb") as output:
        output.setparams((2, 2, RATE, total_frames, "NONE", "not compressed"))
        output.writeframes(pcm.tobytes())


if __name__ == "__main__":
    create_track("finale.wav", CHORDS, MELODY, 0.72)
