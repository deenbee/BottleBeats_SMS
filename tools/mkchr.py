"""Graficos de la interfaz para el VDP de Master System (modo 4, 16 colores por tile).

Fondo: fuente en 3 colores, celdas de la grilla y vumetros. Sprites: cursores, botellas y canon.
"""
_NES = """0000000000 00005F0000 0007000700 147F147F14 242A7F2A12 2313086462 3649552250 0005030000 001C224100 0041221C00
14083E0814 08083E0808 0050300000 0808080808 0060600000 2010080402 3E5149453E 00427F4000 4261514946 2141454B31
1814127F10 2745454539 3C4A494930 0171090503 3649494936 064949291E 0036360000 0056360000 0814224100 1414141414
0041221408 0201510906 324979413E 7E1111117E 7F49494936 3E41414122 7F4141221C 7F49494941 7F09090901 3E41495A3A
7F0808087F 00417F4100 2040413F01 7F08142241 7F40404040 7F020C027F 7F0408107F 3E4141413E 7F09090906 3E4151215E
7F09192946 4649494931 01017F0101 3F4040403F 1F2040201F 3F4038403F 6314081463 0708700807 6151494543 007F414100
0204081020 0041417F00 0402010204 4040404040"""
F = _NES.split()                                # fuente 5x7 por columnas, ASCII 32..95 (la de la version NES)

rgb = lambda r, g, b: r | g << 2 | b << 4       # 2 bits por componente

# color de fondo: 0 negro 1 gris 2 rojo 3 blanco 4 verde 5 amarillo 6 gris oscuro 7 naranja 8 celeste 9 violeta
#                 10-12 brillo de naranja, celeste y violeta, 13 linea activa del tracker, 14 celda, 15 trama del fondo (negra dentro de los juegos)
BGPAL = [rgb(0, 0, 0), rgb(2, 2, 2), rgb(3, 1, 1), rgb(3, 3, 3), rgb(0, 3, 0), rgb(3, 3, 0), rgb(1, 1, 1), rgb(3, 1, 0),
         rgb(0, 2, 3), rgb(2, 1, 3), rgb(3, 3, 1), rgb(2, 3, 3), rgb(3, 2, 3), rgb(0, 1, 1), rgb(1, 1, 2), rgb(0, 0, 1)]
# sprites: 0 transparente y las cuatro paletas de 3 colores de la NES en fila
# los blancos repetidos (5, 9 y 11) pasan al 2: el 11 es la linea activa del tracker; el 5, el violeta de las octavas en ROL (las
# letras amarillas de TRK con esta paleta); 9, 13 y 14, colores de TRK; 15, la trama.
# Dentro de Bottle Shooter esos seis son los del que pasa caminando (walker.py)
SPPAL = [0, rgb(1, 2, 3), rgb(3, 3, 3), rgb(0, 3, 1), rgb(3, 1, 3), rgb(2, 1, 3), rgb(3, 3, 0),
         rgb(1, 3, 0), rgb(0, 2, 0), rgb(0, 3, 2), rgb(2, 1, 0), rgb(0, 1, 1), rgb(3, 0, 0), rgb(0, 1, 3), rgb(3, 2, 1), rgb(0, 0, 1)]
BAR = 13, 11                                    # fondo de la linea activa en cada paleta

# color de cada numero de instrumento en TRK: (paleta, color). La paleta 1 es la de los sprites
INSTCOL = [(0, 7), (0, 8), (0, 9), (0, 4), (1, 4), (1, 7), (0, 2), (0, 3), (1, 10), (1, 9), (1, 1), (0, 10), (0, 11), (0, 12), (1, 13), (1, 14)]
# nombre y (paleta, color) de cada parametro de SYN
PARAMS = (("ATTACK", (1, 1)), ("DECAY", (0, 5)), ("SUST", (1, 3)), ("VOLUME", (0, 7)), ("WAVE", (0, 9)), ("SWEEP", (1, 9)),
          ("VIBRAT", (0, 3)), ("DETUNE", (1, 4)), ("FM", (1, 14)))
YELLOW = "#-01234567ABCDEFGO"                      # caracteres de las notas


