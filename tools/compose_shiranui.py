#!/usr/bin/env python3
"""Render the two Shiranui scores to WAV and editable General MIDI."""

import argparse
from collections import defaultdict
from dataclasses import dataclass
from pathlib import Path
from struct import pack

from compose_battle_finale import AUDIO, Score, ensure_samples


AM = (45, 52, 57, 60, 64)
F = (41, 53, 57, 60, 64)
DM = (38, 50, 53, 57, 62)
E7 = (40, 52, 56, 59, 62)
C = (36, 52, 55, 60, 64)
G = (43, 50, 55, 59, 62)
BB = (46, 53, 58, 62, 65)
HARMONY = (
    AM, F, DM, E7, AM, C, DM, E7,
    F, C, G, AM, F, DM, BB, E7,
    AM, F, DM, E7, C, F, DM, E7,
)

# Offset, MIDI pitch, length in beats. The opening A–C–D–E comes from the earlier score.
THEME = (
    ((0, 69, 1.18), (1.25, 72, .62), (2, 74, .6), (2.75, 76, 1.1)),
    ((0, 77, 1.74), (2, 76, .68), (3, 72, .78)),
    ((0.5, 74, 1.14), (1.75, 77, .63), (2.5, 81, 1.34)),
    ((0, 79, .78), (1, 76, .64), (2, 68, 1.66)),
    ((0, 69, 1.18), (1.25, 72, .62), (2, 74, .47), (2.5, 76, 1.35)),
    ((.5, 79, 1.33), (2, 76, .76), (3, 72, .8)),
    ((0, 74, .89), (1, 77, 1.36), (2.5, 76, .49), (3, 74, .85)),
    ((0, 71, 1.68), (2.25, 68, .68), (3, 69, .78)),
)
BRIDGE = (
    ((.5, 72, 1.27), (2, 76, .69), (3, 79, .81)),
    ((0, 81, 1.7), (2, 79, 1.72)),
    ((0, 74, 1.56), (1.75, 71, .67), (2.5, 74, 1.17)),
    ((0, 76, 2.45), (3, 72, .72)),
    ((0, 77, 1.22), (1.5, 76, .55), (2.25, 72, 1.5)),
    ((.5, 74, .88), (1.5, 77, .84), (2.5, 81, 1.37)),
    ((0, 82, 1.57), (1.75, 81, .61), (2.5, 77, 1.33)),
    ((0, 76, 1.81), (2.25, 71, .67), (3, 68, .81)),
)

# Name, GM program (None uses channel 10), mix level and stereo position.
PARTS = {
    "cello": ("Violoncelli", 42, .20, -.22),
    "cello_short": ("Violoncelli spiccato", 42, .20, -.28),
    "violin": ("Violini", 48, .24, .26),
    "violin_short": ("Violini spiccato", 48, .11, .38),
    "horn": ("Corni", 60, .28, -.06),
    "horn_short": ("Corni staccato", 60, .23, .05),
    "trombone": ("Tromboni", 57, .15, -.15),
    "timpani": ("Timpani", 47, .24, -.25),
    "bass_drum": ("Gran cassa", None, .29, -.02),
    "snare": ("Rullante", None, .16, .20),
    "crash": ("Piatto sospeso", None, .16, .32),
}
PERCUSSION = {"bass_drum": 36, "snare": 38, "crash": 49}
TICKS = 480


@dataclass(frozen=True)
class Note:
    part: str
    beat: float
    pitch: int
    duration: float
    velocity: int


