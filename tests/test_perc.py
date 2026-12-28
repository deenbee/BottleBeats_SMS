"""Prueba la segunda pagina de bateria: edicion, sonidos, canales compartidos, MIX y canciones guardadas viejas."""
import os
import random
import sys
from concurrent.futures import ThreadPoolExecutor

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sms import FM, SYM, Sms, check, emulator, forget

NAMES = "RIM COWB CONH CONL SHAK CRSH RIDE CLAV".split()

# SEQ: se pasa de pagina por los dos bordes, se ponen pasos y acentos, y la otra pagina no cambia
n = Sms().read("a", "s_pat", 176).press("U").read("p1", "drpg").read("c1", "cury").press("D").read("p0", "drpg").press(*"D" * 11).read("p2", "drpg")
n.press("D", "A", "R", "A", "B+U").read("x", "s_pat2", 32).press("A").read("y", "s_pat2", 32).read("b", "s_pat", 176).press("B").read("mx", "mute_x").read("md", "mute_d")
n.tab(1).press("B").read("mm", "mute_m").run()
m = n.mem
check("cambia de pagina en los bordes", [m[k][0] for k in ("p1", "c1", "p0", "p2")], [1, 10, 0, 1])
check("paso y acento", (list(m["x"][:2]), list(m["x"][16:18])), ([2, 2], [0, 2]))
check("quitar el paso quita el acento", (list(m["y"][:2]), list(m["y"][16:18])), ([2, 0], [0, 0]))
check("la primera pagina no cambia", m["a"] == m["b"], True)
check("mute de cada pagina", (m["mx"][0], m["md"][0]), (2, 0))

# copiar y pegar patrones
row = [1, 2, 4, 8, 16, 32, 64, 128] * 4
n = Sms().poke("s_pat2", row).tab(-3).press("D", "D", "D", "D", "A").press("S+U").press("R", "A").read("x", "s_pat2", 64).run()
check("copiar y pegar", list(n.mem["x"]), row + row)

# MIX: volumen, mute y solo de la segunda pagina
n = Sms().tab(3).press("U", "D").press(*"D" * 11).press("D", "L", "L").read("v", "s_mix2", 8).read("v1", "s_mix", 11).press("A").read("mx", "mute_x").press("A")
n.press("B").read("s", "mute_d", 3).press("B").read("s0", "mute_d", 3).run()
m = n.mem
check("volumen", (list(m["v"]), sum(m["v1"])), ([0, 2] + [0] * 6, 0))
check("mute y solo", (m["mx"][0], list(m["s"]), list(m["s0"])), (2, [255, 7, 0xFD], [0, 0, 0]))


# cada sonido, solo en una cancion vacia: suena y despues calla
def alone(k):
    n = Sms(psg=True).tab(-2).poke("cury", [0, 0, 0, 0, SYM["NDEMOS"]]).press("A", "A").wait(20).tab(2)
    n.poke("drpg", [1]).poke("cury", [k])
    t = n.t
    n.press("A").wait(110).run()
    noise = [v & 15 for f, v in n.log if f > t and v & 0xF0 == 0xF0]
    tone = [v & 15 for f, v in n.log if f > t and v & 0xF0 == 0xD0]
    ch5 = [v & 15 for f, r, v in n.fm if f > t and r == 0x35]
    return noise, tone, ch5, n.log[-60:]


with ThreadPoolExecutor(4) as ex:
    res = list(ex.map(alone, range(8)))
for k, (noise, tone, ch5, _) in enumerate(res):
    want_noise, want_tone = NAMES[k] in ("RIM", "SHAK", "CRSH", "RIDE"), NAMES[k] in ("RIM", "COWB", "CLAV", "RIDE")
    conga = NAMES[k].startswith("CON")
    got = min(noise, default=15) < 15, min(tone, default=15) < 15, min(ch5, default=15) < 15
    check(f"suena {NAMES[k]}", got, (want_noise, want_tone or conga and not FM, conga and bool(FM)))
    check(f"calla {NAMES[k]}", (noise[-1:] or [15], tone[-1:] or [15]), ([15], [15]))


# canales compartidos: el kick conserva el tono, el shaker entra sobre su click, el snare conserva el ruido
def lanes(first, second, vol=0):
    n = Sms().tab(-2).poke("cury", [0, 0, 0, 0, SYM["NDEMOS"]]).press("A", "A").wait(20)
    n.poke("s_pat", [first] + [0] * 15).poke("s_pat2", [second] + [0] * 15).poke("s_mix2", [vol] * 8)
    n.poke("x_lane", [0]).press("T").wait(3).read("n", "n_lane").read("t", "t_lane").read("xl", "x_lane").run()
    return n.mem["n"][0], n.mem["t"][0], n.mem["xl"][0]


KICK, SNAR, CONH, SHAK, CLAV = 1, 2, 4, 16, 128
check("kick con shaker y conga", lanes(KICK, SHAK | CONH)[:2], (15, 0))
check("snare con shaker y conga", lanes(SNAR, SHAK | CONH)[:2], (1, 13))
check("volumen 0 no quita canales", lanes(KICK, SHAK | CONH, 15)[:2], (0, 0))
if FM:
    check("clave junto al kick en FM", lanes(KICK, CLAV)[1:], (0, 18))

# dentro de los juegos suena completa, igual que afuera
if FM:
    CRSH = 32
    n = Sms().tab(-2).poke("cury", [0, 0, 0, 0, SYM["NDEMOS"]]).press("A", "A").wait(20).poke("s_pat2", [CRSH | CLAV] + [0] * 15)
    n.poke("x_lane", [0]).press("T").wait(6).read("fuera", "x_lane").press("T").wait(5).tab(1).press("A").wait(25)
    n.poke("x_lane", [0]).poke("n_lane", [0]).press("T").wait(6).read("x", "x_lane").read("n", "n_lane").run()
    check("suena completa en los juegos", [n.mem[k][0] for k in ("fuera", "x", "n")], [18, 18, 16])

# todo a la vez, en los 16 pasos: ni un cuadro perdido
n = Sms().tab(-2).press(*"D" * 7, "A", "A").wait(20).poke("s_pat2", ([255] * 16 + [0xAA] * 16) * 32).tab(-2).poke("drpg", [1]).wait(20).press("T").wait(20).miss(True).wait(400)
n.read("vu", "vu", 8).miss(False).run()
check("carga maxima", (n.missed, n.late[0]), (0, 0))

# cancion guardada antes de la 1.4: donde va la segunda pagina hay cualquier cosa
name = "vieja"
forget(name)
Sms().poke("s_bpm", [99]).wait(5).run(save=name)
sav = os.path.join(emulator(), "Saves", name + ".sav")
d = bytearray(open(sav, "rb").read())
d[0x19A0:0x2000] = random.Random(1).randbytes(0x660)
open(sav, "wb").write(d)
n = Sms().read("b", "s_bpm").read("p", "s_pat", 256).read("x", "s_pat2", 256).read("x2", SYM["s_pat2"] + 768, 256).read("v", "s_mix2", 8).poke("s_pat2", [7]).wait(5).run(save=name)
m = n.mem
check("cancion vieja", (m["b"][0], m["p"] == bytes(d[0x100:0x200]), sum(m["x"] + m["x2"] + m["v"])), (99, True, 0))
check("y la pagina nueva queda guardada", Sms().read("x", "s_pat2").run(save=name).mem["x"][0], 7)
forget(name)
