"""Prueba la pestana ROL: notas, OFF, instrumentos, pistas, vista y tiempos. Son las mismas celdas que TRK."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sms import SYM, Sms, check

P = SYM["s_pat"]
EMPTY = [0, 0, 0, 0, SYM["NDEMOS"]]


def roll():
    """Cancion vacia, en ROL."""
    return Sms().tab(-2).poke("cury", EMPTY).press("A", "A").wait(20).tab(-4).press("S+R").wait(20)


# poner, reemplazar, OFF y borrar
n = roll().read("scr", "scr").read("pit", "rl_pit", 3).press("R", "R", "U", "A").read("a", P, 176).press("U", "U", "A").read("b", P, 176)
n.press("A").read("c", P, 176).press("A").read("d", P, 176).run()
m = n.mem
p = m["pit"][0]
check("pestana ROL", m["scr"][0], 7)
check("pone la nota del cursor", (m["a"][34], sum(m["a"]) - m["a"][34] - m["a"][50]), (p + 3, 0))
check("otra nota en el mismo paso la reemplaza", m["b"][34], p + 5)
check("sobre la misma nota: OFF y despues vacio", (m["c"][34], sum(m["d"])), (1, 0))

# pistas e instrumentos
n = roll().press("B+R").read("t", "rl_trk").press("A", "B+U", "B+U", "B+D").read("a", P, 176).read("li", "last_inst", 3).press("B+R", "A").read("b", P, 176)
n.press("B+R").read("t2", "rl_trk").press("B+L").read("t3", "rl_trk").press("B").read("mu", "mute_m").run()
m = n.mem
check("cambia de pista con vuelta", [m[k][0] for k in ("t", "t2", "t3")], [1, 0, 2])
check("instrumento de la nota", (m["a"][80] >= 2, m["a"][96], m["li"][1]), (True, 2, 2))
check("cada pista en su lugar", (m["b"][80] == m["a"][80], m["b"][128] >= 2, m["b"][32]), (True, True, 0))
check("mute de la pista", m["mu"][0], 4)

# limites, y la vista siempre contiene al cursor
n = roll().press("L").read("x", "curx", 8).key("U").wait(500).key("").wait(5).read("hi", "rl_pit").read("ht", "rl_top").key("D").wait(700).key("").wait(5)
n.read("lo", "rl_pit").read("lt", "rl_top").press("A").read("a", P, 176).run()
m = n.mem
check("el paso da la vuelta", m["x"][7], 15)
check("limites de las notas", (m["hi"][0], m["ht"][0], m["lo"][0], m["lt"][0], m["a"][47]), (59, 59, 0, 15, 2))

# con una demo: al entrar y al cambiar de pista se ven las notas; ROL y TRK muestran lo mismo
n = Sms().tab(-2).press("D", "D", "A", "A").wait(20).tab(-4).press("S+R").wait(20).read("p", P, 176)
for t in range(3):
    n.read(f"top{t}", "rl_top").read(f"pit{t}", "rl_pit", 3).press("B+R").wait(20)
n.press("T").wait(10).miss(True).wait(200).miss(False).read("play", "play").read("same", P, 176).run()
m = n.mem
for t, o in enumerate((32, 80, 128)):
    notes = [v - 2 for v in m["p"][o:o + 16] if v >= 2]
    if notes:
        top = m[f"top{t}"][0]
        check(f"pista {t}: el cursor cae en una nota y la vista la muestra", (m[f"pit{t}"][t] == notes[0], top - 15 <= notes[0] <= top), (True, True))
check("suena el patron, sin perder cuadros", (m["play"][0], n.missed, n.late[0], m["same"] == m["p"]), (1, 0, 0, True))
