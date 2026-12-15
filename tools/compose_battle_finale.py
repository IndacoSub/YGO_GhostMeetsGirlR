#!/usr/bin/env python3
"""Render the chapter X battle and boss scores from original arrangements and VSCO 2 CE."""

import argparse
from functools import lru_cache
from math import gcd
from pathlib import Path
from urllib.parse import quote
from urllib.request import urlretrieve

import numpy as np
from scipy.io import wavfile
from scipy.signal import resample_poly


RATE = 32000
AUDIO = Path(__file__).resolve().parents[1] / "audio"
VSCO_REVISION = "440300901dfe9275fd84e0b7763af1f8443ae62e"
VSCO_SOURCE = f"https://raw.githubusercontent.com/sgossner/VSCO-2-CE/{VSCO_REVISION}/"

# The pitches are the recorded MIDI notes (the sample library labels MIDI 60 as C3).
SAMPLES = {
    "cello_short": [(50, "Strings/Cello Section/spic/spic_D2_v2_RR{}.wav", 2),
                    (67, "Strings/Cello Section/spic/spic_G3_v2_RR{}.wav", 2)],
    "cello": [(50, "Strings/Cello Section/susvib/susvib_D2_v3_1.wav", 1),
              (67, "Strings/Cello Section/susvib/susvib_G3_v3_1.wav", 1)],
    "violin_short": [(69, "Strings/Violin Section/Spic/VlnEns_Spic_A3_v2_rr{}.wav", 2),
                     (76, "Strings/Violin Section/Spic/VlnEns_Spic_E4_v2_rr{}.wav", 2),
                     (86, "Strings/Violin Section/Spic/VlnEns_Spic_D5_v2_rr{}.wav", 2)],
    "violin": [(76, "Strings/Violin Section/susVib/VlnEns_susVib_E4_v2.wav", 1),
               (86, "Strings/Violin Section/susVib/VlnEns_susVib_D5_v2.wav", 1)],
    "horn_short": [(60, "Brass/F Horn/stac/MOHorn_stac_C3_v3_rr{}.wav", 2),
                   (74, "Brass/F Horn/stac/MOHorn_stac_D4_v3_rr{}.wav", 2)],
    "horn": [(57, "Brass/F Horn/sus/MOHorn_sus_A2_v3_1.wav", 1),
             (60, "Brass/F Horn/sus/MOHorn_sus_C3_v4_1.wav", 1)],
    "trombone": [(39, "Brass/Tenor Trombone/sus/tenortbn_sus_D#1_v3_1.wav", 1),
                 (60, "Brass/Tenor Trombone/sus/tenortbn_sus_C3_v3_1.wav", 1),
                 (65, "Brass/Tenor Trombone/sus/tenortbn_sus_F2_v3_1.wav", 1)],
    "bass_drum": [(0, "Percussion/BDrumNewhit_v6_rr{}_Sum.wav", 2)],
    "timpani": [(0, "Percussion/Timpani/Timpani2_Hit_v4_rr{}_Sum.wav", 2)],
    "high_timpani": [(0, "Percussion/Timpani/Timpani4_Hit_v4_rr{}_Sum.wav", 2)],
    "snare": [(0, "Percussion/Snare2-HitSN_v7_rr{}_Sum.wav", 2)],
    "wood": [(0, "Percussion/LogDrumLo_MedM_v3_rr{}_Sum.wav", 2)],
    "crash": [(0, "Percussion/cymbal-crash1_ff_rr1.wav", 1)],
}

DM = (38, 53, 57, 62)
BB = (34, 53, 58, 62)
GM = (43, 55, 58, 62)
A = (45, 52, 57, 61)
F = (41, 53, 57, 60)
C = (36, 52, 55, 60)
EB = (39, 51, 55, 58)
DB = (37, 53, 56, 61)
EM = (40, 55, 58, 62)