# nombre y color de cada pista; los synths y el bajo repiten el de sus notas en la grilla
LANES = (("KICK", 2), ("SNAR", 5), ("HATC", 4), ("HATO", 4), ("CLAP", 12), ("TOM ", 10), ("PERC", 11), ("SMPL", 3),
         ("BASS", 7), ("SYN1", 8), ("SYN2", 9),
         ("RIM ", 3), ("COWB", 2), ("CONH", 4), ("CONL", 4), ("SHAK", 5), ("CRSH", 5), ("RIDE", 3), ("CLAV", 12))     # segunda pagina
LANETILES = []                                  # los 4 tiles de cada nombre, lo llena build()


def glyph(h, color):
    cols = [int(h[i:i + 2], 16) for i in range(0, 10, 2)]
    px = [[0] * 8 for _ in range(8)]
    for x, c in enumerate(cols):
        for y in range(7):
            if c >> y & 1:
                px[y][x + 1] = color
                px[y][x + 2] = color          # negrita, como la fuente de la app
    for y in range(7):                        # la negrita no debe tapar los huecos de 1 pixel
        for x in range(1, 4):
            a, b, c = (cols[x - 1] >> y & 1), (cols[x] >> y & 1), (cols[x + 1] >> y & 1)
            if a and not b and c:
                px[y][x + 1] = 0
    return px


def art(rows, pal=0, m=" .ox"):
    """Dibujo de 3 colores con la paleta pal (0-3) ya aplicada."""
    rows = [r.ljust(8) for r in rows] + [" " * 8] * (8 - len(rows))
    return [[(pal * 3 + m.index(c)) if c != " " else 0 for c in r] for r in rows]


def cell(kind, h, color=2, light=3):
    p = [[0] * 8 for _ in range(h)]
    top, bot = (1, 14) if h == 16 else (0, 6)
    for y in range(top, bot + 1):
        for x in range(7):
            if kind == "off":
                v = 14
            elif kind == "offb":
                v = 6
            elif kind == "on":
                v = color
            elif kind == "acc":
                v = light if 5 <= y <= 10 and 2 <= x <= 4 else color
            elif kind == "note":
                v = light if y <= top + 1 else color
            else:
                v = 6 if abs(y - (top + bot) / 2) <= 1 and 2 <= x <= 4 else 0
            p[y][x] = v
    return [p[i:i + 8] for i in range(0, h, 8)]


def vu(color, knob):
    """Segmento del vumetro con el riel (o la perilla) del volumen debajo."""
    p = [[color] * 6 + [0, 0] for _ in range(4)] + [[0] * 8 for _ in range(4)]
    p[6] = [6] * 8
    if knob:
        for y in (5, 6, 7):
            p[y] = [3] * 5 + ([6] * 3 if y == 6 else [0] * 3)
    return p


