"""Prueba el sonido FM (YM2413): deteccion, opcion PSG/FM, afinacion y bateria de cada demo.
Uso: python tests/test_fm.py [0..13]    sin numero prueba la interfaz    (variable REGION: Ntsc o Pal)"""
import os
import sys

import numpy as np

sys.path[:0] = [os.path.dirname(os.path.abspath(__file__)),
                os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "tools")]
os.environ.setdefault("FM", "1")
import songs
from sms import FM, REGION, SYM, VSIZE, Sms, check, emulator, forget

CLK = dict(Ntsc=3579545, Pal=3546893)[REGION]
FNUM = CLK / 72 / 2 ** 19

if len(sys.argv) < 2 and not FM:                             # sin chip: PSG, y el boton no cambia nada
    n = Sms(psg=True).tab(-2).press("U", "A").wait(5).read("s", "fm_det").read("on", "fm_on").read("o", "o_psg").run()
    check("sin chip queda en PSG", [n.mem[k][0] for k in ("s", "on", "o")], [0, 0, 0])
    check("sin chip no se escribe nada", len(n.fm), 0)
    sys.exit()

if len(sys.argv) < 2:
    name = "fmopt"
    forget(name)
    n = Sms(psg=True).read("d", "fm_det").read("on", "fm_on").tab(-2)
    n.press("U", "A").wait(5).read("on1", "fm_on").press("A").wait(5).read("on2", "fm_on")
    n.press("D", "A", "A").wait(25).tab(-1).press("T").wait(200)       # suena TECHNO
    n.tab(1).press("U").wait(3)
    t1 = n.t
    n.press("A").wait(5)
    t2 = n.t
    n.read("on3", "fm_on").wait(200).press("A").wait(100).read("on4", "fm_on").press("A").wait(5)
    n.read("on5", "fm_on").run(save=name)
    m = n.mem
    check("chip detectado y activo", (m["d"][0], m["on"][0]), (1, 1))
    check("la opcion cambia de chip", [m[k][0] for k in ("on1", "on2", "on3", "on4", "on5")], [0, 1, 0, 1, 0])
    late = [r for f, r, v in n.fm if t2 < f < t2 + 180]
    check("en PSG el FM calla", late, [])
    keys = {r: v for f, r, v in n.fm if f <= t2}
    check("todas las notas sueltas al cambiar", ([keys[0x20 + c] & 16 for c in range(6)], keys[0x0E] & 31), ([0] * 6, 0))
    n = Sms().read("on", "fm_on").read("o", "o_psg").run(save=name)
    check("la eleccion queda guardada", (n.mem["on"][0], n.mem["o"][0]), (0, 1))
    # la marca de la opcion aparece por azar en una RAM sin usar: sigue eligiendo FM
    sav = os.path.join(emulator(), "Saves", name + ".sav")
    d = bytearray(open(sav, "rb").read())
    d[SYM["o_mag"] - 0x8000], d[SYM["o_psg"] - 0x8000] = ord("F"), 0xAB
    open(sav, "wb").write(d)
    check("basura en la opcion guardada", Sms().read("on", "fm_on").run(save=name).mem["on"][0], 1)
    forget(name)

    # KICK en una cancion vacia: el canal 5 suena fuerte y grave un cuarto de segundo, y despues calla todo
    n = Sms(psg=True).tab(-2).press("U", "U", "A", "A").wait(20).tab(2).press("A")
    t = n.t
    n.press("S").wait(40).press("S").wait(60).run()
    loud, r, k, a = [], {}, 0, 15
    for f in range(n.t):
        while k < len(n.fm) and n.fm[k][0] <= f:
            r[n.fm[k][1]] = n.fm[k][2]
            k += 1
        hz = ((r.get(0x25, 0) & 1) << 8 | r.get(0x15, 0)) * 2 ** (r.get(0x25, 0) >> 1 & 7) * FNUM
        loud.append(bool(r.get(0x25, 0) & 16) and r[0x35] <= 3 and hz < 120)
    check("el kick tiene cuerpo", sum(loud[t:t + 40]) >= 9, True)
    check("el kick termina", (any(loud[-30:]), r[0x25] & 16), (False, 0))
    noise = [v & 15 for f, v in n.log if v & 0xF0 == 0xF0]
    check("el ruido calla", noise[-1], 15)

    # SYN: la fila FM elige la voz y no toca WAVE
    n = Sms().tab(2).read("a", "s_inst", 8).press("U", "B+U", "B+U").read("b", "s_inst", 8)
    n.press("U", "U", "U", "U", "B+U").read("c", "s_inst", 8).run()
    a, b, c = (n.mem[k] for k in "abc")
    check("voz FM", (b[4] - a[4], a[:4] + a[5:]), (0x20, b[:4] + b[5:]))
    check("WAVE no toca la voz", (c[4] >> 4, (c[4] & 15) - (b[4] & 15) in (0, 1)), (b[4] >> 4, True))
    sys.exit()