BATTLE_HARMONY = (
    DM, BB, GM, A, DM, BB, EB, A,
    F, C, GM, BB, F, C, EB, A,
    DM, BB, GM, A, DM, EB, BB, A,
)
# Beat, note, length. Short responses leave room for the brass and percussion.
BATTLE_THEME = (
    ((0, 74, 1.27), (1.5, 69, .42), (2, 70, .44), (2.75, 72, .46), (3.45, 74, .48)),
    ((0, 77, 1.65), (2, 74, .7), (3, 70, .69)),
    ((0, 79, .84), (1, 77, .44), (1.5, 74, .68), (2.5, 70, 1.25)),
    ((0, 76, 1.24), (1.5, 73, .67), (2.5, 69, .71), (3.5, 73, .43)),
    ((0, 74, .85), (1, 77, .45), (1.5, 81, .7), (2.5, 79, 1.3)),
    ((0, 77, .8), (1, 74, .68), (2, 70, .8), (3, 74, .76)),
    ((0, 75, 1.55), (1.75, 79, .68), (2.5, 77, .42), (3.25, 75, .60)),
    ((0, 76, 1.45), (1.5, 73, .84), (2.5, 69, 1.23)),
)
BATTLE_BRIDGE = (
    ((.5, 77, .86), (1.5, 81, .78), (2.5, 84, 1.28)),
    ((0, 83, .68), (1, 79, .68), (2, 76, 1.72)),
    ((0, 74, .87), (1, 79, .53), (2, 82, 1.81)),
    ((0, 81, .68), (1, 77, .72), (2, 74, .62), (3, 70, .78)),
    ((0, 77, .82), (1, 81, .67), (2, 84, .66), (3, 86, .86)),
    ((0, 84, 1.56), (1.75, 79, .68), (2.75, 76, 1.09)),
    ((0, 75, 1.64), (2, 79, .65), (3, 82, .72)),
    ((0, 81, 1.14), (1.5, 76, .64), (2.5, 73, 1.15)),
)
CLIMAX_HARMONY = (
    DM, EB, DB, A, DM, EB, EM, A,
    BB, GM, DM, A, EB, DB, EM, A,
    DM, EB, DB, A, GM, EB, BB, A,
)
CLIMAX_THEME = (
    ((0, 86, 1.4), (1.5, 85, .36), (2, 86, 1.38)),
    ((0, 87, .87), (1, 82, .79), (2, 79, .78), (3, 82, .44)),
    ((0, 85, 1.8), (2, 80, .41), (2.5, 77, .84)),
    ((0, 76, .91), (1, 81, .85), (2, 85, 1.34)),
    ((0, 86, .91), (1, 89, .78), (2, 93, 1.4)),
    ((0, 91, .88), (1, 87, .7), (2, 82, 1.44)),
    ((0, 88, .9), (1, 86, .57), (2, 82, .8), (3, 79, .43)),
    ((0, 81, 1.02), (1.25, 76, .63), (2, 85, 1.43)),
)
CLIMAX_BRIDGE = (
    ((0, 82, 1.85), (2, 86, 1.38)), ((0, 91, 1.83), (2, 89, 1.36)),
    ((0, 86, 1.7), (2, 81, 1.41)), ((0, 85, 1.4), (1.5, 81, .4), (2, 76, 1.43)),
    ((0, 87, 1.5), (1.5, 89, .36), (2, 91, 1.35)), ((0, 92, 1.87), (2, 89, 1.38)),
    ((0, 88, 1.2), (1.25, 86, .61), (2, 82, 1.4)), ((0, 81, 1.8), (2, 85, 1.43)),
)


