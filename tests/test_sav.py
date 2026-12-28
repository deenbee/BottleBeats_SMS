"""Prueba tools/sav2demo.py de punta a punta: compone en la ROM, convierte el .sav o un estado, arma otra ROM y compara lo que suena."""
import os
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path[:0] = [HERE, os.path.join(ROOT, "tools")]
import sav2demo
import sms
from sms import Sms, check, emulator, forget

# un estado de Mesen (.mss) unos cuadros antes de terminar: solo se puede crear mientras corre la CPU
sms.LUA += """
local made = false
emu.addMemoryCallback(function()
  if not made and n >= LAST - 4 then
    made = true
    print('MSS ' .. hex(emu.createSavestate()))
  end
end, emu.callbackType.exec, %(audio)d, %(audio)d)
"""
run0 = subprocess.run


def run(*a, **k):
    """Guarda en T/estado.mss el estado de la ultima corrida."""
    r = run0(*a, **k)
    for l in (r.stdout or "").splitlines():
        if l.startswith("MSS "):
            open(os.path.join(T, "estado.mss"), "wb").write(bytes.fromhex(l[4:]))
    return r


subprocess.run = run
T = tempfile.mkdtemp(prefix="bottlebeats_sav_")


def tool(*a):
    r = subprocess.run([sys.executable, os.path.join(T, "tools", a[0]), *a[1:]], capture_output=True, text=True)
    return r.returncode, r.stdout + r.stderr


def use(d):
    """Las proximas corridas usan la ROM de d/build."""
    sms.ROM = os.path.join(d, "build", "bottlebeats.sms")
    sms.SYM.clear()
    for l in open(os.path.join(d, "build", "symbols.txt")):
        v, k = l.split()
        sms.SYM[k] = int(v, 16)


def play(n, save=None):
    """Toca la cancion desde el principio y devuelve los registros de los dos chips, sin la hora."""
    n.wait(30).poke("frame", [8]).poke("fm_tick", [0])      # contadores libres: buzz, octave y el segundo canal FM
    t = n.t
    n.press("T").wait(900).run(save=save)
    return [v for f, v in n.log if f > t], [v[1:] for v in n.fm if v[0] > t]


try:
    for d in ("src", "tools", "assets"):
        shutil.copytree(os.path.join(ROOT, d), os.path.join(T, d), ignore=shutil.ignore_patterns("__pycache__"))
    P = sms.SYM["s_pat"]
    # ACID con cambios: tempo, volumen, el instrumento F retocado y en uso, y un patron que no esta en SONG
    forget("compuesta")
    n = Sms().tab(-2).press("D", "D", "D", "D", "A", "A").wait(20)
    n.poke("s_bpm", [141]).poke("s_mix", [3]).poke(sms.SYM["s_inst"] + 15 * 8, [2, 5, 9, 12]).poke(P + 32, [20]).poke(P + 48, [15])
    n.poke("s_pat2", [255, 0, 16, 4, 64, 8, 16, 2, 1, 128, 16, 32, 0, 6, 16, 0] + [255, 0, 0, 4] + [0] * 12).poke("s_mix2", [0, 5])
    n.poke(P + 31 * 176, [1]).wait(10).run(save="compuesta")
    sav = os.path.join(emulator(), "Saves", "compuesta.sav")
    before = open(sav, "rb").read()
    head, pats, extra, notes = sav2demo.convert(before)
    state = open(os.path.join(T, "estado.mss"), "rb").read()
    check("el estado guardado da lo mismo que el .sav", (state[:3], sav2demo.convert(state) == (head, pats, extra, notes)), (b"MSS", True))
    check("avisa lo que cambia", [s.split(":")[0].split(" pasa")[0] for s in notes], ["quedan afuera los patrones que no estan en SONG", "el instrumento F"])
    check("segunda pagina de bateria", (head[7], len(extra), extra[0], list(extra[-8:])), (1, len(pats) * 32 + 8, 255, [0, 5] + [0] * 6))
    check("tempo y volumen", (head[4], head[0x70]), (141, 3))
    r, o = tool("sav2demo.py", sav, "mi", "tema")
    check("agrega la demo", (r, os.listdir(os.path.join(T, "demos"))), (0, ["01_mi_tema.json"]))
    check("rechaza titulos largos", tool("sav2demo.py", sav, "UN TITULO DEMASIADO LARGO")[0], 1)
    bad = os.path.join(T, "malo.sav")
    open(bad, "wb").write(bytes(8192))
    check("rechaza un .sav sin cancion", tool("sav2demo.py", bad, "X")[0], 1)
    r, o = tool("build.py")
    assert r == 0, o
    # la original, desde su .sav, y la demo cargada en la ROM nueva: mismos registros en los dos chips
    x = play(Sms(psg=True).tab(-3), save="compuesta")
    use(T)
    m = Sms(psg=True).tab(-2).press("R", *"D" * 6).read("fila", "cury", 5).press("A", "A").wait(20).read("bpm", "s_bpm").tab(-1)
    y = play(m)
    check("la demo nueva carga", (m.mem["fila"][4], m.mem["bpm"][0]), (14, 141))
    for c, a, b in zip(("PSG", "FM"), x, y):
        q = min(len(a), len(b)) - 40
        assert q > 200, (c, len(a), len(b))
        check(f"suena igual en {c} ({q} registros)", a[:q] == b[:q], True)

    # muchas demos: la ROM pasa a 256 KB y la ultima carga
    for i in range(2, 41):
        shutil.copy(os.path.join(T, "demos", "01_mi_tema.json"), os.path.join(T, "demos", f"{i:02d}_copia.json"))
    r, o = tool("build.py")
    assert r == 0, o
    use(T)
    rom = open(sms.ROM, "rb").read()
    check("ROM de 256 KB con suma correcta", (len(rom), rom[0x7FFA] | rom[0x7FFB] << 8), (262144, sum(rom[:0x7FF0]) + sum(rom[0x8000:]) & 0xFFFF))
    n = Sms().tab(-2).press("L").read("ult", "cury", 5).press("U", "U").read("c", "cury", 5).press("L", "R", "R", "R").read("p", "cury", 5)
    n.poke("cury", [0, 0, 0, 0, 53]).press("D", "U", "A", "A").wait(20).read("bpm", "s_bpm").read("pat", P, 176).run()
    m = n.mem
    check("paginas con vuelta", (m["ult"][4], m["c"][4], m["p"][4]), (48, 46, 6))
    check("la ultima demo carga", (m["bpm"][0], m["pat"]), (141, pats[0]))
finally:
    forget("compuesta")
    shutil.rmtree(T, ignore_errors=True)
