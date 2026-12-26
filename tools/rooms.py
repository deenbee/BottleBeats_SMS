"""Cuartos de fondo de Bottle Shooter: uno por nivel, en tonos apagados para que las botellas y los disparos resalten.

Cada cuarto ocupa las filas 4 a 21 de la pantalla (256x144) y usa los colores 4 a 14 de la paleta de fondo.
Los tiles se guardan una sola vez y cada cuarto lista los suyos: entran de a un cuarto en la memoria de video.
"""
import sys

import numpy as np

from mkchr import BGPAL, enc, rgb

W, H = 256, 144
FLOOR = 124                                     # donde termina la pared
WALL, SHADE, MOTIF, WOOD, WOODL, FLO, FLOL, FRAME, A, B, C = range(4, 15)
Y, X = np.mgrid[0:H, 0:W]

# pared, sombra, dibujo de la pared, madera, madera clara, piso, linea del piso, marco, y tres colores de los cuadros y ventanas
PALS = [
    [(0, 0, 1), (0, 0, 0), (0, 1, 1), (1, 0, 0), (1, 1, 0), (1, 0, 0), (0, 0, 0), (1, 1, 1), (0, 1, 1), (1, 1, 2), (2, 2, 2)],      # azul
    [(1, 0, 0), (0, 0, 0), (1, 0, 1), (1, 1, 0), (2, 1, 0), (1, 1, 0), (0, 0, 0), (2, 1, 0), (0, 0, 1), (1, 1, 1), (2, 2, 1)],      # bordo
    [(0, 1, 0), (0, 0, 0), (0, 1, 1), (1, 0, 0), (1, 1, 0), (1, 0, 0), (0, 0, 0), (1, 1, 0), (0, 0, 1), (1, 1, 1), (2, 2, 1)],      # verde
    [(1, 0, 1), (0, 0, 0), (0, 0, 1), (0, 0, 1), (1, 1, 1), (0, 0, 1), (0, 0, 0), (1, 1, 1), (0, 1, 1), (1, 1, 2), (1, 1, 1)],      # violeta
    [(0, 1, 1), (0, 0, 0), (0, 0, 1), (1, 1, 1), (1, 1, 2), (1, 1, 1), (0, 0, 0), (1, 1, 1), (0, 0, 1), (0, 1, 2), (2, 2, 2)],      # verde azulado
    [(1, 1, 0), (0, 0, 0), (1, 0, 0), (1, 0, 0), (2, 1, 0), (1, 0, 0), (0, 0, 0), (2, 1, 0), (0, 1, 1), (1, 1, 1), (2, 2, 1)],      # ocre
]


def rect(p, x, y, w, h, c):
    p[y:y + h, x:x + w] = c


def disc(p, x, y, r, c, box=None):
    m = (X - x + .5) ** 2 + (Y - y + .5) ** 2 < r * r
    if box:
        m &= (X >= box[0]) & (X < box[0] + box[2]) & (Y >= box[1]) & (Y < box[1] + box[3])
    p[m] = c


def frame(p, x, y, w, h, inside):
    """Marco con sombra."""
    rect(p, x + 2, y + 2, w, h, SHADE)
    rect(p, x, y, w, h, FRAME)
    rect(p, x + 2, y + 2, w - 4, h - 4, SHADE)
    rect(p, x + 3, y + 3, w - 6, h - 6, inside)