i = int(sys.argv[1])
song = songs.SONGS[i]
n = Sms(psg=True).tab(-2).press(*["D"] * i, "A", "A").wait(25).tab(-1)
t0 = n.t
n.press("T")
snaps = []
for _ in range(55):
    n.wait(17)
    f = n.t
    for v in range(3):
        n.read(f"v{v}_{f}", SYM["V0"] + VSIZE * v, VSIZE)
    snaps.append(f)
n.press("T").wait(90).read("on", "fm_on").run()
assert n.mem["on"][0] == 1 and n.late[0] == 0, n.late

# estado de los registros al final de cada cuadro
regs, state, k = {}, {}, 0
for f in range(n.t + 1):
    while k < len(n.fm) and n.fm[k][0] <= f:
        regs[n.fm[k][1]] = n.fm[k][2]
        k += 1
    state[f] = dict(regs)
cents, miss = [], 0
for f in snaps:
    for v in range(3):
        b = n.mem[f"v{v}_{f + v}"] if f"v{v}_{f + v}" in n.mem else n.mem[f"v{v}_{f}"]
        # el cuadro que empieza un paso no escribe las voces: vale el estado de este cuadro o el del siguiente
        best = None
        for s in (state[f + v - 1], state[f + v]):
            if bool(s.get(0x20 + v, 0) & 16) != bool(b[SYM["VOL"]]):
                continue
            if not b[SYM["VOL"]]:
                best = 0
                continue
            hz = ((s[0x20 + v] & 1) << 8 | s[0x10 + v]) * 2 ** (s[0x20 + v] >> 1 & 7) * FNUM
            per = (b[SYM["OUTL"]] | b[SYM["OUTH"]] << 8) * (2 if v == 0 else 1)
            c = abs(1200 * np.log2(hz / (CLK / 32 / per)))
            best = c if best is None else min(best, c)
        if best is None:
            miss += 1
        elif b[SYM["VOL"]]:
            cents.append(best)
cents.sort()
assert cents and cents[int(len(cents) * .9)] < 8, cents[-20:]
end = state[n.t]
assert not any(end.get(0x20 + c, 0) & 16 for c in range(6)), "quedo una nota pegada"
hits = sum(1 for f, r, v in n.fm if r == 0x0E and v & 31 and f > t0)
assert hits > 20
att, latch = [15] * 4, 0                                      # en FM los tonos del PSG no suenan
for f, v in n.log:
    if v & 0x90 == 0x90:
        att[v >> 5 & 3] = v & 15
    assert f <= t0 or att[:3] == [15] * 3, (f, att)
assert att[3] == 15, 'el ruido del PSG sigue sonando con la cancion parada'
per = {}
for f, r, v in n.fm:
    per[f] = per.get(f, 0) + 1
print(f"OK {REGION} {song['name']:9} afinacion {cents[len(cents) // 2]:.1f} cents (90%: {cents[int(len(cents) * .9)]:.1f}), "
      f"{hits} golpes, hasta {max(v for f, v in per.items() if f > t0)} registros por cuadro")
