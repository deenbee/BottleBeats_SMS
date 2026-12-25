"""Graficos y tablas de Bottle Racer: pista en perspectiva, horizonte, auto, botellas y arboles.

La pista se dibuja recta en dos tablas de nombres (cordon rojo con linea central / cordon blanco sin linea).
El ROM elige tabla y desplazamiento cada 2 lineas: asi salen las curvas y el movimiento.
"""
import numpy as np

from mkchr import F, art, enc, glyph, rgb

N = 52                      # tramos de 2 lineas
HORIZON = 88                # primera linea de la pista (fila 11 de 24)
SKYCUT = 40                 # lineas de cielo de la version NES que no entran aca
A = 65000                   # profundidad = A / (y + 8)
width = lambda y: 6 + 0.72 * y


# fondo: 0 pasto 1 cielo 2 montana 3 nieve 4 asfalto 5 blanco 6 rojo 7 pasto claro 8 asfalto claro 9 cielo bajo 10 sombra
def _stage(grass, grass2, sky, low, hill, dark, snow, road=(1, 1, 1), road2=(1, 1, 1), red=(3, 0, 0)):
    c = [grass, sky, hill, snow, road, (3, 3, 3), red, grass2, road2, low, dark]
    return [rgb(*x) for x in c] + [0] * 5


STAGES = [_stage((0, 2, 0), (1, 2, 0), (1, 2, 3), (2, 3, 3), (0, 1, 2), (0, 1, 1), (3, 3, 3)),       # dia
          _stage((2, 1, 0), (3, 2, 1), (3, 2, 1), (3, 3, 2), (2, 0, 1), (1, 0, 0), (3, 2, 2)),       # atardecer
          _stage((0, 1, 1), (0, 1, 0), (0, 0, 1), (0, 0, 2), (0, 0, 0), (0, 0, 0), (2, 2, 3))]       # noche
# sprites: las 4 paletas de la NES en fila (rojo, amarillo, verde, vino)
SPR = [0, rgb(0, 0, 0), rgb(3, 0, 0), rgb(3, 3, 3), rgb(1, 1, 0), rgb(3, 3, 0), rgb(3, 3, 3),
       rgb(0, 1, 0), rgb(1, 3, 0), rgb(3, 3, 3), rgb(1, 0, 0), rgb(3, 1, 1), rgb(3, 3, 3), 0, 0, 0]


def road(kind):
    """104 x 256 pixeles."""
    im = np.zeros((104, 256), int)
    x = np.arange(256) + 0.5 - 128
    for y in range(104):
        w, d = width(y), np.abs(x)
        far = y < 26
        im[y] = 7 if kind and not far else 0
        im[y][d < w] = 4
        # cerca del horizonte las franjas serian mas finas que un tramo: ahi las lineas son continuas
        im[y][(d >= w) & (d < w + max(1.5 if y >= 10 else 1, w * 0.10))] = 6 if kind == 0 and not far else 5
        if y < 12:
            im[y][127:129] = 5
        elif far or kind == 0:
            im[y][d < max(0.6, w * 0.03)] = 5
    return im


def sky():
    """88 x 256, se repite en horizontal."""
    im = np.ones((128, 256), int)
    for cx, cy, s in ((40, 78, 1), (168, 72, 1)):
        for dx, r in ((-10, 4), (0, 7), (10, 5)):
            yy, xx = np.mgrid[0:128, 0:256]
            im[((xx - cx - dx) ** 2 / 2 + (yy - cy) ** 2 < r * r) & (yy <= cy + 2)] = 3
    peaks = [(28, 30), (76, 20), (120, 34), (176, 24), (224, 32)]
    for x in range(256):
        for px, h in peaks:
            for off in (-256, 0, 256):
                t = h - abs(x - px - off) * 0.75
                if t > 0:
                    top = int(128 - 4 - t)
                    im[top:, x] = np.where(im[top:, x] == 3, 3, 2)
                    if h - abs(x - px - off) * 0.75 > h - 7:
                        im[top:128 - 4 - h + 9 + (x % 4 > 1), x] = 3
    im[124:] = 2
    im = im[SKYCUT:]
    for y in range(52, 88):                                   # degradado del cielo y ladera en sombra
        im[y][(im[y] == 1) & ((y >= 60) | (np.arange(256) + y & 1 == 0) & (y >= 56))] = 9
    for px, h in peaks:
        x = np.arange(256)
        d = (x - px + 128) % 256 - 128
        for y in range(88):
            t = h - np.abs(d) * 0.75
            im[y][(im[y] == 2) & (d > 1 + (y % 3)) & (d < h) & (128 - 4 - t < y + SKYCUT)] = 10
    return im