def base(motif, floor):
    p = np.where((X + Y) % 2, WALL, 0)           # trama con negro: mitad de brillo
    p[motif] = MOTIF
    rect(p, 0, 0, W, 3, WOOD)
    rect(p, 0, 3, W, 1, SHADE)
    rect(p, 0, FLOOR - 8, W, 1, WOODL)
    rect(p, 0, FLOOR - 7, W, 6, WOOD)
    rect(p, 0, FLOOR - 1, W, 1, SHADE)
    rect(p, 0, FLOOR, W, H - FLOOR, FLO)
    y, x = Y - FLOOR, X
    p[(y >= 0) & ((x + y) % 2 == 0)] = 0
    if floor == "tabla":
        p[(y >= 0) & ((y % 8 == 7) | ((x + y // 8 * 24) % 64 == 0))] = FLOL
    else:
        p[(y >= 0) & (((x // 8 + y // 4) % 2) == 0)] = FLOL
    return p


def window(p, x, y, w=64, h=64):
    """Ventana de noche con luna y estrellas."""
    frame(p, x, y, w, h, A)
    disc(p, x + w - 18, y + 17, 7, C)
    disc(p, x + w - 21, y + 15, 6, A)
    for a, b in ((10, 11), (22, 24), (13, 38), (43, 37), (25, 8), (52, 50)):
        p[y + b, x + a] = C
    disc(p, x + 14, y + h + 14, 28, SHADE, (x + 3, y + 3, w - 6, h - 6))
    disc(p, x + 48, y + h + 20, 30, SHADE, (x + 3, y + 3, w - 6, h - 6))
    rect(p, x + w // 2 - 1, y, 2, h, FRAME)
    rect(p, x, y + h // 2 - 1, w, 2, FRAME)
    rect(p, x - 4, y + h, w + 8, 4, WOODL)
    rect(p, x - 4, y + h + 4, w + 8, 1, SHADE)


def skyline(p, x, y, w=96, h=56):
    """Ventanal con edificios."""
    frame(p, x, y, w, h, A)
    for i, t in enumerate((26, 38, 18, 32, 22, 42, 28, 16, 34, 24, 30)):
        a = x + 4 + i * 8
        rect(p, a, y + h - 3 - t, 8, t, SHADE if i % 2 else MOTIF)
        for k in range(4, t - 3, 6):
            if (i * 7 + k) % 4:
                rect(p, a + 2 + (i + k) % 2 * 3, y + h - t + k - 3, 2, 2, B)
    for q in (1, 2):
        rect(p, x + w * q // 3 - 1, y, 2, h, FRAME)


def bottle_pic(p, x, y, w=40, h=56):
    """Naturaleza muerta: una botella y una fruta."""
    frame(p, x, y, w, h, A)
    rect(p, x + 3, y + h - 15, w - 6, 12, WOOD)
    rect(p, x + 15, y + 9, 4, 12, B)
    rect(p, x + 12, y + 20, 10, 24, B)
    rect(p, x + 14, y + 22, 2, 18, C)
    rect(p, x + 13, y + 29, 8, 7, WOODL)
    disc(p, x + 28, y + 39, 6, WOODL)
    disc(p, x + 27, y + 37, 2, C)


def blocks(p, x, y, w=64, h=48):
    """Abstracto de rectangulos."""
    frame(p, x, y, w, h, B)
    for a, b, c, d, e in ((3, 3, 21, 18, A), (26, 3, 14, 18, WOODL), (42, 3, 19, 26, MOTIF), (3, 23, 21, 22, C), (26, 31, 35, 14, A), (26, 23, 14, 6, SHADE)):
        rect(p, x + a, y + b, c, d, e)
    for a in (24, 40):
        rect(p, x + a, y + 3, 2, h - 6, SHADE)
    rect(p, x + 3, y + 21, 37, 2, SHADE)
    rect(p, x + 26, y + 29, 35, 2, SHADE)


def circles(p, x, y, w=48, h=48):
    """Abstracto de circulos."""
    frame(p, x, y, w, h, SHADE)
    box = (x + 3, y + 3, w - 6, h - 6)
    for r, c in ((26, A), (20, B), (14, A), (8, C), (4, SHADE)):
        disc(p, x + w // 2, y + h // 2, r, c, box)


def hills(p, x, y, w=72, h=48):
    """Paisaje con sol."""
    frame(p, x, y, w, h, A)
    box = (x + 3, y + 3, w - 6, h - 6)
    disc(p, x + 50, y + 19, 9, C, box)
    for cx, cy, r, c in ((18, 62, 36, B), (58, 66, 36, WOOD), (30, 74, 36, SHADE)):
        disc(p, x + cx, y + cy, r, c, box)


def shelf(p, x, y, w=72):
    """Repisa con botellas."""
    for i, (hh, c) in enumerate(((20, B), (16, WOOD), (22, A), (18, B), (14, FRAME), (20, WOOD))):
        a = x + 5 + i * 11
        rect(p, a, y - hh + 7, 7, hh - 7, c)
        rect(p, a + 2, y - hh, 3, 8, c)
        rect(p, a + 1, y - hh + 9, 1, hh - 11, SHADE if c == FRAME else FRAME)
    rect(p, x, y, w, 3, WOODL)
    rect(p, x, y + 3, w, 2, SHADE)


def books(p, x, y, w=72, h=80):
    """Biblioteca contra el piso."""
    rect(p, x, y, w, h, WOOD)
    rect(p, x, y, w, 2, WOODL)
    for n in range(3):
        a, r = y + 5 + n * 24, n % 2            # el primer estante y el tercero son iguales: menos tiles
        rect(p, x + 4, a, w - 8, 20, SHADE)
        k = x + 5
        for i in range(12):
            t, hh = 4 + (i * 3 + r) % 3, 13 + (i * 5 + r * 3) % 6
            if k + t > x + w - 5:
                break
            if (i + r * 2) % 7 != 5:
                rect(p, k, a + 20 - hh, t - 1, hh, (A, B, MOTIF, WOODL, FRAME)[(i * 2 + r) % 5])
            k += t


def rooms():
    out = []
    p = base((X + Y // 8 * 8) % 16 == 0, "tabla")                               # 1: ventana de noche y cuadro
    window(p, 32, 24)
    circles(p, 168, 32)
    out.append(p)
    p = base((X % 16 < 2), "tabla")                                             # 2: botella en un cuadro y repisa
    bottle_pic(p, 48, 24)
    shelf(p, 144, 64)
    out.append(p)
    p = base(((X % 16 == 8) & (Y % 16 < 3)) | ((Y % 16 == 1) & (abs(X % 16 - 8) < 2)), "damero")      # 3: biblioteca y paisaje
    books(p, 24, 36)
    hills(p, 144, 24)
    out.append(p)
    p = base((X + Y) % 16 == 0, "damero")                                       # 4: ventanal de ciudad y abstracto
    skyline(p, 24, 24)
    blocks(p, 160, 24)
    out.append(p)
    p = base((X % 16 == 0) | (Y % 8 == 0), "damero")                            # 5: azulejos, ventana y repisa
    shelf(p, 32, 64)
    window(p, 160, 24)
    out.append(p)
    p = base((abs(X % 16 - 8) == Y % 8) & (Y % 16 < 8), "tabla")                # 6: art deco, abstracto y paisaje
    blocks(p, 40, 32)
    hills(p, 144, 32)
    out.append(p)
    return out


def build(first, room):
    """first: primer tile libre, desde el 256; room: cuantos entran.

    Devuelve (tiles, mapas y listas, constantes, paletas). Cada cuarto: 576 bytes de mapa; aparte, su lista de tiles.
    """
    tiles, seen, maps, lists = [], {}, [], []
    for p in rooms():
        own, m = [], []
        for y in range(0, H, 8):
            for x in range(0, W, 8):
                t = p[y:y + 8, x:x + 8]
                g = seen.setdefault(t.tobytes(), len(tiles))
                if g == len(tiles):
                    tiles.append(t)
                if g not in own:
                    own.append(g)
                m.append(first + own.index(g))
        assert len(own) <= room, len(own)
        maps.append(bytes(m))
        lists.append(own)
    print(f"Bottle Shooter: {len(maps)} cuartos de {[len(o) for o in lists]} tiles (entran {room}), {len(tiles)} distintos")
    img = b"".join(map(enc, tiles))
    assert len(img) <= 0x4000, len(img)
    lst = b"".join(bytes([len(o)]) + b"".join((0x8000 + g * 32).to_bytes(2, "little") for g in o) for o in lists)
    pos = np.cumsum([0] + [1 + 2 * len(o) for o in lists])[:-1]
    pals = [v for q in PALS for v in BGPAL[:4] + [rgb(*c) for c in q] + [0]]
    return img, b"".join(maps) + lst, dict(RM_N=len(maps), RM_VRAM=0x4000 + (256 + first) * 32), [int(v) for v in pos], pals


if __name__ == "__main__":                      # vista: python tools/rooms.py vista.png
    from PIL import Image
    view = np.zeros((2 * 296, 3 * 520, 3), "u1")
    for i, (p, q) in enumerate(zip(rooms(), PALS)):
        lut = np.array([(0, 0, 0)] * 4 + q + [(0, 0, 0)]) * 85
        view[i // 3 * 296:i // 3 * 296 + 288, i % 3 * 520:i % 3 * 520 + 512] = np.repeat(np.repeat(lut[p], 2, 0), 2, 1)
    Image.fromarray(view).save(sys.argv[1])
    r = build(36, 156)
    print(len(r[0]), len(r[1]))
