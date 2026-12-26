"""Datos de la pantalla de inicio: imagen de assets/splash.npz, pads que caen de la botella y pila que crece."""
import os

import numpy as np

from mkchr import enc, rgb

# rojo, naranja, amarillo, verde, celeste y violeta, con su sombra. En la paleta 1: 1-6 color, 7-12 sombra, 13 luz
PADS = [(3, 0, 0), (3, 1, 0), (3, 3, 0), (0, 3, 1), (0, 2, 3), (3, 1, 3)]
DARK = [(1, 0, 0), (2, 0, 0), (2, 2, 0), (0, 1, 0), (0, 1, 2), (1, 0, 2)]
STREAM, POINTS = 40, 120
SIZES = (4, 5, 6, 7, 8)
PADTILE = 448 - 6 * len(SIZES)                  # los pads van al final: ahi los alcanzan los sprites y el fondo


def pad(n, c):
    p = np.zeros((8, 8), int)
    o = (8 - n) // 2
    s = np.full((n, n), c + 1)
    s[-1], s[:, -1] = c + 7, c + 7
    s[0, :-1], s[:-1, 0] = 13, 13
    if n > 5:
        s[0, 0] = 13
    p[o:o + n, o:o + n] = s
    return p


def build():
    """Devuelve (banco de ROM, texto de las tablas, constantes)."""
    z = np.load(os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "splash.npz"))
    px, pal = z["pix"].astype(int), z["pal"]
    tiles, seen, cells = [], {}, []
    for y in range(0, 192, 8):
        for x in range(0, 256, 8):
            t = px[y:y + 8, x:x + 8]
            for f, v in enumerate((t, t[:, ::-1], t[::-1], t[::-1, ::-1])):       # bit 1 espejo horizontal, bit 2 vertical
                if v.tobytes() in seen:
                    cells.append(seen[v.tobytes()] | f << 9)
                    break
            else:
                seen[t.tobytes()] = len(tiles)
                cells.append(len(tiles))
                tiles.append(t)
    assert len(tiles) <= PADTILE, len(tiles)
    img = b"".join(map(enc, tiles))
    pads = b"".join(enc(pad(n, c)) for n in SIZES for c in range(6))
    full = [tuple(c) for c in pal] + [(0, 0, 0)] + PADS + DARK + [(3, 3, 3)] + [(0, 0, 0)] * 2
    fades = bytes(rgb(*(max(0, int(v) - k) for v in c)) for k in (3, 2, 1, 0) for c in full)
    bank = fades + np.array(cells, "<u2").tobytes() + pads + img
    assert len(bank) <= 0x4000, len(bank)

    t = np.arange(POINTS) / (POINTS - 1)
    x, y = np.round(156 + 32 * t ** .6 - 4).astype(int), np.round(88 + 96 * t ** 1.5 - 4).astype(int)
    size = np.minimum(len(SIZES) - 1, (t * 8).astype(int))
    path = "".join(f"  .byte {a},{b - 1},{PADTILE - 256 + c * 6}\n" for a, b, c in zip(x, y, size))
    sway = np.random.default_rng(3).integers(-4, 5, STREAM)
    drops = "".join(f"  .byte {int(s) & 255},{i * 5 % 6}\n" for i, s in enumerate(sway))
    # pila: de la fila de abajo a la punta, y en cada fila desde el centro
    pile = sorted(((c, r) for r, w in enumerate((8, 6, 4, 2, 1)) for c in range(23 - w, 24 + w)), key=lambda p: (p[1], abs(p[0] - 23)))
    rows = "".join(f"  .word {0x7800 + (23 - r) * 64 + c * 2}\n  .byte {PADTILE - 256 + 24 + (c * 5 + r * 2) % 6},{(23 - r) * 8 - 8}\n" for c, r in pile)
    con = dict(SP_N=STREAM, SP_PTS=POINTS, SP_GAP=POINTS // STREAM, SP_PILE=len(pile), SP_PADS=len(pads), SP_IMG=len(img), SP_PADV=0x4000 + PADTILE * 32)
    print(f"Pantalla de inicio: {len(tiles)} tiles de {PADTILE}, {len(pile)} pads en la pila")
    return bank, f"sp_path:\n{path}sp_drops:\n{drops}sp_pile:\n{rows}", con