def bottle(w, h):
    px = np.zeros((h, w), int)
    c = (w - 1) / 2
    for y in range(h):
        t = y / (h - 1)
        r = 0.20 if t < 0.32 else 0.20 + (t - 0.32) * 2 if t < 0.46 else 0.46
        for x in range(w):
            d = (x - c) / w
            if abs(d) <= r:
                v = 2
                if t < 0.10 or 0.60 < t < 0.78:
                    v = 3                                   # tapa y etiqueta
                elif d > r - 1.6 / w and w > 8:
                    v = 1                                   # sombra
                elif w > 8 and -r + 1 / w < d < -r + 3 / w:
                    v = 3                                   # brillo
                px[y][x] = v
    if h > 8:
        px[-1] = np.where(px[-1] > 0, 1, 0)
    return px


def tree(w, h):
    px = np.zeros((h, w), int)
    c = (w - 1) / 2
    for y in range(h):
        t = y / (h - 1)
        for x in range(w):
            d = abs(x - c) / w
            if t > 0.86:
                px[y][x] = 1 if d < 0.10 else 0
            elif w == 8:                                    # lejos: un triangulo simple
                if d < 0.10 + t * 0.42:
                    px[y][x] = 1 if x > 4 else 2
            elif d < 0.08 + ((t * 3) % 1) * 0.22 + t * 0.22:
                px[y][x] = 1 if x > c + w * 0.12 or (x + y) % 5 == 0 else 2
    return px


CAR = """      xxxxxxxxxx
     xxooooooooo
    xxoooooooooo
    x...........
   xx...........
   x............
  xx............
  xooooooooooooo
 xoooooooooooooo
 xoxxxxxxxxxxxxx
xoooooooooooooox
xoxxxxoooooooooo
xoxxxxooo.......
xoxxxxooo.xxxxxx
xoooooooo.xxxxxx
xooooooooo......
xooooooooooooooo
................
.......xx.......
................
xxxxxx          
xxxxxx          
xxxxxx          
 xxxx           """


# rivales: mitad izquierda, la derecha se espeja. x oscuro, o carroceria, . blanco
RIVAL = {
    (24, 16): """    xxxxxxxx
   xxooooooo
   x........
  xx........
  x.........
 xoooooooooo
xooooooooooo
xoxxxooooooo
xoxxxoo.....
xoooooo.xxxx
xoooooo.....
............
....x.......
xxxxx
xxxx
 xx""",
    (16, 16): """  xxxxxx
  xooooo
 xx.....
 x......
 xoooooo
xooooooo
xoxxoo..
xoxxoo.x
xooooo..
........
xxx
xxx""",
    (16, 8): """   xxxxx
   x....
  xooooo
  xoxoo.
  xooooo
  ......
  xx
  xx""",
    (8, 8): """ xxx
 x..
xooo
xoo.
....
xx""",
}


