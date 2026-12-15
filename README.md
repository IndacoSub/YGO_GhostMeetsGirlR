# Ghost Meets Girl — Il patto dell’alba (Remake)

**Fangame gratuito e non-ufficiale.** Progetto indipendente, senza affiliazione con KONAMI né approvazione o sponsorizzazione da parte dell'azienda. [Avviso completo](data/AVVISO-FANGAME.txt).

*Ghost Meets Girl — Il patto dell’alba* è un gioco tattico a turni 2D ambientato nell'universo narrativo di Yu-Gi-Oh!. La campagna si sviluppa in dieci capitoli e racconta le origini del conflitto tra Mayakashi e Shiranui, gli archetipi coinvolti e le ragioni che spingono quattro difensori a proteggere il santuario.

>**AI-assisted development.** L'intelligenza artificiale è stata utilizzata per la realizzazione del progetto nel suo complesso, contribuendo alla scrittura e alla revisione del codice, degli strumenti e della documentazione, alla creazione dei dialoghi, alla generazione degli asset visivi, compresi quelli derivati da artwork ufficiali di KONAMI, e alla composizione della musica e alla realizzazione degli effetti visivi.

## Canon?

**Canonicità e contenuti originali.**

La storia combina elementi e riferimenti tratti dal lore ufficiale di Yu-Gi-Oh! con personaggi, dialoghi, eventi e sviluppi narrativi originali, creati appositamente per il gioco.

I contenuti originali non fanno parte della continuity ufficiale.

## Giocare

### Download

**Windows 10/11 — x64**

[Scarica Ghost Meets Girl 0.15.2](downloads/GhostMeetsGirl-0.15.2-Windows-x64.zip) — build realizzata con l'ausilio di Codex AI.

Estrai interamente lo ZIP e avvia `GhostMeetsGirl.exe`. Il file `GhostMeetsGirl.pck` deve rimanere nella stessa cartella dell'eseguibile.

I salvataggi vengono conservati nella cartella utente **Ghost Meets Girl Remake**.

### Controlli

Il gioco supporta mouse e tastiera e controller.

- **Mouse:** clicca sulle unità, sulle caselle e sui comandi per interagire.
- **Tastiera:** usa le frecce per navigare, Invio per confermare ed Esc per annullare o tornare indietro.
- **Controller:** usa la croce direzionale o la levetta sinistra per navigare. I pulsanti frontali gestiscono conferma, annullamento, selezione dei bersagli e avanzamento delle fasi.

La configurazione dei pulsanti viene adattata al controller rilevato.

### Grafica e visualizzazione

Il gioco utilizza il renderer Compatibility di Godot.

- **F11:** attiva o disattiva lo schermo intero.
- **Opzioni → Schermo:** permette di scegliere il monitor.
- **Opzioni → Effetti grafici:** permette di selezionare la qualità Standard o Ultra.
- **Saturazione del campo:** regola l'intensità dei colori di terreno, acqua, meteo e scenografia.
- **Riduci animazioni e attese:** abbrevia le scene e ferma il movimento ambientale.

La modalità Ultra abilita riflessi, effetti meteorologici e transizioni tra materiali. Standard utilizza effetti più leggeri.

Il gioco supporta anche risoluzioni 4K. Su un desktop a 3840×2160 è possibile utilizzare F11 per giocare a schermo intero.

### Campagna

La storia è composta da dieci capitoli, ciascuno con ambientazioni, meccaniche e situazioni tattiche specifiche.

È possibile utilizzare **Salta capitolo** durante i dialoghi e dal menu di battaglia, fino al capitolo IX. La funzione porta alla missione successiva mantenendo la difficoltà e le scelte già registrate nella campagna.

---

## Prova Android

È disponibile una versione di prova per Android con interfaccia verticale adattiva.

[Scarica l'APK Android arm64 — Debug](downloads/GhostMeetsGirl-0.15.2-Android-arm64-debug.apk)

L'interfaccia dispone le informazioni sopra il campo di battaglia e i comandi nella parte inferiore dello schermo. Si adatta alle proporzioni del display e rispetta l'area sicura comunicata dal sistema operativo.

I controlli touch permettono di:
- Toccare una casella per selezionarla.
- Trascinare la mappa per spostare la visuale.
- Avvicinare o allontanare due dita per regolare lo zoom.

L'APK utilizza la modalità grafica Standard come impostazione iniziale.

---

## Sviluppare

Il progetto utilizza **Godot 4.7.2 Standard**.

Apri `remake/project.godot` nell'editor Godot per caricare il progetto.

### Requisiti

- Godot 4.7.2 Standard.
- Template ufficiali di esportazione Godot 4.7.2 per le build.
- Python 3 per gli strumenti di packaging.
- Android SDK, JDK e template Android 4.7.2 per l'esportazione Android.

### Verifiche

Dalla radice del repository:

```sh
godot --headless --path remake --editor --import --quit
godot --headless --path remake --script tests/run.gd
godot --headless --path remake --script tests/ui_flow.gd
```

Per avviare il gioco dall'editor o dalla riga di comando:

```sh
godot --path remake
```

### Esportazione Windows

Con i template ufficiali installati, il preset **Windows Desktop** permette di esportare il gioco.

Per generare automaticamente l'eseguibile e il pacchetto di distribuzione:

```sh
python3 remake/tools/package_windows.py
```

I file generati vengono raccolti in `remake/exports/`.

### Codice sorgente

[Scarica il pacchetto sorgente](downloads/GhostMeetsGirl-0.15.2-Source.zip).

Il pacchetto contiene il progetto Godot, gli script, i dati, gli asset utilizzati dal remake, gli strumenti di sviluppo e le note di provenienza.

Per generare l'archivio sorgente direttamente dal checkout:

```sh
python3 remake/tools/package_windows.py --source-only --output GhostMeetsGirl-Source.zip
```

Per includere anche il sorgente nel pacchetto Windows:

```sh
python3 remake/tools/package_windows.py --include-source
```

### Esportazione Android

Per generare un APK arm64 firmato con la chiave di debug:

```sh
python3 remake/tools/package_android.py
```

Per una release firmata, utilizza `--release` e configura le variabili d'ambiente:

- `GODOT_ANDROID_KEYSTORE_RELEASE_PATH`
- `GODOT_ANDROID_KEYSTORE_RELEASE_USER`
- `GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD`

Per aggiornare un'installazione esistente è necessario mantenere lo stesso keystore e lo stesso alias.

Consulta la [documentazione ufficiale di esportazione Android di Godot](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_android.html).

---

## Documentazione

- [Provenienza degli asset](ASSET_SOURCES.md) — fonti e informazioni sugli artwork utilizzati.
- [Fonti narrative](FONTI_LORE.md) — riferimenti e fonti dell'ambientazione.
- [Istruzioni per gli agenti](AGENTS.md) — convenzioni e indicazioni per lo sviluppo.
- [Avviso fangame](data/AVVISO-FANGAME.txt) — informazioni legali e disclaimer.

## Licenza

Il codice sorgente originale del remake è distribuito con [licenza ISC](LICENSE).

I componenti di terze parti restano soggetti alle rispettive licenze, mentre gli artwork di Yu-Gi-Oh! e le relative opere derivate restano soggetti ai diritti dei rispettivi titolari.