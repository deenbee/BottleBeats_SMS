"""Reproduce una demo entera en modo cancion y mide tempo, orden, afinacion y uso de los canales del PSG.
Uso: python tests/test_audio.py 0..13 [salida.wav]    (variable REGION: Ntsc o Pal)"""
import os
import sys
import wave

import numpy as np

sys.path[:0] = [os.path.dirname(os.path.abspath(__file__)),
                os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "tools")]
os.environ["FM"] = "0"                                                       # consola sin YM2413
import songs
from sms import REGION, SYM, VSIZE, Sms

CLK, LINES = dict(Ntsc=(3579545, 262), Pal=(3546893, 313))[REGION]
FPS = CLK / 228 / LINES
FS = 44100
i = int(sys.argv[1])
song = songs.SONGS[i]
bars = len(song["order"])
frames = int(bars * 16 * FPS * 15 / song["bpm"])

n = Sms(psg=True).tab(-2).press(*["D"] * i, "A", "A").wait(25).tab(-1)      # DEMO y despues SONG
t0 = n.t
n.press("T")
for f in range(0, frames + 60, 31):                                          # primo: no coincide con ningun paso
    n.wait(27).read(f"p{n.t}", "vis_step", 3)
    for v in range(3):                                                       # periodo, volumen, onda, nota y efecto
        n.read(f"v{v}_{n.t}", SYM["V0"] + VSIZE * v, VSIZE)
n.read("play", "play").read("bpm", "s_bpm").read("name", "s_name", 8).run()
assert n.mem["play"] == b"\x02" and n.mem["bpm"][0] == song["bpm"]
assert n.mem["name"].decode().strip() == song["name"], n.mem["name"]
assert n.late[0] == 0, n.late

# --- tempo y orden: posicion total segun el ROM contra la teorica
xs, ys, wraps, prev = [], [], 0, -1
for k, v in n.mem.items():
    if k[0] == "p" and k[1:].isdigit():
        step, pat, pos = v
        if pos * 16 + step < prev:
            wraps += 1
        prev = pos * 16 + step
        assert pat == song["order"][pos] - 1, (pos, pat)
        xs.append(int(k[1:]))
        ys.append(prev + wraps * bars * 16)
bpm = np.polyfit(xs, ys, 1)[0] * FPS * 60 / 4
assert wraps == 1, "la cancion no volvio al inicio"
assert abs(bpm - song["bpm"]) < 0.25, bpm

# --- afinacion de los synths: voces sin efecto, vibrato ni desafinado
S = {k: SYM[k] for k in ("NOTE", "FX", "OUTL", "OUTH", "TIME", "STAGE", "INST")}
cents = []
for k, v in n.mem.items():
    if k[:2] in ("v1", "v2") and v[S["STAGE"]] and not v[S["FX"]] and v[S["TIME"]] < 12 and not (song["inst"] + songs.INST2)[v[S["INST"]] // 8][7]:
        per = v[S["OUTL"]] | v[S["OUTH"]] << 8
        cents.append(1200 * np.log2(CLK / (32 * per) / (440 * 2 ** ((36 + v[S["NOTE"]] - 69) / 12))))
assert not cents or max(map(abs, cents)) < 20, max(map(abs, cents))

# --- PSG: decodifica los registros cuadro a cuadro y sintetiza
by = {}
for f, v in n.log:
    by.setdefault(f, []).append(v)
att, per, ctrl, latch = [15] * 4, [1] * 3, 0xE4, 0
spf, out, use = FS / FPS, [[] for _ in range(4)], np.zeros((4, 16), int)
ph, nph, deep = [0.0] * 3, 0.0, 0
lf = [0x8000]
for _ in range(57336):
    s = lf[-1]
    lf.append(s >> 1 | ((s ^ s >> 3) & 1) << 15)
WHITE, PERIODIC = np.array(lf) & 1, np.array([0] * 15 + [1])
for f in range(min(by), n.t):
    for v in by.get(f, []):
        if v & 0x80:
            latch = v >> 4 & 7
            c = latch >> 1
            if latch & 1:
                att[c] = v & 15
            elif c == 3:
                ctrl, nph = v, 0.0
            else:
                per[c] = per[c] & 0x3F0 | v & 15
        elif latch & 1 == 0 and latch < 6:
            per[latch >> 1] = per[latch >> 1] & 15 | (v & 63) << 4
    if f < t0:
        continue
    m = int((f - t0 + 1) * spf) - int((f - t0) * spf)
    k = np.arange(m)
    for c in range(3):
        use[c][att[c]] += 1
        assert att[c] == 15 or per[c] >= 8, (f, c, per[c])                  # nada inaudible ni constante
        inc = CLK / (32 * max(per[c], 1)) / FS
        out[c].append((((ph[c] + k * inc) % 1) < 0.5) * (0 if att[c] == 15 else 10 ** (-att[c] / 10)))
        ph[c] = (ph[c] + m * inc) % 1
    use[3][att[3]] += 1
    r = ctrl & 3
    inc = CLK / (32 * per[2] if r == 3 else 512 << r) / FS
    s = WHITE if ctrl & 4 else PERIODIC
    deep += r == 3 and att[3] < 15
    out[3].append(s[((nph + k * inc) % len(s)).astype(int)] * (0 if att[3] == 15 else 10 ** (-att[3] / 10)))
    nph = (nph + m * inc) % len(s)
o = [np.concatenate(x).astype(float) for x in out]
db = [round(float(20 * np.log10(max(float(np.std(x)), 1e-6))), 1) for x in o]
mix = sum(o)
mix -= np.convolve(mix, np.ones(1100) / 1100, "same")
if len(sys.argv) > 2:
    with wave.open(sys.argv[2], "wb") as h:
        h.setnchannels(1), h.setsampwidth(2), h.setframerate(FS)
        h.writeframes((mix / np.abs(mix).max() * 0.9 * 32767).astype("<i2").tobytes())
sp = np.abs(np.fft.rfft(mix)) ** 2
fr = np.fft.rfftfreq(len(mix), 1 / FS)
bands = [round(100 * float(sp[(fr >= a) & (fr < b)].sum() / sp.sum())) for a, b in ((20, 110), (110, 500), (500, 2500), (2500, 20000))]
assert all(d > -40 for d in db), db
print(f"OK {REGION} {song['name']:9} {bpm:.2f} BPM (pedido {song['bpm']}), {bars} compases + bucle, afinacion "
      f"{max(map(abs, cents), default=0):.0f} cents, dB tonos y ruido {db}, bajo profundo {100 * deep // (n.t - t0)}%, "
      f"energia <110/<500/<2500/agudos {bands}")
