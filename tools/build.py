"""Construye build/bottlebeats.sms.   Uso: python tools/build.py"""
import os
import re
import sys
import zlib

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
import asmz80
import sav2demo
import mkchr
import mkrace
import rooms
import splash
import walker
import songs

CLK = dict(ntsc=3579545, pal=3546893)      # reloj del Z80 y del PSG
FPS = {k: v / (228 * n) for (k, v), n in zip(CLK.items(), (262, 313))}
BANK = 0x4000
FX = "-ASVRPDNC"
DEMOBANKS = [2, 5, *range(8, 16)]         # del 8 en adelante la ROM pasa a 256 KB
MAXDEMOS = 62
WAVE = [2, 1, 0, 1]                        # duty de la NES (12, 25, 50, 75%) -> onda: 0 square 1 pluck 2 buzz 3 octave
NOTES = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]


def note_value(name, track):
    """Nombre -> valor de celda (2..61). El bajo empieza en C1, los synths en C2."""
    m = re.fullmatch(r"([A-G]#?)(\d)(\+?)", name)
    octave = int(m.group(2)) + (1 if m.group(3) else 0)      # 'G#0+' = una octava mas (fuera de rango)
    idx = NOTES.index(m.group(1)) + 12 * (octave - (1 if track == 0 else 2))
    assert 0 <= idx < 60, name
    return idx + 2


def cells(text, track):
    toks = text.split()
    assert len(toks) == 16, (len(toks), text)
    n, i, p = [0] * 16, [0] * 16, [0] * 16
    for s, t in enumerate(toks):
        if t == ".":
            continue
        if t == "=":
            n[s] = 1
            continue
        m = re.fullmatch(r"([A-G]#?\d\+?):([0-9A-F])(?:/(\w)(\w\w))?", t)
        assert m, t
        n[s] = note_value(m.group(1), track)
        i[s] = int(m.group(2), 16) | ((FX.index(m.group(3)) if m.group(3) else 0) << 4)
        p[s] = int(m.group(4), 16) if m.group(4) else 0
        if m.group(3) == "D":
            p[s] = WAVE[p[s] & 3]
    return n + i + p


def pattern(d):
    hit, acc = [0] * 16, [0] * 16
    for b, lane in enumerate(songs.LANES):
        row = d.get(lane, "." * 16)
        assert len(row) == 16, row
        for s, c in enumerate(row):
            hit[s] |= (c in "xX") << b
            acc[s] |= (c == "X") << b
    out = hit + acc
    for t, k in enumerate(("BASS", "SYN1", "SYN2")):
        out += cells(d.get(k, ". " * 16), t)
    assert len(out) == 176
    return out


def inst_bytes(insts, voices):
    """El PSG no tiene duty: ver WAVE."""
    return sum((i[:4] + [WAVE[i[4]] | f << 4, 0] + i[6:] for i, f in zip(insts, voices)), [])


def song_bytes(s):
    pats = [pattern(p) for p in s["patterns"]]
    order = [o - 1 for o in s["order"]]
    assert max(order, default=0) < max(len(pats), 1)
    head = list(b"BBS1") + [s["bpm"], s["swing"], len(order), 0] + list(s["name"].encode().ljust(8)[:8])
    head += inst_bytes(s["inst"], s.get("fm", [0] * 8)) + [16] * 32 + [0] * 16 + order + [0] * (128 - len(order))
    assert len(head) == 256
    return head + sum(pats, []), len(pats)


# ------------------------------------------------------------ tablas
def byte_rows(data):
    data = [int(v) & 255 for v in data]
    return "".join("  .byte " + ",".join(map(str, data[i:i + 24])) + "\n" for i in range(0, len(data), 24))


def word_rows(data):
    data = [str(v) for v in data]
    return "".join("  .word " + ",".join(data[i:i + 16]) + "\n" for i in range(0, len(data), 16))


