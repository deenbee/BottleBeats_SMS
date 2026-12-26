"""Prueba los controles: editar, acento, mute, copiar/pegar, patron, instrumentos, cancion y guardado."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sms import SYM, VSIZE, Sms, check, forget

P = SYM["s_pat"]
VOL = [SYM["V0"] + VSIZE * i + SYM["VOL"] for i in range(3)]


def empty():
    """DEMO, 'NEW EMPTY SONG' y vuelta a SEQ."""
    return Sms().tab(-2).press("U", "U", "A", "A").wait(20).tab(2)


# cancion vacia y edicion en SEQ
n = empty().read("vacio", P, 176).read("scr", "scr").read("bpm", "s_bpm")
n.press("A", "R", "R", "A", "B+U").read("d1", P, 32)               # kick en 1 y 3, acento en 3
n.press("A").read("d2", P, 32)                                      # quitar 3 borra su acento
n.read("m0", "mute_m")                                              # 1 + cruceta no cuenta como toque
n.press("U", "A", "B+U", "B+R").read("syn2", P + 128, 48)          # SYN2 paso 3: C-4 -> C#4 -> C#5
n.press("B").read("mute", "mute_m").press("B").read("mute2", "mute_m")
n.press("S").wait(5).read("suena", "play").press("S").wait(5).read("para", "play")
n.press("T").wait(5).read("suena2", "play").press("T").wait(5).read("para2", "play").read("m1", "mute_m")
n.press("S+U").wait(20).read("pat", "cur_pat").press("S+D").wait(20).press("S+D").wait(20).read("patw", "cur_pat").run()
m = n.mem
check("cancion vacia", (sum(m["vacio"]), m["scr"][0], m["bpm"][0]), (0, 0, 125))
check("pasos y acento", [i for i, v in enumerate(m["d1"]) if v], [0, 2, 18])
check("quitar paso", [i for i, v in enumerate(m["d2"]) if v], [0])
check("nota en SYN2", (m["syn2"][2], m["syn2"][18]), (26 + 1 + 12, 2))
check("mute con un toque de 1", (m["m0"][0], m["mute"][0], m["mute2"][0]), (0, 4, 0))
check("1+2 toca y para sin silenciar", (m["suena"][0], m["para"][0], m["m1"][0]), (1, 0, 0))
check("PAUSE toca y para", (m["suena2"][0], m["para2"][0]), (1, 0))
check("cambiar de patron, con vuelta", (m["pat"][0], m["patw"][0]), (1, 31))

# copiar y pegar en SONG
n = empty().press("A", "R", "A").read("orig", P, 176).tab(4).press("D", "D", "D", "D", "A").read("msg", "toolmsg")
n.press("S+U").wait(5).press("R", "A").wait(5).read("pegado", P + 176, 176).read("msg2", "toolmsg").run()
m = n.mem
check("copiar y pegar", (m["pegado"], m["msg"][0], m["msg2"][0]), (m["orig"], 1, 2))
assert sum(m["orig"])

# tracker, instrumentos, cancion
n = empty().tab(1)
n.press("A").read("n1", P + 32, 48).press("R", "B+U", "B+U").press("R", "B+U").press("R", "B+U", "B+U", "B+U")
n.press("R", "B+U", "B+D", "B+D").read("n2", P + 32, 48)
n.press("L", "L", "L", "L", "A").read("n3", P + 32, 1).press("A").read("n4", P + 32, 1)
n.tab(1).press("B+D").read("i0", "s_inst", 1).press("D", "B+U").read("i1", "s_inst", 2)
n.press("A").wait(4).read("vol", VOL[1]).wait(60).read("vol2", VOL[1])
n.tab(2).press("B+U", "B+R").read("bpm", "s_bpm").press("D", "B+D").read("sw", "s_swing")
n.press("B+U").read("sw1", "s_swing").press("D", "D", "B+L").read("st", "s_plen", 2)
n.press("D", "D", "B+U", "R", "R", "B+R", "A").read("ord", "s_order", 4).read("len", "s_len").run()
m = n.mem
check("nota en tracker", m["n1"][0], 14)
check("instrumento, efecto y parametro", (m["n2"][16], m["n2"][32]), (0x12, 0x3F))
check("OFF y vacio", (m["n3"][0], m["n4"][0]), (1, 0))
check("instrumento", (m["i0"][0], m["i1"][1]), (0, 10))
check("escuchar instrumento", (m["vol"][0] > 0, m["vol2"][0]), (True, 0))
check("BPM", m["bpm"][0], 134)
check("swing con limite en 0", (m["sw"][0], m["sw1"][0]), (0, 1))
check("pasos por patron", tuple(m["st"]), (8, 16))
check("orden y largo", (list(m["ord"]), m["len"][0]), ([1, 0, 8, 0], 3))

# polirritmia: con 8 pasos el patron da la vuelta; tambien cambio de patron en vivo y parada en silencio
n = Sms().tab(4).press("D", "D", "D", "B+L").wait(5).tab(-4).press("T")
for k in range(60):
    n.wait(3).read(f"s{k}", "vis_step")
n.press("S+U").read("sig", "cur_pat").wait(70).read("ya", "vis_pat")
n.press("T").wait(12)
for i in range(3):
    n.read(f"vol{i}", VOL[i])
n.read("noise", "n_on").read("play", "play").run()
m = n.mem
check("patron de 8 pasos", {m[f"s{k}"][0] for k in range(60)}, set(range(8)))
check("patron encolado", (m["sig"][0], m["ya"][0]), (1, 1))
check("silencio al parar", ([m[f"vol{i}"][0] for i in range(3)], m["noise"][0], m["play"][0]), ([0, 0, 0], 0, 0))

# 16 instrumentos en dos paginas
n = Sms().tab(2).read("i", "s_inst", 128).press("L").read("x", "curx", 3).press("B+U").read("i2", "s_inst", 128)
n.tab(-1).press("R", "B+D").read("cel", P + 32 + 16, 1).read("li", "last_inst", 1).run()
m = n.mem
dif = [k for k in range(128) if m["i"][k] != m["i2"][k]]
check("instrumentos 8-F de fabrica", (m["i"][64], m["i"][67], m["i"][68] >> 4, m["i"][124] >> 4), (0, 15, 13, 15))
check("la segunda pagina edita el instrumento F", (m["x"][2], dif), (15, [120]))
check("el tracker llega al F", (m["cel"][0] & 15, m["li"][0]), (15, 15))

# las 14 demos, en dos paginas
n = Sms().tab(-2).press("R").read("a", "cury", 5).press("A", "A").wait(20).read("bpm", "s_bpm").read("nom", "s_name", 8)
n.press("L").read("b", "cury", 5).press(*"D" * 7).press("R").read("c", "cury", 5).press("U", "A", "A").wait(20).read("bpm2", "s_bpm").run()
m = n.mem
check("pagina 2 de demos", ([m[k][4] for k in "abc"], m["bpm"][0], m["nom"], m["bpm2"][0]), ([8, 0, 14], 94, b"PERREO  ", 120))

# guardado: editar, apagar y volver a encender
forget("guardado")
Sms().press("D", "R", "A").wait(10).run(save="guardado")
n = Sms().read("paso", P, 16).read("name", "s_name", 8).run(save="guardado")
forget("guardado")
check("guardado con bateria", (n.mem["paso"][1] & 2, n.mem["name"]), (2, b"TECHNO  "))

# un estado guardado con otra version del ROM (otra firma) reinicia limpio y conserva la cancion
n = Sms().press("D", "R", "A").tab(-1).read("antes", "scr").poke("cury", [0, 0, 0, 0, 0, 3]).poke("SIG", [1, 2])
n.wait(60).read("scr", "scr").read("cur", "cury", 7).read("paso", P, 16).read("sig", "SIG", 2).run()
m = n.mem
check("estado de otra version: reinicia", (m["antes"][0], m["scr"][0], sum(m["cur"]), m["paso"][1] & 2), (5, 0, 0, 2))
check("firma repuesta", m["sig"][0] | m["sig"][1] << 8, SYM["BUILD"])

# la trama del fondo se ve en las pestanas y queda negra dentro de los juegos
n = Sms().wait(20).read_palette("seq").tab(-1).wait(5).read_palette("menu").press("A").wait(30).read_palette("juego")
n.tab(-1).wait(5).read_palette("demo").run()
check("trama solo en las pestanas", [n.mem[k][15] for k in ("seq", "menu", "juego", "demo")], [16, 16, 0, 16])