def weave(px):
    """Trama fina del fondo: ocupa todo lo que era negro, tambien detras de las letras."""
    return [[c or (15 if y % 2 == 0 and x % 2 == y // 2 % 2 else 0) for x, c in enumerate(r)] for y, r in enumerate(px)]


def enc(px):
    """Modo 4: cuatro planos por linea."""
    return bytes(sum((px[y][x] >> b & 1) << (7 - x) for x in range(8)) for y in range(8) for b in range(4))


def bar(px, color=BAR[0]):
    """El mismo tile sobre la linea activa del tracker."""
    return [[c or color for c in r] for r in px]


def trk():
    """Tiles de TRK, desde el 256: (tiles, tablas, constantes). La segunda mitad repite la primera sobre la linea activa."""
    char = lambda ch, color: glyph(F[ord(ch) - 32], color)
    base = [char(ch, 5) for ch in YELLOW]
    inst = len(base)
    base += [char("0123456789ABCDEF"[i], c) for i, (_, c) in enumerate(INSTCOL)]
    lit = [bar(t) for t in base[:inst]] + [bar(t, BAR[p]) for t, (p, _) in zip(base[inst:], INSTCOL)]
    out = [weave(t) for t in base] + lit
    ymap = [YELLOW.find(chr(32 + i)) for i in range(48)]
    # la fuente comun que puede aparecer en una fila de pasos, tambien sobre la linea activa
    blank = len(out)
    out.append(bar(char(" ", 3)))
    barmap = [blank] * 192
    for k, (color, chars) in enumerate(((3, "-0123456789ABCDEF"), (1, "-.#0123456789ABCDEFGO"), (2, "ASVRPWNC0123456789DEF"))):
        for ch in chars:
            barmap[k * 64 + ord(ch) - 32] = len(out)
            out.append(bar(char(ch, color)))
    disc = ["", "  oooo", " oooooo", " oooooo", " oooooo", " oooooo", "  oooo"]
    led = len(out)
    out.append(weave([[6 if c == "o" else 0 for c in r.ljust(8)] for r in disc + [""]]))
    # ROL: tecla blanca y negra, celda oscura de cada grupo de pasos y nota que sigue
    key = len(out)
    out += [weave([[3 if x < 7 and y < 7 else 0 for x in range(8)] for y in range(8)]), weave([[1 if x < 4 and 1 <= y < 6 else 0 for x in range(8)] for y in range(8)])]
    dark = len(out)
    out += [weave([[c if x < 7 and y < 7 and (x in (0, 6) or y in (0, 6)) else 0 for x in range(8)] for y in range(8)]) for c in (14, 6)]
    tail = len(out)
    out.append(weave([[1 if 2 <= y <= 4 else 0] * 8 for y in range(8)]))
    # nombres de SYN: atributo y 6 tiles. Las fuentes comunes en la paleta 1 ya dan celeste, blanco y verde sin tiles nuevos
    fonts = {(p, c): k * 64 for k, c in enumerate((3, 1, 2)) for p in (0, 1)}
    seen, labels = {(ch, (0, 5)): i for i, ch in enumerate(YELLOW)}, []
    for name, (p, c) in PARAMS:
        if (p, c) in fonts:
            row = [p << 3] + [fonts[p, c] + ord(ch) - 32 for ch in name]
        else:
            row = [1 | p << 3]
            for ch in name:
                if (ch, (p, c)) not in seen:
                    seen[ch, (p, c)] = len(out)
                    out.append(weave(char(ch, c)))
                row.append(seen[ch, (p, c)])
        labels.append(row)
    return out, dict(synlab=labels, ymap=[v & 255 for v in ymap], barmap=barmap, instattr=[1 | p << 3 for p, _ in INSTCOL]), \
        dict(TK_INST=inst, TK_BAR=len(base), TK_LED=led, TK_KEY=key, TK_DARK=dark, TK_TAIL=tail)


def build():
    """Devuelve (tiles de fondo, tiles de sprites, constantes)."""
    bg, con = [], {}
    for color in (3, 1, 2):                       # blanco, gris, rojo
        bg += [glyph(h, color) for h in F]

    def add(name, tiles):
        con[name] = len(bg)
        bg.extend(tiles)
    for n, k in (("T_OFF", "off"), ("T_OFFB", "offb"), ("T_ON", "on"), ("T_ACC", "acc"), ("T_DIM", "dim")):
        add(n, cell(k, 16))
    for n, k in (("M_OFF", "off"), ("M_OFFB", "offb"), ("M_DIM", "dim")):
        add(n, cell(k, 8))
    add("M_NOTE", sum((cell("note", 8, c, c + 3) for c in (7, 8, 9)), []))
    add("T_LINE", [[[0] * 8] * 3 + [[1] * 8] + [[0] * 8] * 4])
    add("VU_OFF", [vu(c, k) for k in (0, 1) for c in (6, 4, 5, 2, 3)])       # apagado, verde, amarillo, rojo, pico
    fonts = {3: 0, 2: 128}                        # blanco y rojo ya estan completos
    seen = {}
    LANETILES.clear()
    for name, color in LANES:
        for ch in name:
            i = ord(ch) - 32
            if ch == " ":
                t = 0
            elif color in fonts:
                t = fonts[color] + i
            else:
                if (ch, color) not in seen:
                    seen[ch, color] = len(bg)
                    bg.append(glyph(F[i], color))
                t = seen[ch, color]
            LANETILES.append(t)
    assert len(bg) <= 256, len(bg)

    box = ["xxxxxxxx"] + ["x      x"] * 6 + ["xxxxxxxx"]
    canon = (["", "", "", "", "   xxxxx", "  xxxxxx", " xxxxxxx", " xxxxxxx"],
             ["  oooo", "  oooo", "  xxxx", " xxxxxx", "xxxxxxxx", "xxxxxxxx", "xxxxxxxx", "xxxxxxxx"],
             ["", "", "", "", "xxxxx", "xxxxxx", "xxxxxxx", "xxxxxxx"])
    under = ["", "", "", "", "", "", "", "xxxxxxxx"]
    arrow = ["xx", "xxxx", "xxxxxx", "xxxxxxx", "xxxxxx", "xxxx", "xx"]
    spark = ["", "", "   xx", "  xoo", "   xo"]
    sp = [
        art([]),
        art(box[:7] + ["x      x"], 1), art(["x      x"] * 7 + ["xxxxxxxx"], 1),                                 # 1, 2 cursor
        art(under, 1),                                                                                              # 3 subrayado
        art(["", "", "", "", "xxxxxxx", "xxxxxxx", "xxxxxxx"]),                                                    # 4 cabezal
        art(arrow, 1),                                                                                              # 5 flecha
        art(["", "", "  xxx", " xxxxx", " xxxxx", " xxxxx", "  xxx"]),                                         # 6 led
        art(["  xxxx", "  xxxx", "   oo", "   oo", "   oo", "  o..o", " o....o", " o.xo.o"], 2),              # 7 botella
        art([" ox.o.o", " ox.o.o", " oxxx.o", " oxxx.o", " ox.o.o", " o.o..o", " o....o", " oooooo"], 2),
        art(["   oo", "   xx", "   xx", "   xx", "   xx", "   xx", "  xxxx", " xxxxxx"], 3),                  # 9 vino
        art([" xoxxxx", " xoxxxx", " oooooo", " oooooo", " xoxxxx", " xoxxxx", " xxxxxx", " xxxxxx"], 3),
        art(["", "", "", "   oo", "   oo", "  oooo", "   oo", "   oo"], 1),                                      # 11 pocion
        art(["  o..o", " o....o", "o.oo...o", "o.o....o", "o......o", "o......o", " o....o", "  oooo"], 1),
        art(["", "  oooo", "   ..", "   ..", "  ....", " ......", " .o..o.", " ..oo.."]),                      # 13 hielo
        art([" ..oo..", " .o..o.", " ......", " .o..o.", " ..oo..", " ..oo..", " .o..o.", "  ...."]),
        art(["", "", "   oo", "   ..", "  ....", " ......", "......oo", "......o"], 3),                          # 15 jarra
        art(["......o", "xxxxxxoo", "xxxxxx", "......", "......", "......", "......", " ...."], 3),
        art(["   oo", "   oo", "   xx", "   xx", "   xx", "  xxxx", " xoxxxx", " xoxxxx"], 1),                  # 17 oro
        art([" xoxxxx", " xxxxxx", " xoooox", " xoooox", " xxxxxx", " xxxxxx", " xxxxxx", "  xxxx"], 1),
        art(["     x", "    x", "   o", "   oo", "   oo", "   oo", "  oooo", " o    o"]),                       # 19 bomba
        art(["o      o", "o x  x o", "o x  x o", "o      o", "o  oo  o", "o o  o o", " o    o", "  oooo"]),
        *[art(c, 0) for c in canon],                                                                                # 21 canon
        art(["   oo", "   oo", "   xx", "   xx", "   xx", "   xx"], 1),                                          # 24 disparo
        *[art(spark, p) for p in range(4)],                                                                         # 25 chispas
        *[art(c, 1) for c in canon],                                                                                # 29 canon triple
        art(under, 0), art(arrow, 0), art(box, 1),                                                              # 32, 33, 34
        art(["", "  xxxx", " xooxxx", " xooxxx", " xxxxxx", " xxxxxx", "  xxxx"]),                              # 35 led de TRK
    ]
    sp = [[[2 if c in (5, 9, 11) else c for c in r] for r in t] for t in sp]
    return b"".join(enc(weave(t)) for t in bg), b"".join(map(enc, sp)), con