# Bateria. Noise: (volumen, control) por cuadro; 4 5 6 = ruido blanco agudo, medio, grave; 0 1 2 = periodico (metalico)
NOISE = [
    [(12, 5), (7, 6), (3, 6)],                                                                  # kick (click)
    [(15, 5), (13, 4), (11, 5), (9, 4), (8, 5), (6, 5), (5, 5), (4, 5), (3, 5), (2, 5), (1, 5)],   # snare
    [(10, 4), (5, 4), (2, 4)],                                                                   # hat cerrado
    [(11, 4), (10, 4), (9, 4), (8, 4), (7, 4), (7, 4), (6, 4), (5, 4), (4, 4), (3, 4), (3, 4), (2, 4), (1, 4)],
    [(13, 4), (3, 4), (13, 5), (3, 4), (14, 4), (10, 5), (8, 4), (6, 5), (4, 4), (2, 4), (1, 4)],     # clap
    [],
    [(10, 0), (7, 0), (4, 0), (2, 0)],                                                          # perc
    # segunda pagina
    [(11, 4), (5, 4)],                                                                          # rim
    [(4, 4), (8, 4), (10, 4), (6, 4), (3, 4), (1, 4)],                                          # shaker
    [(9, 4), (6, 4), (5, 4), (5, 4), (4, 4), (4, 4), (3, 4), (3, 4), (3, 4), (2, 4), (2, 4), (2, 4), (1, 4), (1, 4)],     # ride
    [(15, 5), (14, 4)] + [(max(1, round(13 * .925 ** i)), 4 + (i % 3 == 1)) for i in range(34)],     # crash
]
# Tono 3: (volumen, Hz) por cuadro. Por debajo de 109 Hz sale por el ruido periodico si esta libre
TONE = [
    [(15, 260), (15, 170), (14, 125), (13, 85), (11, 68), (9, 58), (7, 52), (4, 48), (2, 46)],         # kick
    [(13, 260), (11, 200), (8, 170)],                                                             # snare
    [(14, 210), (14, 185), (13, 165), (12, 150), (11, 138), (10, 128), (8, 120), (6, 114), (4, 110), (2, 110)],
    [(15, 420), (15, 240), (15, 150), (15, 112), (14, 84), (13, 72), (12, 64), (10, 58), (8, 54), (6, 50), (3, 48)],   # smpl
    # segunda pagina
    [(14, 420), (14, 345), (13, 326), (11, 318), (9, 314), (7, 312), (5, 310), (3, 310)],            # conga aguda
    [(15, 290), (15, 226), (14, 210), (12, 203), (10, 200), (8, 198), (6, 196), (4, 196), (2, 196)],  # conga grave
    [(v, (540, 800)[i % 2]) for i, v in enumerate((14, 14, 12, 11, 9, 8, 6, 5, 4, 3, 2, 1))],        # cencerro
    [(15, 2500), (13, 2500), (9, 2500), (5, 2500), (2, 2500)],                                       # clave
    [(13, 1700), (10, 1700), (5, 1650)],                                                             # rim
    [(9, 3300), (6, 3300), (4, 3300), (2, 3300)],                                                    # ride
]
# Los mismos golpes en FM: un canal entero para ellos, asi que duran mas
FMTONE = [
    [(15, 300), (15, 170), (15, 112), (15, 84), (15, 68), (15, 60), (14, 55), (13, 52), (12, 50), (10, 48), (8, 47), (6, 46), (4, 45), (2, 45)],
    [(14, 290), (12, 215), (9, 185), (6, 175), (3, 170)],
    [(15, 230), (15, 190), (14, 165), (13, 148), (12, 135), (10, 126), (9, 118), (7, 112), (5, 107), (3, 104), (1, 102)],
    [(15, 420), (15, 240), (15, 150), (15, 108), (15, 84), (15, 70), (15, 62), (14, 57), (13, 53), (12, 50), (11, 48), (10, 46), (8, 45), (7, 44), (5, 43), (3, 42), (1, 42)],
    [(15, 430), (15, 350), (14, 330), (13, 320), (12, 315), (10, 312), (8, 310), (6, 309), (4, 308), (2, 308)],
    [(15, 300), (15, 232), (15, 214), (14, 206), (13, 201), (11, 198), (10, 197), (8, 196), (6, 195), (4, 195), (2, 195)],
]


def periods(clk):
    """f = clk / (32 n). Por encima de 1023 no entra en el registro: el motor lo resuelve."""
    return [round(clk / (32 * 440 * 2 ** ((36 + i - 69) / 12))) for i in range(76)]