def rival(w, h):
    rows = RIVAL[w, h].split("\n")
    px = np.array([[" xo.".index(c) for c in r.ljust(w // 2)] for r in rows])
    px = np.vstack([np.zeros((h - len(px), w // 2), int), px])   # apoyado abajo
    return np.hstack([px, px[:, ::-1]])


def speaker(w, h, loud=False):
    """Parlante con ruedas: caja negra, tweeter y woofer. loud = el cono sale con el golpe."""
    px = np.zeros((h, w), int)
    m = 2 if w == 24 else 1
    bw, bh = w - 2 * m, {24: 21, 16: 14}.get(w, 10 if h == 16 else 7)
    top = h - bh - (3 if w == 24 else 2 if w == 16 else 1)
    px[top:top + bh, m:m + bw] = 1
    px[h - (h - top - bh):, m:m + bw] = 0
    k = max(1, w // 6)                                      # ruedas
    px[top + bh:, m:m + k] = px[top + bh:, w - m - k:w - m] = 1
    px[top + bh - 1, m:m + bw] = 3                          # paragolpes
    c = (w - 1) / 2
    yy, xx = np.mgrid[0:h, 0:w]
    for cy, r in ((top + bh * 0.20, w * 0.10), (top + bh * 0.62, w * 0.27)):
        cy = round(cy * 2) / 2
        d = np.hypot(xx - c, yy - cy)
        px[d <= r + 0.5] = 3
        px[d <= r - 0.6] = 2 if loud else 1
        px[d <= r * 0.45] = 3 if loud else 2
    if w == 24:
        px[top + 1, [m + 1, w - m - 2]] = px[top + bh - 3, [m + 1, w - m - 2]] = 3
    return px


def cut(px):
    """Matriz a lista de tiles, por filas."""
    h, w = px.shape
    return [px[y:y + 8, x:x + 8].tolist() for y in range(0, h, 8) for x in range(0, w, 8)]


def build():
    """Devuelve (tiles de sprites + fondo, tablas, punteros, constantes, tablas chicas)."""
    blank = [[0] * 8] * 8
    sp, base = [blank], {}
    dye = lambda px, p: np.where(np.array(px) > 0, np.array(px) + 3 * p, 0)       # aplica la paleta p (0-3)
    for ch in "0123456789":                                   # 1-10: digitos blancos con sombra
        g = glyph(F[ord(ch) - 32], 3)
        sp.append([[g[y][x] or (1 if y and x and g[y - 1][x - 1] else 0) for x in range(8)] for y in range(8)])
    m = " .ox"
    sp.append(art(["  xxxx", " x....x", "x..x...x", "x..x...x", "x..xxx.x", "x......x", " x....x", "  xxxx"]))   # 11 reloj
    sp.append(art([" xx..xx", " xx..xx", " ..xx..", " ..xx..", " xx..xx", " x", " x", " x"]))                      # 12 bandera
    car = np.array([[m.index(c) for c in r.ljust(16)] for r in CAR.split("\n")])
    car = np.select([car == 3, car == 2, car == 1], [1, 2, 3], 0)                 # x negro, o rojo, . blanco
    car = np.pad(car, ((0, 24 - len(car)), (0, 0)))
    base["car"] = len(sp)
    sp += cut(np.hstack([car, car[:, ::-1]]))                 # el VDP no espeja sprites: van las dos mitades
    sizes = [(8, 8), (8, 16), (16, 24), (16, 32)]
    small_ = [(8, 8), (16, 8), (16, 16), (24, 16)]
    spk = [(8, 8), (8, 16), (16, 16), (24, 24)]
    loud = lambda w, h: speaker(w, h, True)
    # clase: dibujo, tamanos, paleta
    kinds = [(bottle, sizes, 2), (bottle, sizes, 3), (bottle, sizes, 1), (tree, sizes, 2),
             (rival, small_, 1), (speaker, spk, 0), (loud, spk, 0), (rival, small_, 2)]
    objb = []
    for f, sz, pal in kinds:
        for w, h in sz:
            objb.append(len(sp))
            sp += cut(dye(f(w, h), pal))
    assert len(sp) <= 256, len(sp)

    tiles, index = [enc(t) for t in sp], {}

    def tid(t):
        """Entrada de la tabla de nombres, aprovechando el espejado del VDP."""
        a = np.array(t)
        for flags, v in ((0, a), (0x200, a[:, ::-1]), (0x400, a[::-1]), (0x600, a[::-1, ::-1])):
            if v.tobytes() in index:
                return index[v.tobytes()] | flags
        index[a.tobytes()] = len(tiles)
        tiles.append(enc(t))
        return len(tiles) - 1

    top = [tid(t) for t in cut(sky())]
    maps = [[tid(t) for t in cut(road(k))] for k in (0, 1)]
    print(f"Bottle Racer: {len(sp)} tiles de sprites, {len(tiles) - len(sp)} de fondo, {len(tiles)} de 406")
    assert len(tiles) <= 406                                  # hasta $32BF: ahi empieza la segunda tabla de nombres

    line = [2 * i + 1 for i in range(N)]
    lanes = [-0.66, -0.33, 0, 0.33, 0.66, -1.45, 1.45]
    y_of = lambda rel: (lambda y: 255 if y >= 104 else max(0, round(y)))(A / rel - 8)
    t = dict(
        r_curve=[round(c / 15 * 88 * (1 - i / (N - 1)) ** 2) for c in range(16) for i in range(N)],
        r_ztab=[int(A / (y + 8)) & 255 for y in line],
        r_off=[round(k * width(y)) for k in lanes for y in line],
        r_near=[y_of(8 * k + 4) for k in range(256)],
        r_far=[y_of(32 * k + 16) for k in range(64, 256)],
    )
    words = dict(
        r_sky=top, r_roada=maps[0], r_roadb=maps[1],
        r_cur=[f"r_curve+{c * N}" for c in range(16)],
        r_lan=[f"r_off+{k * N}" for k in range(len(lanes))],
    )
    const = dict(R_N=N, R_CAR=base["car"], R_TILES=len(tiles))
    all_ = [(w, h, 2 if f is loud else 0) for f, sz, _ in kinds for w, h in sz]
    small = dict(r_objb=objb, r_szw=[w // 8 for w, h, _ in all_], r_szr=[h // 8 for w, h, _ in all_],
                 r_szc=[w // 2 for w, h, _ in all_], r_szh=[h + e for w, h, e in all_],
                 r_spal=SPR, r_bgpal=sum(STAGES, []))
    return b"".join(tiles), t, words, const, small
