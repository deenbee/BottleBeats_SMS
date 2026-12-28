<h1 align="center">Bottle Beats SMS</h1>

<p align="center">
  A step sequencer and tracker that runs on the Sega Master System, with sound from the console's own chips: PSG, and FM where available.<br>
  Port of <a href="https://github.com/deenbee/BottleBeats_Nes">Bottle Beats NES</a>, based on <a href="https://github.com/deenbee/BottleBeats">Bottle Beats mini</a>.
</p>

<p align="center">
  <a href="https://github.com/deenbee/BottleBeats_SMS/raw/main/build/bottlebeats.sms"><b>⬇ Download the ROM</b></a> ·
  <a href="#español">Español</a>
</p>

<p align="center"><img src="docs/screenshots/splash.png" alt="Start screen: a bottle pouring colored pads" width="384"> <img src="docs/screenshots/seq.png" alt="SEQ tab" width="384"></p>

| | |
| :---: | :---: |
| <img src="docs/screenshots/note.png" width="384"><br>**TRK**: tracker view | <img src="docs/screenshots/syn.png" width="384"><br>**SYN**: 16 instruments |
| <img src="docs/screenshots/roll.png" width="384"><br>**ROL**: piano roll | <img src="docs/screenshots/seq2.png" width="384"><br>**SEQ**, page 2: 8 more drums |
| <img src="docs/screenshots/song.png" width="384"><br>**SONG**: tempo, swing, copy/paste and pattern order | <img src="docs/screenshots/demo.png" width="384"><br>**DEMO**: built-in songs and controls |
| <img src="docs/screenshots/game.png" width="384"><br>**GAME**: Bottle Shooter | <img src="docs/screenshots/mix.png" width="384"><br>**MIX**: volume, mute, solo and VU meters |
| <img src="docs/screenshots/racer.png" width="384"><br>**GAME**: Bottle Racer | <img src="docs/screenshots/racer2.png" width="384"><br>Three landscapes |
| <img src="docs/screenshots/about.png" width="384"><br>**GAME**: About | |

## Features

- 16 drum rows with accents on two pages, a bass and two synths, on a 16-step grid
- Piano roll for the bass and the synths
- 32 patterns of 1 to 16 steps, and songs of up to 128 positions
- 16 editable instruments and 8 effects per step, 40 to 250 BPM, with swing
- Mixer with volume, mute, solo and VU meter for all 19 tracks
- The song is saved automatically in battery-backed cartridge RAM (one song at a time)
- Fourteen demos and two games driven by your own song
- FM sound (YM2413) on consoles that have it, detected automatically. The PSG version is always available
- Detects 60 Hz and 50 Hz consoles and corrects tempo and tuning

## Running it