def gen(race):
    _, tables, words, const, small = race
    o = ["; generado por tools/build.py - no editar\n.align 256\n"]
    o += ["multab:\n", byte_rows(max(round(a * b / 15), 1 if a and b else 0) for a in range(16) for b in range(16))]
    o += ["vibtab:\n", byte_rows(round(np.sin(2 * np.pi * p / 16) * d) for d in range(16) for p in range(16))]
    # volumen lineal -> atenuacion de 2 dB por paso
    o += ["attab:\n", byte_rows([15] + [min(14, round(-10 * np.log10(v / 15))) for v in range(1, 16)])]
    # YM2413: atenuacion de 3 dB por paso, y octava y frecuencia para los periodos 512 a 1023 del PSG
    o += ["att3:\n", byte_rows([15] + [min(14, round(-20 / 3 * np.log10(v / 15))) for v in range(1, 16)])]
    fnum = lambda n: next(round(1179648 / n / 2 ** b) | b << 9 for b in range(8) if round(1179648 / n / 2 ** b) < 512)
    o += ["fmtab:\n", word_rows(fnum(n) for n in range(512, 1024))]
    o += ["per_ntsc:\n", word_rows(periods(CLK["ntsc"])), "per_pal:\n", word_rows(periods(CLK["pal"]))]
    o += [f"BASE_NTSC = {round(FPS['ntsc'] * 15)}\nBASE_PAL = {round(FPS['pal'] * 15)}\n"]
    sp = [round(256 * (0.45 + 0.125 * lv) * k) for k in (1, .75, .95, .9, .6, 1.7, 1.1) for lv in range(1, 11)]
    o += ["speeds:\n", word_rows(sp)]
    for i, m in enumerate(NOISE):
        o += [f"nm{i}:\n", byte_rows(sum(([v, 0xE0 | c] for v, c in m), []) + [255])]
    for i, m in enumerate(TONE):
        o += [f"tm{i}:\n"] + [f"  .byte {v},{n & 255},{n >> 8}\n" for v, f in m for n in [round(CLK["ntsc"] / 32 / f)]] + ["  .byte 255\n"]
    o += [*(f"fm{i}:\n" + "".join(f"  .byte {v},{n & 255},{n >> 8}\n" for v, f in m for n in [round(CLK["ntsc"] / 32 / f)]) + "  .byte 255\n"
             for i, m in enumerate(FMTONE)), "fmac:\n", word_rows(f"fm{i}" for i in range(len(FMTONE))), "nmac:\n", word_rows(f"nm{i}" for i in range(len(NOISE))), "tmac:\n", word_rows(f"tm{i}" for i in range(len(TONE)))]
    o += [f"{k} = {v}\n" for k, v in const.items()]
    for k, v in {**tables, **small}.items():
        o += [f"{k}:\n", byte_rows(v)]
    for k, v in words.items():
        o += [f"{k}:\n", word_rows(v)]
    empty = dict(name="EMPTY", bpm=125, swing=0, inst=songs.TECHNO["inst"], patterns=[], order=[1])
    own = sav2demo.load()                        # las de demos/, detras de las de fabrica
    allsongs = [song_bytes(s) for s in songs.SONGS] + [(b, n) for _, b, n in own] + [song_bytes(empty)]
    titles = songs.TITLES[:-1] + [t for t, _, _ in own] + songs.TITLES[-1:]
    assert len(titles) == len(allsongs) and len(titles) - 1 <= MAXDEMOS
    banks, pos = [b"", b""], []                  # cada cancion entera en un banco, el primero donde entre
    for b, n in allsongs:
        k = next((k for k, v in enumerate(banks) if len(v) + len(b) <= BANK), len(banks))
        if k == len(banks):
            banks.append(b"")
        pos.append((0x8000 + len(banks[k]), n, DEMOBANKS[k]))
        banks[k] += bytes(b)
    o += ["demo_ptr:\n", word_rows(p[0] for p in pos), "demo_n:\n", byte_rows(p[1] for p in pos),
          "demo_b:\n", byte_rows(p[2] for p in pos), "def_inst:\n", byte_rows(inst_bytes(songs.INST2, songs.FM2))]
    o += [f"NDEMOS = {len(titles) - 1}\n", "demo_t:\n", word_rows(f"t_d{i}" for i in range(len(titles)))]
    o += [f't_d{i}: .byte "{t}",0\n' for i, t in enumerate(titles)]
    return "".join(o), banks


