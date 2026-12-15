#!/usr/bin/env python3
"""Build a Windows x64 ZIP from the Godot export preset."""
import argparse
from pathlib import Path
import shutil
import struct
import subprocess
import tempfile
import zipfile

PROJECT = Path(__file__).resolve().parents[1]
PACKAGE = "GhostMeetsGirl"
MOBILE_PREVIEW = "Prova layout mobile.cmd"
NOTICE = PROJECT / "data" / "AVVISO-FANGAME.txt"
FILES = (
    (NOTICE, NOTICE.name),
    (PROJECT.parent / "downloads" / MOBILE_PREVIEW, MOBILE_PREVIEW),
    (PROJECT.parent / "docs" / "FONTI_LORE.md", "Fonti-narrative.md"),
    (PROJECT / "licenses" / "Godot-LICENSE.txt", "licenses/Godot-LICENSE.txt"),
    (PROJECT / "licenses" / "Godot-COPYRIGHT.txt", "licenses/Godot-COPYRIGHT.txt"),
    (PROJECT / "licenses" / "Tabler-Icons.txt", "licenses/Tabler-Icons.txt"),
    (PROJECT / "fonts" / "LICENSE.txt", "licenses/Noto-LICENSE.txt"),
    (PROJECT / "fonts" / "DejaVu-LICENSE.txt", "licenses/DejaVu-LICENSE.txt"),
    (PROJECT / "audio" / "midi" / "shiranui.mid", "MIDI/shiranui.mid"),
    (PROJECT / "audio" / "midi" / "shiranui_crisis.mid", "MIDI/shiranui_crisis.mid"),
)
QUICK_START = """Ghost Meets Girl — Il patto dell’alba

Estrai tutta la cartella e apri GhostMeetsGirl.exe.
GhostMeetsGirl.pck deve trovarsi accanto all’eseguibile.

Nuova campagna apre il prologo illustrato. Puoi saltarlo da qualsiasi tavola.
Nel capitolo I segui i primi tre ordini in oro, poi guida tu la difesa.
Dal menu di battaglia puoi saltare al capitolo successivo.
Al primo clic su un’unità, blu indica il movimento e rosso la portata d’attacco.
Durante la scelta del tragitto, il tratteggio grigio indica le caselle invalicabili.
Riclicca l’unità o falla muovere per aprire le azioni.
Attendi esaurisce l’unità scelta. Seleziona un altro alleato per continuare.
Annulla movimento ripristina l’ultimo tragitto prima dell’azione.
Nei tutorial il riquadro dorato suggerisce la prossima azione.
Un comando valido diverso da quello suggerito passa al gioco libero.
Seleziona un bersaglio per vedere l’anteprima in basso.
Riclicca la stessa casella o premi Invio per confermare.
Esc o clic destro annulla l’anteprima.
E conclude la fase. Spazio fa avanzare i dialoghi o salta le scene di battaglia.
Usa la rotella per lo zoom, il tasto centrale per spostare la mappa e Home per la vista d’insieme.
F11 attiva o disattiva lo schermo intero.
Prova layout mobile.cmd apre una finestra verticale 20:9 ridimensionabile.
Su un desktop a 3840×2160 lo schermo intero usa il 4K nativo.
Opzioni → Effetti grafici permette di scegliere Standard o Ultra.
Con il controller usa la croce o la levetta sinistra, il tasto in basso per confermare e quello a destra per tornare indietro.
In mira, croce e levetta scorrono i bersagli colpibili. Seleziona il nome in evidenza e poi conferma.
In battaglia la levetta destra sposta la camera. I dorsali regolano lo zoom. Apri Opzioni → Schermo per scegliere il monitor.
I due arrangiamenti Shiranui sono disponibili nella cartella MIDI.

Origine delle illustrazioni e licenze nei file inclusi.
"""


def write_source_zip(output):
    root = PROJECT.parent
    tracked = subprocess.check_output(
        ["git", "-C", str(root), "ls-files", "-z", "--",
         "remake", "docs/FONTI_LORE.md", f"downloads/{MOBILE_PREVIEW}"]
    )
    with zipfile.ZipFile(output, "w", zipfile.ZIP_DEFLATED, compresslevel=5) as archive:
        for name in tracked.decode("utf-8").split("\0"):
            if name and not name.startswith("remake/exports/"):
                archive.write(root / name, name)



def verify_windows_template(executable: Path):
    with executable.open("rb") as binary:
        if binary.read(2) != b"MZ":
            raise ValueError("L’eseguibile esportato non è un binario Windows")
        binary.seek(0x3C)
        offset, = struct.unpack("<I", binary.read(4))
        binary.seek(offset)
        if binary.read(6) != b"PE\0\0\x64\x86":
            raise ValueError("L’esportazione non è Windows x64")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=shutil.which("godot") or "godot")
    parser.add_argument("--output", type=Path)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--source-only", action="store_true", help="esporta il progetto Godot in uno ZIP")
    mode.add_argument("--include-source", action="store_true", help="includi lo ZIP sorgente nel pacchetto Windows")
    args = parser.parse_args()
    filename = f"{PACKAGE}-Source.zip" if args.source_only else f"{PACKAGE}-Windows-x64.zip"
    output = (args.output or PROJECT / "exports" / filename).resolve()
    output.parent.mkdir(parents=True, exist_ok=True)
    if args.source_only:
        with tempfile.TemporaryDirectory(dir=output.parent) as temp:
            candidate = Path(temp) / output.name
            write_source_zip(candidate)
            candidate.replace(output)
        print(output)
        return
    executable = [args.godot, "--headless", "--path", str(PROJECT)]
    with tempfile.TemporaryDirectory(prefix="eldoria-export-", dir=output.parent) as temp:
        stage = Path(temp)
        exe = stage / f"{PACKAGE}.exe"
        pck = stage / f"{PACKAGE}.pck"
        subprocess.run(executable + ["--editor", "--import", "--quit"], check=True)
        subprocess.run(executable + ["--export-release", "Windows Desktop", str(exe)], check=True)
        verify_windows_template(exe)
        with pck.open("rb") as archive:
            if archive.read(4) != b"GDPC":
                raise ValueError("Archivio dati Godot non valido")
        candidate = stage / output.name
        source = stage / f"{PACKAGE}-Source.zip"
        if args.include_source:
            write_source_zip(source)
        with zipfile.ZipFile(candidate, "w", zipfile.ZIP_DEFLATED, compresslevel=5) as archive:
            for path, name in [(exe, exe.name), (pck, pck.name), *FILES]:
                archive.write(path, f"{PACKAGE}/{name}")
            if args.include_source:
                archive.write(source, f"{PACKAGE}/Sorgenti/{source.name}")
            provenance = (PROJECT / "ASSET_SOURCES.md").read_text(encoding="utf-8")
            provenance = provenance.replace("../docs/FONTI_LORE.md", "Fonti-narrative.md")
            archive.writestr(f"{PACKAGE}/Provenienza-asset.md", provenance)
            archive.writestr(f"{PACKAGE}/LEGGIMI.txt", QUICK_START + "\n" + NOTICE.read_text(encoding="utf-8"))
        with zipfile.ZipFile(candidate) as archive:
            if item := archive.testzip():
                raise ValueError(f"Archivio danneggiato: {item}")
        candidate.replace(output)
    print(output)


if __name__ == "__main__":
    main()