ROM: `build/bottlebeats.sms` (128 KB, Sega mapper, cartridge RAM). Tested in [Mesen 2](https://www.mesen.ca/).
It has not been tested on a real console yet.

## Controls

The pad has two buttons, so holding **1** and then pressing **2** replaces Select and Start.

| Button | Action |
|---|---|
| Hold 1, press 2, release | Play / stop (also the PAUSE button). Plays the song in SONG, MIX and GAME, loops the pattern elsewhere |
| Hold 1, hold 2, left / right | Change tab |
| Hold 1, hold 2, up / down | Change pattern (A1 to D8) |
| Tap 1 | SEQ, TRK and ROL: mute the track. MIX: solo. Shooter, results and ABOUT: menu |

Any button skips the start screen.

| Tab | 2 | Hold 1 + D-pad |
|---|---|---|
| SEQ | Add or remove the step | Drums: accent. Melody: note (up/down) and octave (left/right) |
| TRK | Note, OFF, empty | Change note, instrument, effect or parameter |
| ROL | Note at the cursor. On the same note: OFF, then empty | Up/down: instrument. Left/right: track |
| SYN | Listen to the instrument. Two pages: 0-7 and 8-F | Change the value |
| MIX | Mute. Left / right: volume | |
| SONG | COPY, PASTE, or end the song at that position | Change the value (left/right: by 8) |
| DEMO | Left / right: change page. Load (asks to confirm). **Replaces the song in memory**. On SOUND CHIP: switch between PSG and FM | |
| GAME | Shooter: shoot (hold: every 8th note). Racer: accelerate | Racer: 1 brakes, down + 1 leaves |

In TRK, a bar follows the playing step, a light next to each column name blinks with every note, and each instrument number has its own color.
SEQ and MIX have a second page of drums: rim, cowbell, two congas, shaker, crash, ride and clave. Move the cursor past the last or the first row to change page.
In ROL, the note names change color with the octave, and the gray line shows how long each note is held.
The screen shortens the last three tab names: SNG is SONG, DEM is DEMO and GAM is GAME.
In GAME, the third entry, ABOUT, shows the version, credits, donation and GitHub addresses.

## Sound

### PSG

| Row | PSG channel |
|---|---|
| SYN1, SYN2 | Tone 1 and tone 2 |
| BASS | Tone 3, or deep bass on the noise channel |
| KICK, TOM, SNAR, SMPL | Tone 3 with a pitch drop, plus noise |
| HATC, HATO, CLAP, PERC | Noise |

- **Deep bass.** PSG tones stop at 109 Hz. Lower bass notes use periodic noise clocked by tone 3, which reaches the real pitch.
  When a drum needs the noise channel, the bass moves up to the square wave for those frames.
- **Synth notes below 109 Hz** sound an octave higher.
- **WAVE** replaces the NES duty cycle, because the PSG only makes square waves: 0 square, 1 pluck (attack an octave up),
  2 buzz (fast tremolo), 3 octave (alternates with the octave above). For the bass, 0 allows the deep mode and 1 to 3 stay square.
- **SMPL** is a longer, harder kick, or a snare when accented. There is no sample playback.

### FM

The Japanese Master System and FM add-ons have a YM2413. If the ROM finds one, it uses it.
The last row of the DEMO tab, SOUND CHIP, switches between PSG and FM, and the choice is saved.

| Row | Channel |
|---|---|
| BASS | FM channel, at its real pitch |
| SYN1, SYN2 | Two slightly detuned FM channels each |
| KICK, SNAR, HATC, HATO, TOM | FM rhythm section |
| Body of KICK, SNAR, TOM and SMPL | Their own FM channel, with a pitch drop |
| CLAP, PERC and the click of KICK, SNAR and TOM | PSG noise |
| Second page: congas | The same FM channel as the drum bodies |
| Second page: cowbell, clave, rim and ride | PSG tone, with PSG noise for rim, ride, shaker and crash |

- The **FM** row in SYN picks the voice of each instrument: 1 to 15 are the voices built into the chip, 0 chooses one from the track and WAVE.
- Envelopes, effects and volumes work as in PSG. Effect **W** picks one of four voices.
- Songs saved with version 1.0 still load, with voice 0 on every instrument.

### Instruments

SYN shows them in two pages, 0-7 and 8-F: move the cursor past the edge to change page. Each demo brings its own 0-7. Loading a demo or an empty song resets 8-F to these sounds:

| 8 | 9 | A | B | C | D | E | F |
|---|---|---|---|---|---|---|---|
| Sub bass | Slap bass | Electric piano | Organ | Bell | Strings | Flute | Distorted lead |

On PSG they differ mostly in envelope, wave and vibrato. Songs saved before 1.2 still load and get these eight.

### Effects

| | Effect | Parameter XY |
|---|---|---|
| A | Arpeggio | Semitones |
| S | Slide to the note | Speed |
| V | Vibrato | X speed, Y depth |
| R | Retrigger | Frames |
| P | Probability of playing | Y from 0 to F |
| W | Wave of the step | Y from 0 to 3 |
| N | Random note, minor pentatonic | Y range from 0 to 7 |
| C | Cut the note | Frames |

## Games

**Bottle Shooter:** the sounds of the song drop the bottles. Green 10, wine 20, potion 30 (triple shot), ice 20 (slow motion),
jug 50 (3 hits), gold 100. Do not shoot the bomb. Five hits in a row raise the multiplier, up to x8.
Each level has its own dimly lit room, six in all, and seven characters take turns walking by.

**Bottle Racer:** dodge bottles (10), pass rivals (50), catch gold bottles (100 and turbo) and reach the checkpoints for more time.

## Building

Requires Python 3. The Z80 assembler is included.

```
pip install -r requirements.txt
python tools/build.py
```

- `src/main.asm`: interface and video. `src/audio.asm`: sound engine. `src/fm.asm`: FM output. `src/mixer.asm`, `src/roll.asm`, `src/game.asm`, `src/race.asm`, `src/data.asm`
- `tools/songs.py`: the demos, as editable text. `tools/asmz80.py`: assembler. `tools/mkchr.py`, `tools/mkrace.py`: graphics
- `src/splash.asm`, `tools/splash.py`: start screen. `src/rooms.asm`, `tools/rooms.py`, `tools/walker.py`: Bottle Shooter rooms and the characters that cross them. `tools/splash_art.py` redraws it (only needed to change it; uses Pillow and Arial Black)

## Your own demos

Compose in the ROM with Mesen, then turn the saved song into a built-in demo:

```
python tools/sav2demo.py path/to/bottlebeats_1.mss
python tools/sav2demo.py path/to/bottlebeats_1.mss "MY SONG"
python tools/build.py
```

The first command only describes the song. The second adds it to `demos/`, and the build puts every song in that folder in the DEMO tab.
It reads Mesen save states (`.mss`, Shift+F1 to Shift+F7 by default, one song per slot) and also the `.sav` file, which Mesen writes when it closes. In RetroArch use the Genesis Plus GX core, set its YM2413 option to enabled for FM sound, and pass the `.srm` file; RetroArch save states are not supported.
A demo carries up to 8 of its own instruments, and patterns that are not in the SONG tab are left out. With more than about 4 extra demos the ROM grows to 256 KB; the limit is 62 in total.

## Tests

Build first. The tests need Windows and `Mesen.exe` in this folder, or its path in the `MESEN` variable.

```
python tests/test_ui.py
python tests/test_mix.py
python tests/test_perc.py
python tests/test_roll.py
python tests/test_region.py
python tests/test_game.py
python tests/test_game.py carga
python tests/test_race.py
python tests/test_race.py carga
python tests/test_audio.py 0
python tests/test_fm.py
python tests/test_fm.py 0
python tests/test_sav.py
```

`carga` checks each game under load. The number, 0 to 13, picks the demo. `REGION` can be `Ntsc` or `Pal`. `FM=0` emulates a console without the YM2413.

## Support the project

If you enjoy Bottle Beats, you can support its development with a donation: [PayPal](https://www.paypal.com/paypalme/dnbstartrek).

## License

[MIT](LICENSE) © Danubio Rodriguez

---

## Español

Secuenciador y tracker para Sega Master System, portado de Bottle Beats NES. El sonido sale del PSG de la consola, o del chip FM si lo tiene.

- **ROM:** [`build/bottlebeats.sms`](build/bottlebeats.sms) (128 KB, mapper de Sega, RAM con batería). Probada en Mesen 2; todavía no en una consola real.
- El tempo y la afinación se ajustan solos a 60 o 50 Hz. A 50 Hz, las envolventes y los juegos van cerca de un 17% más lentos.

### Controles

El control tiene dos botones: mantener **1** y después pulsar **2** reemplaza a Select y Start.

| Botón | Acción |
|---|---|
| Mantener 1, pulsar 2 y soltar | Play / stop (también el botón PAUSE). En SONG, MIX y GAME suena la canción; en el resto, el patrón |
| Mantener 1 y 2, izquierda / derecha | Cambiar de pestaña |
| Mantener 1 y 2, arriba / abajo | Cambiar de patrón (A1 a D8) |
| Toque corto de 1 | SEQ, TRK y ROL: silenciar la pista. MIX: solo. Shooter, resultado y ABOUT: menú |

Cualquier botón salta la pantalla de inicio.

| Pestaña | 2 | Mantener 1 + cruceta |
|---|---|---|
| SEQ | Poner o quitar el paso | Batería: acento. Melodía: nota (arriba/abajo) y octava (izquierda/derecha) |
| TRK | Nota, OFF, vacío | Cambiar nota, instrumento, efecto o parámetro |
| ROL | Nota en el cursor. Sobre la misma nota: OFF y después vacío | Arriba/abajo: instrumento. Izquierda/derecha: pista |
| SYN | Escuchar el instrumento. Hay dos páginas: 0-7 y 8-F | Cambiar el valor |
| MIX | Silenciar. Izquierda / derecha: volumen | |
| SONG | COPY, PASTE o terminar la canción en esa posición | Cambiar el valor (izquierda/derecha: de a 8) |
| DEMO | Izquierda / derecha: cambiar de página. Cargar (pide confirmar). **Reemplaza la canción en memoria**. En SOUND CHIP: cambiar entre PSG y FM | |
| GAME | Shooter: disparar. Racer: acelerar | Racer: 1 frena, abajo + 1 sale |

En TRK, una barra sigue al paso que suena, una luz al lado del nombre de cada columna parpadea con cada nota, y cada número de instrumento tiene su color.
SEQ y MIX tienen una segunda página de batería: rim, cencerro, dos congas, shaker, crash, ride y clave. Se pasa llevando el cursor más allá de la última fila o de la primera.
Si dos golpes que usan el mismo canal caen en el mismo paso, suena uno: el kick y el snare tienen prioridad.
En ROL, el color del nombre de la nota cambia con la octava, y la línea gris muestra cuánto dura cada nota.
La pantalla acorta los nombres de las últimas pestañas: SNG es SONG, DEM es DEMO y GAM es GAME.
En GAME, la tercera opción, ABOUT, muestra la versión, los créditos y las direcciones para donar y de GitHub.

En Bottle Shooter, cada nivel tiene su cuarto en penumbra: son seis, y después se repiten. Siete personajes se turnan para cruzar: uno de rastas y una chica, los dos con auriculares, un hombre con su perro, un nene corriendo, y un ninja, un luchador y una karateca con su boombox.

### Sonido FM

La Master System japonesa y los accesorios FM traen un YM2413. La ROM lo detecta al encender y lo usa.
La última fila de la pestaña DEMO, SOUND CHIP, cambia entre PSG y FM, y la elección queda guardada.

- El bajo suena en su altura real y cada synth usa dos canales apenas desafinados. KICK, SNAR, HATC, HATO y TOM salen de la batería del chip, y los golpes graves suman un canal propio con caída de tono; CLAP y PERC siguen en el ruido del PSG.
- La fila **FM** de SYN elige la voz de cada instrumento: de 1 a 15, las del chip; con 0 se elige sola según la pista y WAVE.
- Las envolventes, los efectos y los volúmenes funcionan igual que en PSG. El efecto **W** elige entre cuatro voces.
- Las canciones guardadas con la versión 1.0 siguen sirviendo, con la voz 0 en todos los instrumentos.

### Instrumentos

Son 16. Cada demo trae los suyos del 0 al 7. Al cargar una demo o una canción vacía, del 8 al F vuelven a estos: sub bass, bajo slap, piano eléctrico, órgano, campana, cuerdas, flauta y lead distorsionado. En PSG se distinguen sobre todo por la envolvente, la onda y el vibrato. Las canciones guardadas antes de la 1.2 siguen sirviendo y reciben estos ocho.

Las 14 demos: techno, drum n bass, chiptune, synthwave, acid, house, cumbia, jefe final, reggaetón, synthpop, funk, trance, lo-fi y tango electrónico.

### Diferencias con la versión NES

- **Bajo:** los tonos del PSG no bajan de 109 Hz. El bajo profundo sale por el ruido periódico y pasa a onda cuadrada mientras la batería usa ese canal.
- **Synths:** las notas por debajo de 109 Hz suenan una octava más arriba.
- **WAVE** reemplaza al duty: 0 cuadrada, 1 pluck, 2 buzz, 3 octave. El efecto D pasa a ser W.
- **SMPL** es un kick más largo, o un snare con acento. No hay samples.
- **Mixer:** las 11 pistas tienen volumen.
- **Copiar y pegar** patrones está en la pestaña SONG.
- **Bottle Racer** usa interrupciones de línea, pasto en franjas y 16 colores por tile.
- Las canciones guardadas en NES no son compatibles.

### Tus propias demos

1. Compón en la ROM con Mesen, y pon en la pestaña SONG todos los patrones que uses.
2. Guarda un estado con Shift+F1, sin cerrar Mesen: queda en su carpeta `SaveStates`, como `bottlebeats_1.mss`. De Shift+F1 a Shift+F7 hay siete lugares, uno por canción. También sirve el `.sav` de la carpeta `Saves`, que se escribe al cerrar Mesen. En RetroArch usa el núcleo Genesis Plus GX, pon su opción YM2413 en enabled para oír el FM y pasa el archivo `.srm`; los estados de RetroArch no sirven.
3. `python tools/sav2demo.py bottlebeats_1.mss` describe la canción sin escribir nada; con un título de hasta 17 letras, `python tools/sav2demo.py bottlebeats_1.mss "MI TEMA"`, la agrega a `demos/`.
4. `python tools/build.py` arma la ROM con todas en la pestaña DEMO.

Una demo lleva hasta 8 instrumentos propios. Pasadas unas 4 demos nuevas, la ROM crece a 256 KB; el máximo es 62 en total.

### Compilar y probar

`pip install -r requirements.txt` y `python tools/build.py`. Las pruebas están listadas arriba, en *Tests*.

### Pendiente

- Prueba en una consola real
- Conversor de canciones de Bottle Beats mini (`.btb`)

### Colaborar

Si te gusta Bottle Beats, puedes apoyar su desarrollo con una donación: [PayPal](https://www.paypal.com/paypalme/dnbstartrek).

### Licencia

[MIT](LICENSE) © Danubio Rodriguez