def main():
    race = mkrace.build()
    bg, spr, ui = mkchr.build()
    race[3].update(ui, UI_BG=len(bg), UI_SPR=len(spr))
    # los tiles de TRK van detras de los sprites, en el segundo bloque de 256
    tiles, tab, con = mkchr.trk()
    first = len(spr) // 32
    assert 256 + first + len(tiles) <= 448
    tab["ymap"] = [255 if v == 255 else v + first for v in tab["ymap"]]
    tab["barmap"] = [v + first for v in tab["barmap"]]
    tab["synlab"] = sum((([r[0]] + [t + first * (r[0] & 1) for t in r[1:]] + [0] * 6)[:7] for r in tab["synlab"]), [])
    race[3].update({k: v + (0 if k == "TK_BAR" else first) for k, v in con.items()})
    race[4].update(tab)
    intro, introtext, introcon = splash.build()
    race[3].update(introcon)
    slot = walker.SLOT                          # el que cruza va delante de los tiles del cuarto
    roomimg, roomdata, roomcon, roompos, roompal = rooms.build(first + slot, 192 - first - slot)
    cast, race[4]["wk_tab"], race[4]["wk_pal"] = walker.build(0x8000 + len(race[0]))
    roomcon.update(WK_TILE=first, WK_VRAM=roomcon["RM_VRAM"] - slot * 32, WK_N=len(walker.CAST))
    raceimg = race[0] + cast                    # en el banco de la carrera, que tiene lugar
    assert max(len(roomimg), len(raceimg)) <= BANK
    race[3].update(roomcon, RM_LISTS=0x8000 + len(intro) + 576 * roomcon["RM_N"])
    race[2].update(rm_ptr=[0x8000 + len(intro) + 576 * i for i in range(roomcon["RM_N"])], rm_list=roompos)
    race[4]["r_bgpal"] = list(race[4]["r_bgpal"]) + roompal          # paletas 1-3 de la carrera, 4 en adelante de los cuartos
    intro += roomdata
    spr += b"".join(map(mkchr.enc, tiles))
    race[3].update(UI_SPR=len(spr))
    race[4].update(ui_bgpal=mkchr.BGPAL, ui_spal=mkchr.SPPAL, lane_tiles=mkchr.LANETILES)
    text, demos = gen(race)
    text += introtext
    src = sorted(x for x in os.listdir(os.path.join(ROOT, "src")) if x.endswith(".asm"))
    # firma de la version: cambia con cualquier cambio de codigo, datos o graficos
    crc = zlib.crc32((text + "".join(open(os.path.join(ROOT, "src", x), encoding="utf-8").read() for x in src)).encode())
    crc = zlib.crc32(bg + spr + raceimg + intro + roomimg + b"".join(demos), crc)
    os.makedirs(os.path.join(ROOT, "build"), exist_ok=True)
    with open(os.path.join(ROOT, "build", "gen.asm"), "w", newline="\n") as f:
        f.write(text + f"BUILD = {crc & 0xFFFF or 1}\n")
    a = asmz80.assemble(os.path.join(ROOT, "src", "main.asm"))
    # bancos de 16 KB: 0-1 codigo, 2 demos, 3 graficos de la interfaz, 4 graficos de la carrera, 5 mas demos, 6 pantalla de inicio y mapas de los cuartos, 7 sus tiles
    rom = bytearray(bytes(a.out) + b"".join(b.ljust(BANK, b"\xff") for b in (demos[0], bg + spr, raceimg, demos[1], intro, roomimg)))
    assert len(rom) == 8 * BANK
    if len(demos) > 2:
        rom = (rom + b"".join(b.ljust(BANK, b"\xff") for b in demos[2:])).ljust(16 * BANK, b"\xff")
    # cabecera de Sega: suma de comprobacion de toda la ROM sin la cabecera, region SMS export
    rom[0x7FF0:0x8000] = b"TMR SEGA" + bytes(8)
    s = sum(rom[:0x7FF0]) + sum(rom[0x8000:]) & 0xFFFF
    rom[0x7FFA:0x7FFC] = bytes([s & 255, s >> 8])
    rom[0x7FFF] = 0x4F if len(rom) == 8 * BANK else 0x40
    path = os.path.join(ROOT, "build", "bottlebeats.sms")
    open(path, "wb").write(rom)
    with open(os.path.join(ROOT, "build", "symbols.txt"), "w") as f:
        for k, v in sorted(a.sym.items(), key=lambda x: x[1]):
            f.write(f"{v:04X} {k}\n")
        f.write("".join(f"{v:04X} psgout{i}\n" for i, v in enumerate(a.psg)))
    print(f"{path}: {len(rom)} bytes, {sum(a.used)} de 32752 bytes de codigo y tablas, demos {[len(d) for d in demos]} de {BANK}")
    print("fin de RAM $%04X, fin de RAM con bateria $%04X" % (a.pc["ram"], a.pc["sram"]))


if __name__ == "__main__":
    main()
