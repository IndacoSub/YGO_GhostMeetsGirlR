# Provenienza di immagini e audio

## Remake

| Risorsa | Provenienza | Uso |
| --- | --- | --- |
| `remake/art/prologue/river.png` | Illustrazione originale ImageGen di fiume, santuario e lanterne. | Sfondo del menu e tavole del prologo |
| `remake/art/prologue/village.png`, `shrine.png`, `moon.png` | Tavole originali ImageGen. Il precedente trittico è stato fornito come riferimento visivo per composizione e palette. | Villaggio, spadaccino al santuario e mondo degli spiriti |
| `remake/art/prologue/forge.png`, `vigil.png` | Tavole originali ImageGen basate sulla tavola originale `shrine.png` come riferimento di paesaggio e stile. | Forgia di Smith e lanterna al portale |
| `remake/art/battle/terrain/materials.png` | Diciotto materiali originali ImageGen. La radura della versione 0.6 è il riferimento di stile. `remake/tools/pack_field_art.py` assembla i tre fogli sorgente e prepara le texture periodiche. | Materiali delle dieci mappe |
| `remake/art/battle/terrain/landmarks.png` | Scenografia originale ImageGen, con `scenery.png` come riferimento stilistico. | Albero verde, bambù, giunchi, lanterne di carta, memoriale, cristalli |
| `remake/art/battle/shrine_gate.png` | Originale ImageGen, costruito con il terreno della versione 0.2 come riferimento visivo. | Portale del santuario nei capitoli I e IV |
| `remake/scripts/ui/field_*.gdshader*`, `scenery.gdshader`, `form_*.gdshader` | Shader originali per acqua, riflessi, meteo, saturazione, luci, stato del terreno, portate e metamorfosi. | Campo e scene di trasformazione |
| `remake/art/battle/scenery.png` | Scenografia originale ImageGen, con il portale del santuario come riferimento di stile. `pack_sprites.gd` prepara l’atlante con l’opzione `--scenery`. | Acero, lanterna in pietra, massi e pino innevato |
| `remake/art/battle/portraits/shiranui.png` | Basato sugli artwork Konami `ShiranuiSmith.png`, `ShiranuiSpiritmaster.png`, `ShiranuiSolitaire.png`, `ShiranuiSamuraisaga.png` da `assets/cards/`. Il Fondatore vivo è interpretato a partire dalla quarta reference. | Smith, Spiritmaster, Solitaire, Fondatore |
| `remake/art/battle/portraits/protagonists.png` | Basato sugli artwork Konami `ShiranuiSquire.png`, `DakkitheGracefulMayakashi.png`, `YokotheGracefulMayakashi.png`, `YukiOnnatheIceMayakashi.png`. | Squire, Dakki, Yoko, Yuki-Onna |
| `remake/art/battle/portraits/mayakashi.png` | Basato sui ritagli Konami `OboroGurumatheWheeledMayakashi_token.png`, `TsuchigumothePoisonousMayakashi_token.png`, `TengutheWingedMayakashi_token.png`, `GashadokurotheSkeletalMayakashi_token.png`. | Oboro-Guruma, Tsuchigumo, Tengu, Gashadokuro |
| `remake/art/battle/portraits/human_forms.png` | Basato sugli artwork Konami `HajuntheWingedMayakashi.png`, `ShafutheWheeledMayakashi.png`, `YukiMusumetheIceMayakashi.png`, `ShiranuiSamurai.png`. | Hajun, Shafu, Yuki-Musume, Samurai |
| `remake/art/battle/portraits/spiritual_forms.png` | Atlante ritagliato a 600 px di altezza. I due ritratti si basano su `ShiranuiSunsaga_token.png` e `ShiranuiSpectralswordShade_token.png` di Konami. | Sunsaga e Shade |
| `remake/art/battle/sprites/spiritual_forms.png` | Due righe del remake da 132 px. Le pedine derivano dai ritratti di Sunsaga e Shade. | Sunsaga e Shade |
| `remake/art/battle/portraits/awakenings.png` e `remake/art/battle/sprites/awakenings.png` | Ritratto e pose direzionali generati con ImageGen. Squiresaga e Skillsaga si basano sui PNG Master Duel e sui ritagli Duel Links di Konami. Absolute Zero si basa sui PNG Master Duel Card artwork e Non-card. Yuki-Onna, Ritus Ultimus sviluppa il ritratto di Absolute Zero con un nucleo d’ametista, un’eclissi e venature di gelo. | Quattro forme dedicate per i capitoli VII e X |
| `remake/art/battle/portraits/shogunsaga.png` | Interpretazione ImageGen di Synthesis nel remake, con gli artwork Konami `ShiranuiSamurai.png` e `ShiranuiSamuraisaga.png` come riferimenti. | Ricordo di Shogunsaga nel capitolo II |
| `remake/art/battle/portraits/roles.png` | Figure generiche originali ImageGen. Il foglio Shiranui è stato fornito come riferimento stilistico. | Spettro, eco glaciale, sentinella, civile |
| `remake/art/battle/sprites/*.png` | Disegni pixel art ImageGen. `shiranui.png`, `protagonists.png` e `human_forms.png` usano direttamente gli artwork Konami elencati per i rispettivi ritratti. Il materiale di Octopath Traveler II fornito dall’utente ha guidato la resa dei pixel e della luce. Tengu e Gashadokuro usano direttamente `assets/cards/TengutheWingedMayakashi.png` e `assets/cards/GashadokurotheSkeletalMayakashi.png`. Gli altri sprite nominativi riprendono i rispettivi ritratti derivati. `roles.png` rappresenta ruoli originali. `pack_sprites.gd` ricava dai fogli sorgente fotogrammi a 108×132 pixel in RGB555. | Pedine direzionali sulla mappa |
| `remake/art/battle/arena/clearing.png` | Originale ImageGen, con i terreni e gli oggetti della radura come riferimenti visivi. La versione notturna è colorata dal motore. | Sfondo dall’alto nelle scene di scontro |
| Segnalini e interfaccia di battaglia | Colori di fazione, indicatori di salute, selezione e zone disegnati da Godot. | Mappa e unità |
| `remake/art/ui/prompts/*.svg` | Icone Tabler di Paweł Kuna sotto licenza MIT. Il colore del tratto è adattato per Godot. Vedi `remake/licenses/Tabler-Icons.txt`. [Sorgenti Tabler](https://github.com/tabler/tabler-icons/tree/cae62fb08778e5e8731c23903ef04e27e8fa7a9c/icons/outline) | Comandi del controller |
| `remake/fonts/Noto*.ttf` | Noto Sans e Noto Serif sotto SIL Open Font License. Vedi `remake/fonts/LICENSE.txt`. | Tipografia |
| `remake/fonts/DejaVuSansMono.ttf` | DejaVu Sans Mono 2.37 dal pacchetto Debian `fonts-dejavu-mono`. La licenza Bitstream Vera è in `remake/fonts/DejaVu-LICENSE.txt`. [DejaVu Fonts](https://dejavu-fonts.github.io/) | Frecce e simboli dell’interfaccia |
| `remake/audio/prologue.wav` | Composizione originale per il remake, sintetizzata con `remake/tools/compose_prologue.py`. | Musica del prologo |
| `remake/audio/finale.wav` | «L’alba sotto il ghiaccio». Composizione originale sintetizzata con `remake/tools/compose_finale.py` e NumPy. | Apertura del capitolo X |
| `remake/audio/finale_battle.wav` e `finale_climax.wav` | «Il primo urto» e «Il nucleo della notte». Nuove partiture originali elaborate con `remake/tools/compose_battle_finale.py`, NumPy e SciPy. Usano gli archi, gli ottoni e le percussioni registrati di VSCO 2 Community Edition, CC0 1.0. | Primo danno e risveglio di Yuki-Onna, Ritus Ultimus nel capitolo X |
| `remake/audio/shiranui.wav`, `shiranui_crisis.wav` e `remake/audio/midi/*.mid` | Arrangiamenti originali della frase Shiranui, scritti in `remake/tools/compose_shiranui.py`. I WAV usano campioni orchestrali di VSCO 2 Community Edition, CC0 1.0. I MIDI riportano le stesse parti su tracce General MIDI separate. | Battaglie Shiranui e variante di crisi |
| Altri `remake/audio/*.wav` | Composizioni ed effetti originali dell’edizione classica. I generatori audio sono in `tools/assets/`. | Musica e audio di gioco |

L’atlante `awakenings` segue l’ordine Squiresaga, Skillsaga, Absolute Zero e Yuki-Onna, Ritus Ultimus. I ritratti hanno celle da 896×896 px. Le pedine sono impacchettate con `pack_sprites.gd` a 108×132 px per direzione. [Squiresaga, galleria Master Duel e Duel Links](https://yugipedia.com/wiki/Card_Gallery:Shiranui_Squiresaga) · [Skillsaga Supremacy, galleria Master Duel e Duel Links](https://yugipedia.com/wiki/Card_Gallery:Shiranui_Skillsaga_Supremacy) · [Absolute Zero, Master Duel Non-card](https://yugipedia.com/wiki/File:YukiOnnatheAbsoluteZeroMayakashi-MADU-EN-VG-NC.png) · [Absolute Zero, Master Duel Card artwork](https://yugipedia.com/wiki/File:YukiOnnatheAbsoluteZeroMayakashi-MADU-EN-VG-artwork.png)

Per rigenerare i due brani d’azione del finale, usa `python3 remake/tools/compose_battle_finale.py /percorso/VSCO-2-CE`. Per i WAV e i MIDI degli Shiranui, usa `python3 remake/tools/compose_shiranui.py /percorso/VSCO-2-CE`. Entrambi accettano `--download` per scaricare i campioni dalla revisione fissata. [VSCO 2 CE](https://github.com/sgossner/VSCO-2-CE) · [Licenza CC0](https://github.com/sgossner/VSCO-2-CE/blob/440300901dfe9275fd84e0b7763af1f8443ae62e/LICENSE)

I ritratti si leggono da sinistra a destra, dall’alto al basso. Negli sprite ogni riga corrisponde a un personaggio ed è ordinata fronte, profilo destro, retro. Il profilo sinistro è specchiato nel gioco. I diritti sugli artwork di Yu-Gi-Oh! spettano a Konami e ai relativi titolari. [Fonti e adattamento](../docs/FONTI_LORE.md)

Le tavole di Octopath Traveler II sono attribuite a Square Enix. Gli allegati sono stati consultati come riferimenti visivi. [Square Enix Press Hub](https://press.na.square-enix.com/OCTOPATH-TRAVELER-II/Focus/Pixel-Art)

Le proporzioni sulla mappa sono scelte di resa del GDR. L’artwork di Samurai mostra un affondo con parti delle gambe fuori inquadratura. Quello di Yoko usa una prospettiva diversa e dedica spazio a code ed effetti. Il confronto non fornisce altezze canoniche. Lo sprite di Samurai occupa l’84% dell’altezza assegnata alla sua sagoma, così Yoko risulta leggermente più alta. Yuki-Musume ha una sagoma più minuta rispetto alla forma Yuki-Onna. [Samurai](https://yugipedia.com/wiki/Shiranui_Samurai) · [Yoko](https://yugipedia.com/wiki/Yoko,_the_Graceful_Mayakashi) · [Yuki-Musume](https://yugipedia.com/wiki/Yuki-Musume,_the_Ice_Mayakashi)

## Edizione classica

| Percorsi nel repository | Provenienza |
| --- | --- |
| `assets/cards/*.png`, comprese le varianti `*_token.png`, e `assets/tokens/*.png`, esclusi i tre nomi sotto | Artwork delle carte di Yu-Gi-Oh! attribuiti a Konami e ai relativi titolari nei materiali del progetto. File estratti o ritagliati dagli HTML usati come fonti. Le varianti ridimensionate e i ritagli restano derivati. |
| `SpiritWraith`, `FrostEcho` e `FestivalCivilian` in `assets/cards/` e `assets/tokens/` | Figure generiche dell’edizione classica, indicate dal README come asset originali stilizzati. Il token di `SpiritWraith` è prodotto da `tools/assets/generate_tokens10.py`. I sorgenti specifici di alcuni PNG storici non sono documentati. |
| `assets/tiles/`, `assets/units/`, `assets/portraits/`, `assets/scenes/` | Grafica di scenario e personaggi generici del progetto. I generatori storici sono in `tools/assets/`. |
| `docs/archive/legacy/preview_battle.png`, `docs/archive/legacy/preview_dialogue.png`, `docs/build_studio.png` | Anteprime dell’interfaccia e schermata dello strumento di build del progetto. |

L’export Godot prende i file da `remake/`. Gli artwork delle carte usati come riferimenti sono nella radice della repo. L’export contiene le illustrazioni prodotte per il gioco.

Quando aggiungi una risorsa, registra il percorso, l’autore o il generatore, la fonte e la licenza o il permesso di distribuzione. Indica espressamente i ritagli e le modifiche a materiale preesistente.
