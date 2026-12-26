"""Prueba la pestana MIX: volumen, mute, solo, vumetros y tiempos."""
import os
import sys
from concurrent.futures import ThreadPoolExecutor

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sms import FM, Sms, check


def mix(**k):
    return Sms(**k).tab(3).wait(20)


# controles
n = mix().read("scr", "scr").press("L").read("kick", "s_mix").press("R")
n.press("D", "L", "L", "L", "R").read("snar", "s_mix", 11).key("L").wait(120).key("").wait(3).read("min", "s_mix", 11)
n.press("A").read("mute", "mute_d").press("A").read("mute0", "mute_d")
n.press("B").read("solo", "mute_d").read("solom", "mute_m").press("B").read("solo0", "mute_d").read("solom0", "mute_m")
n.press("U", "U").read("cy", "cury", 7).press("B").read("s2", "mute_d").read("s2m", "mute_m").run()
m = n.mem
check("pestana MIX", m["scr"][0], 6)
check("el kick tiene volumen", m["kick"][0], 1)
check("volumen", list(m["snar"]), [0, 2] + [0] * 9)
check("volumen minimo", m["min"][1], 15)
check("mute", (m["mute"][0], m["mute0"][0]), (2, 0))
check("solo en bateria", (m["solo"][0], m["solom"][0], m["solo0"][0], m["solom0"][0]), (0xFD, 7, 0, 0))
check("solo en SYN2", (m["cy"][6], m["s2"][0], m["s2m"][0]), (10, 0xFF, 3))


# el volumen llega al chip: demo Techno en bucle, comparando los registros (menor atenuacion de cada canal)
def loud(att):
    n = mix(psg=True).poke("s_mix", [att] * 11).press("T")
    t = n.t
    n.wait(420).run()
    if FM:                                                 # YM2413: bajo, synths y bombo
        return [15 - min((v & 15 for f, r, v in n.fm if r == c and f > t - 8), default=15) for c in (0x30, 0x31, 0x32, 0x36)]
    return [15 - min((v & 15 for f, v in n.log if v & 0xF0 == r and f > t), default=15) for r in (0x90, 0xB0, 0xD0, 0xF0)]


with ThreadPoolExecutor(3) as ex:
    full, half, zero = ex.map(loud, (0, 8, 15))
print("   nivel maximo de cada canal:", full, half, zero)
assert all(a > b > 0 for a, b in zip(full, half) if a) and (full[1] and full[3] if FM else full[0] and full[2] and full[3])
check("volumen 0 calla", zero, [0] * 4)

# vumetros con la demo mas cargada: suben, bajan a cero al parar, sin perder cuadros ni salir del vblank
n = Sms().tab(-2).press("U", "U", "U", "A", "A").wait(20).tab(-2).wait(20)
n.read("scr", "scr").press("T").poke("a_pos", [4]).wait(5).miss(True)
for i in range(60):
    n.wait(6).read(f"v{i}", "vu", 11).read(f"p{i}", "vpk", 11)
    if i == 40 and len(sys.argv) > 1:
        n.shot(sys.argv[1])
n.miss(False).press("T").wait(160).read("vf", "vu", 11).read("pf", "vpk", 11).run()
m = n.mem
top = [max(m[f"v{i}"][k] for i in range(60)) for k in range(11)]
print("   maximos", top, "cuadros perdidos", n.missed, "video fuera del borde y ultima linea", n.late)
assert m["scr"][0] == 6 and all(top[k] for k in (0, 1, 2, 8, 9, 10)) and max(top) <= 16
assert all(m[f"p{i}"][k] >= m[f"v{i}"][k] for i in range(60) for k in range(11))
check("vumetros a cero al parar", sum(m["vf"]) + sum(m["pf"]), 0)
check("video dentro del borde", n.late[0], 0)
check("cuadros perdidos", n.missed, 0)

# una paleta ajena (estado guardado de una version anterior) se corrige sola en menos de un segundo
n = Sms().tab(3).wait(30).read_palette("bien").palette([0, 5, 9, 1] * 4).read_palette("mal").wait(45).read_palette("luego").run()
assert n.mem["mal"] != n.mem["bien"] == n.mem["luego"], n.mem
print("ok la paleta se recupera")