def arrange(crisis):
    notes = []
    for bar, chord in enumerate(HARMONY):
        beat = bar * 4
        root, bass, low, middle, high = chord
        bridge = 8 <= bar < 16
        strong = crisis or bar >= 16

        def place(part, offset, pitch, duration, velocity):
            notes.append(Note(part, beat + offset, pitch, duration, velocity))

        place("cello", 0, root, 3.94, 62 if bridge and not crisis else 77)
        place("cello", .12, bass, 3.76, 47)
        place("violin", .1, middle, 3.65, 40 if strong else 49)
        if not bridge or crisis:
            figure = ((0, root + 12), (.75, bass), (1.5, low), (2, root + 12), (2.75, bass), (3.5, middle))
            for offset, pitch in figure:
                place("cello_short", offset, pitch, .31, 82 if offset in (0, 2) else 57)
        if strong:
            for offset, pitch in ((.5, high + 12), (1.5, middle + 12), (2.5, high + 12), (3.5, low + 12)):
                place("violin_short", offset, pitch, .29, 61 if crisis else 49)
        else:
            place("cello", 2, low, 1.86, 54)

        for offset, pitch, duration in (BRIDGE if bridge else THEME)[bar % 8]:
            if bridge and not crisis:
                place("violin", offset, pitch, duration, 83)
                if offset == 0:
                    place("horn", offset, pitch - 12, duration, 51)
            else:
                place("horn", offset, pitch - 12, duration, 90 if strong else 80)
                if strong or offset >= 2.5:
                    place("violin", offset + .021, pitch, duration - .02, 75 if strong else 58)

        if strong:
            place("trombone", 0, root + 12, 1.44, 80 if crisis else 61)
            if bar % 2:
                place("horn_short", 3.5, high, .36, 72)
        if not bridge or crisis:
            accents = (0, 1.5, 2.75) if crisis else ((0, 2.5) if bar % 2 == 0 else (0,))
            for offset in accents:
                place("bass_drum", offset, 36, .86, 80 if offset == 0 else 61)
            if bar % 2 or crisis:
                place("timpani", 2.5, root + 12, 1.25, 73 if crisis else 56)
            if strong:
                place("snare", 1.5, 38, .68, 66)
                place("snare", 3, 38, .69, 72)
        if bar in (0, 16, 20):
            place("crash", 0, 49, 3.0, 67 if strong else 48)
    return notes


def variable_length(value):
    digits = [value & 127]
    value >>= 7
    while value:
        digits.insert(0, (value & 127) | 128)
        value >>= 7
    return bytes(digits)


def meta(kind, content):
    return bytes((255, kind)) + variable_length(len(content)) + content


def midi_track(events, end):
    payload = bytearray()
    previous = 0
    for tick, priority, message in sorted(events):
        payload += variable_length(tick - previous) + message
        previous = tick
    payload += variable_length(max(0, end - previous)) + b"\xff\x2f\x00"
    return b"MTrk" + pack(">I", len(payload)) + payload


def save_midi(path, notes, bpm):
    end = len(HARMONY) * 4 * TICKS
    grouped = defaultdict(list)
    channels = [0, 1, 2, 3, 4, 5, 6, 7]
    for part, (_, program, _, pan) in PARTS.items():
        channel = 9 if program is None else channels.pop(0)
        grouped[part] = (channel, [(0, 0, meta(3, PARTS[part][0].encode("ascii")))])
        if program is not None:
            grouped[part][1].extend([
                (0, 0, bytes((0xC0 + channel, program))),
                (0, 0, bytes((0xB0 + channel, 10, round(63.5 * (pan + 1))))),
            ])
    for note in notes:
        channel, events = grouped[note.part]
        start = round(note.beat * TICKS)
        stop = round((note.beat + note.duration) * TICKS)
        events.extend([(start, 2, bytes((0x90 + channel, note.pitch, note.velocity))),
                       (stop, 1, bytes((0x80 + channel, note.pitch, 0)))])
    conductor = midi_track([
        (0, 0, meta(3, b"Shiranui")),
        (0, 0, meta(0x51, round(60_000_000 / bpm).to_bytes(3, "big"))),
        (0, 0, meta(0x58, bytes((4, 2, 24, 8)))),
        (0, 0, meta(0x59, bytes((0, 1)))),
        (0, 0, meta(6, b"LOOP_START")),
        (end, 0, meta(6, b"LOOP_END")),
    ], end)
    tracks = [conductor, *(midi_track(events, end) for _, events in grouped.values() if len(events) > 3)]
    path.write_bytes(b"MThd" + pack(">IHHH", 6, 1, len(tracks), TICKS) + b"".join(tracks))


def render(library, name, bpm, crisis):
    notes = arrange(crisis)
    score = Score(library, bpm, len(HARMONY), 4)
    for note in notes:
        _, _, volume, pan = PARTS[note.part]
        pitch = 0 if note.part in PERCUSSION else note.pitch
        if note.part == "timpani":
            pitch -= 52
        score.play(note.part, note.beat, pitch, note.duration, volume * note.velocity / 90, pan)
    score.save(name + ".wav")
    midi = AUDIO / "midi"
    midi.mkdir(exist_ok=True)
    save_midi(midi / (name + ".mid"), notes, bpm)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("samples", type=Path, help="directory della libreria VSCO 2 CE")
    parser.add_argument("--download", action="store_true", help="scarica i campioni dai sorgenti CC0")
    args = parser.parse_args()
    ensure_samples(args.samples, PARTS, args.download)
    render(args.samples, "shiranui", 126, False)
    render(args.samples, "shiranui_crisis", 154, True)


if __name__ == "__main__":
    main()