@lru_cache(maxsize=None)
def load_sample(path):
    rate, pcm = wavfile.read(path)
    sound = pcm.astype(np.float64)
    if sound.ndim == 2:
        sound = sound.mean(axis=1)
    peak = np.max(np.abs(sound))
    onset = np.flatnonzero(np.abs(sound) >= peak * .015)[0]
    sound = sound[max(0, onset - rate // 220):] / peak
    divisor = gcd(rate, RATE)
    return resample_poly(sound, RATE // divisor, rate // divisor)


class Score:
    def __init__(self, library, bpm, bars, meter):
        self.library = library
        self.second_per_beat = 60.0 / bpm
        self.frames = round(RATE * bars * meter * self.second_per_beat)
        self.dry = np.zeros((self.frames, 2))
        self.rng = np.random.default_rng(1320 + bpm)

    def play(self, instrument, beat, pitch, length, volume, pan=0.0):
        root, pattern, variants = min(SAMPLES[instrument], key=lambda sample: abs(sample[0] - pitch))
        source = load_sample(self.library / pattern.format(self.rng.integers(1, variants + 1)))
        ratio = 2 ** ((pitch - root + self.rng.uniform(-.027, .027)) / 12)
        duration = min((len(source) - 1) / ratio / RATE, length * self.second_per_beat + .06)
        frames = np.arange(round(duration * RATE))
        sound = np.interp(frames * ratio, np.arange(len(source)), source)
        attack = np.minimum(frames / (RATE * .006), 1.0)
        release = np.minimum((len(frames) - frames - 1) / (RATE * .052), 1.0)
        venue = np.sqrt(np.array([1.0 - pan, 1.0 + pan]) * .5)
        seconds = max(0.0, beat * self.second_per_beat + self.rng.uniform(-.008, .008))
        destination = (round(seconds * RATE) + frames) % self.frames
        self.dry[destination] += (sound * attack * release * volume)[:, None] * venue

    def save(self, filename):
        mix = self.dry.copy()
        for delay, gain in ((.028, .17), (.042, .12), (.073, .16), (.119, .12), (.181, .09), (.286, .065), (.442, .034)):
            mix += np.roll(self.dry[:, ::-1], round(delay * RATE), axis=0) * gain
        mix = np.tanh(mix * 2.8)
        pcm = np.round(mix * (.87 * 32767 / np.max(np.abs(mix)))).astype("<i2")
        wavfile.write(AUDIO / filename, RATE, pcm)


def battle(library):
    score = Score(library, 148, len(BATTLE_HARMONY), 4)
    for bar, chord in enumerate(BATTLE_HARMONY):
        beat = bar * 4
        theme = BATTLE_BRIDGE if 8 <= bar < 16 else BATTLE_THEME
        root, third, fifth, high = chord
        score.play("cello", beat, root, 3.9, .18, -.19)
        for offset, note in ((0, root + 12), (.5, root + 12), (.75, fifth), (1.25, third),
                             (1.5, root + 12), (2, fifth), (2.5, root + 12), (3, high), (3.5, fifth), (3.75, third)):
            score.play("cello_short", beat + offset, note, .24, .20 if offset in (0, 2, 3) else .125, -.32)
        for eighth in range(8):
            note = (high + 12, fifth + 12, high + 12, third + 12)[(eighth + bar % 2) % 4]
            score.play("violin_short", beat + eighth * .5 + .25, note, .24, .094 if eighth % 2 == 0 else .060, .49)
        for offset, pitch, length in theme[bar % 8]:
            bridge = theme is BATTLE_BRIDGE
            score.play("horn", beat + offset, pitch - 12, length, .17 if bridge else .32, -.12)
            score.play("violin", beat + offset + .023, pitch, length,
                       .32 if bridge else (.18 if bar >= 16 else .119), .20)
        for hit in (0, 1.5, 2.75) if bar % 2 == 0 else (0, 2, 3.5):
            score.play("bass_drum", beat + hit, 0, .85, .45 if hit == 0 else .28, -.03)
        for hit in (1, 3, 3.75) if bar % 4 == 3 else (1, 3):
            score.play("snare", beat + hit, 0, .62, .18 if hit == 3.75 else .27, .16)
        if bar % 2 == 0:
            score.play("timpani", beat + 2.5, 0, 1.42, .20, -.17)
        if bar % 4 == 0:
            score.play("crash", beat, 0, 4.0, .20, .40)
            score.play("horn_short", beat, high, .7, .23, .05)
        if bar % 4 == 3:
            for hit in (3.25, 3.5, 3.75):
                score.play("wood", beat + hit, hit - 3.25, .6, .16, -.37)
    score.save("finale_battle.wav")


def climax(library):
    score = Score(library, 162, len(CLIMAX_HARMONY), 3.5)
    for bar, chord in enumerate(CLIMAX_HARMONY):
        beat = bar * 3.5
        theme = CLIMAX_BRIDGE if 8 <= bar < 16 else CLIMAX_THEME
        root, third, fifth, high = chord
        score.play("cello", beat, root, 3.45, .22, -.14)
        score.play("trombone", beat, root + 12, 1.70, .31, -.05)
        score.play("trombone", beat + 2, fifth, 1.45, .23, .19)
        for index, note in enumerate((root + 12, fifth, root + 12, third, high, fifth, third)):
            offset = index * .5
            score.play("cello_short", beat + offset, note, .37, .25 if index in (0, 2, 4) else .15, -.31)
            score.play("violin_short", beat + offset + .25, high + 12 if index % 2 == 0 else fifth + 12, .22, .128, .38)
        for offset, pitch, length in theme[bar % 8]:
            score.play("violin", beat + offset, pitch, length, .31, .23)
            score.play("horn", beat + offset + .024, pitch - 24, length, .27 if bar >= 16 else .19, -.19)
        for offset in (0, 1.5, 2.5):
            score.play("bass_drum", beat + offset, -2, 1.15, .55 if offset == 0 else .33, .0)
        for offset, drum, volume in ((.5, "timpani", .29), (1, "snare", .26),
                                      (2, "high_timpani", .34), (3, "snare", .27), (3.25, "wood", .20)):
            score.play(drum, beat + offset, 0, 1.0, volume, -.22 if offset < 2 else .20)
        if bar % 4 == 0:
            score.play("horn_short", beat, high - 4, .58, .25, .07)
            score.play("crash", beat, -2, 4.5, .28, .36)
        if bar % 4 == 3:
            for offset in (2.75, 3.0, 3.25):
                score.play("high_timpani", beat + offset, -2 + 5 * (offset - 2.75), .91, .29, -.19)
    score.save("finale_climax.wav")


def ensure_samples(library, instruments, download):
    for instrument in instruments:
        entries = SAMPLES[instrument]
        for _, pattern, variants in entries:
            for variant in range(1, variants + 1):
                name = pattern.format(variant)
                target = library / name
                if not target.is_file() and download:
                    target.parent.mkdir(parents=True, exist_ok=True)
                    urlretrieve(VSCO_SOURCE + quote(name), target)
                if not target.is_file():
                    raise FileNotFoundError(f"Campione mancante: {target}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("samples", type=Path, help="directory della libreria VSCO 2 CE")
    parser.add_argument("--download", action="store_true", help="scarica i campioni dai sorgenti CC0")
    args = parser.parse_args()
    try:
        ensure_samples(args.samples, SAMPLES, args.download)
    except FileNotFoundError as error:
        parser.error(str(error))
    battle(args.samples)
    climax(args.samples)


if __name__ == "__main__":
    main()
