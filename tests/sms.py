"""Maneja el ROM dentro de Mesen (modo --testrunner): botones, memoria, capturas y registro del PSG.

Usa una copia portable de Mesen en una carpeta temporal para no tocar tu configuracion.
"""
import os
import shutil
import subprocess
import tempfile
import uuid

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BUILD = os.environ.get("BUILD", os.path.join(ROOT, "build"))
ROM = os.path.join(BUILD, "bottlebeats.sms")
SYM = {}
REGION = os.environ.get("REGION", "Ntsc")                 # Ntsc o Pal
FM = os.environ.get("FM", "1") == "1"                       # 0 = consola sin YM2413
for _l in open(os.path.join(BUILD, "symbols.txt")):
    _v, _k = _l.split()
    SYM[_k] = int(_v, 16)
VSIZE = SYM["VSIZE"]
# A = boton 2, B = boton 1, T = pausa
KEYS = dict(A="two", B="one", T="pause", U="up", D="down", L="left", R="right")

LUA = r"""
local dbg = emu.memType.smsDebug
local EV, LAST = {%(events)s}, %(last)d
local n, held, late, latemax, watch, missed = 0, {}, 0, 0, false, 0
local log, vidmax = {}, 0
local function hex(s) return (s:gsub('.', function(c) return string.format('%%02x', c:byte()) end)) end
emu.addEventCallback(function() emu.setInput(held, 0) end, emu.eventType.inputPolled)
local function line() return emu.getState()['vdp.scanline'] end
-- fin del bloque de video: tiene que caer en el borde (linea 192 en adelante)
emu.addMemoryCallback(function()
  if n < 8 then return end
  local s = line()
  if s < 192 then late = late + 1 end
  if s > vidmax then vidmax = s end
end, emu.callbackType.exec, %(audio)d, %(audio)d)
-- cuadro perdido: llega la interrupcion y el bucle principal no termino
emu.addMemoryCallback(function()
  if watch then missed = missed + 1 end
end, emu.callbackType.exec, %(novid)d, %(novid)d)
-- linea en que la carrera empieza cada etapa del cuadro
local stages, smax = {%(stages)s}, {}
for i, a in ipairs(stages) do
  smax[i] = -99
  emu.addMemoryCallback(function()
    if not watch then return end
    local s = line()
    if s >= 192 then s = s - %(lines)d end
    if s > smax[i] then smax[i] = s end
  end, emu.callbackType.exec, a, a)
end
-- division de la carrera: linea y punto de cada cambio de tabla
local hn, hbad, hmax, hl = 0, 0, -1, 0
emu.addMemoryCallback(function()
  if not watch then return end
  local st = emu.getState()
  local l = st['vdp.scanline']
  hn = hn + 1
  if l < 85 or l > 187 or l %% 2 == 0 or (l ~= hl + 2 and l ~= 85) then hbad = hbad + 1 end
  hl = l
  if st['vdp.cycle'] > hmax then hmax = st['vdp.cycle'] end
end, emu.callbackType.exec, %(split)d, %(split)d)
if %(psg)s then
  for _, a in ipairs({%(psgouts)s}) do
    emu.addMemoryCallback(function() log[#log+1] = string.format('%%d %%x', n, emu.getState()['cpu.a']) end,
      emu.callbackType.exec, a, a)
  end
  if %(fmw)d > 0 then
    emu.addMemoryCallback(function()
      local st = emu.getState()
      log[#log+1] = string.format('%%d %%x', n, 0x10000 + (st['cpu.e'] %% 256) * 256 + st['cpu.a'])
    end, emu.callbackType.exec, %(fmw)d, %(fmw)d)
  end
end
emu.addEventCallback(function()
  n = n + 1
  local e = EV[n]
  if e then for _, x in ipairs(e) do
    if x[1] == 'k' then held = x[2]
    elseif x[1] == 'm' then watch = x[2]
    elseif x[1] == 'w' then for i, v in ipairs(x[3]) do emu.write(x[2] + i - 1, v, dbg) end
    elseif x[1] == 'p' then for i, v in ipairs(x[2]) do emu.write(i - 1, v, emu.memType.smsPaletteRam) end
    elseif x[1] == 'r' then
      local t = {}
      for i = 0, x[4] - 1 do t[#t+1] = string.format('%%02x', emu.read(x[3] + i, x[5] and emu.memType[x[5]] or dbg)) end
      print('READ ' .. x[2] .. ' ' .. table.concat(t))
    elseif x[1] == 's' then print('SHOT ' .. x[2] .. ' ' .. hex(emu.takeScreenshot())) end
  end end
  if n == LAST then
    print('LATE ' .. late .. ' ' .. vidmax)
    print('MISS ' .. missed)
    print('STAG ' .. table.concat(smax, ' '))
    print('SPLT ' .. hn .. ' ' .. hbad .. ' ' .. hmax)
    for i = 1, #log, 400 do print('PSG ' .. table.concat(log, ';', i, math.min(#log, i + 399))) end
    emu.stop(0)
  end
end, emu.eventType.endFrame)
"""


def emulator():
    """Copia portable de Mesen (se crea una sola vez) con un control conectado y la RAM en estado aleatorio."""
    d = os.path.join(tempfile.gettempdir(), "bottlebeats_sms_mesen_" + REGION.lower() + ("_fm" if FM else "_psg"))
    exe = os.path.join(d, "Mesen.exe")
    if not os.path.exists(exe):
        os.makedirs(d, exist_ok=True)
        shutil.copy(os.environ.get("MESEN", os.path.join(ROOT, "Mesen.exe")), exe)
    cfg = os.path.join(d, "settings.json")
    if not os.path.exists(cfg):
        with open(cfg, "w") as f:
            f.write('{"Sms": {"Region": "' + REGION + '", "RamPowerOnState": "Random", "EnableFmAudio": ' + str(FM).lower() + ', "Port1": {"Type": "SmsController"}}}')
    return d


def forget(name):
    """Borra el ROM y el guardado de una corrida de prueba."""
    d = emulator()
    for f in (os.path.join(d, name + ".sms"), os.path.join(d, "Saves", name + ".sav")):
        if os.path.exists(f):
            os.remove(f)


class Sms:
    def __init__(self, psg=False, splash=False):
        self.t, self.ev, self.psg, self.names = 8, {}, psg, []
        self.at = 0
        if not splash:                                                  # salta la pantalla de inicio con el boton 2
            self.key("A").wait(36).key("").wait(50)

    def _add(self, s):
        self.ev.setdefault(self.t, []).append(s)

    def wait(self, n):
        self.t += n
        return self

    def key(self, keys):
        """Deja pulsados esos botones hasta el proximo cambio."""
        self._add("{'k',{" + ",".join(f"{KEYS[k]}=true" for k in keys) + "}}")
        return self

    def _step(self, keys, frames=3):
        self.key(keys)
        self.t += frames

    def press(self, *seq):
        """'B+R' mantiene 1 y pulsa derecha. 'S+R' abre la capa 1+2 y pulsa derecha. 'S' solo: 1+2 y soltar."""
        for k in seq:
            if k[0] == "S":
                self._step("B")
                self._step("BA")
                if len(k) > 1:
                    self._step("BA" + k[2])
                    self._step("BA")
                self._step("B")
            elif "+" in k:
                self._step(k[0])
                self._step(k[0] + k[2])
                self._step(k[0])
            else:
                self._step(k)
            self._step("")
        return self

    def tab(self, n):
        """Avanza (o retrocede) n pestanas."""
        # sin contar ROL, que esta entre TRK y SYN
        for _ in range(abs(n)):
            to = (self.at + (1 if n > 0 else -1)) % 7
            self.press(*["S+R" if n > 0 else "S+L"] * (2 if {self.at, to} == {1, 2} else 1)).wait(20)
            self.at = to
        return self

    def read(self, name, addr, size=1):
        self._add("{'r','%s',%d,%d}" % (name, SYM.get(addr, addr), size))
        self.t += 1
        return self

    def poke(self, addr, vals):
        self._add("{'w',%d,{%s}}" % (SYM.get(addr, addr), ",".join(map(str, vals))))
        return self

    def palette(self, vals):
        """Pisa la paleta de fondo, como al cargar un estado guardado de otra version."""
        self._add("{'p',{%s}}" % ",".join(map(str, vals)))
        return self

    def read_palette(self, name):
        self._add("{'r','%s',0,16,'smsPaletteRam'}" % name)
        self.t += 1
        return self

    def read_line(self, name, row):
        """Los 32 tiles de una fila de la pantalla, 2 bytes cada uno."""
        self._add("{'r','%s',%d,64,'smsVideoRam'}" % (name, 0x3800 + row * 64))
        self.t += 1
        return self

    def read_tiles(self, name):
        """Los tiles 256 a 447."""
        self._add("{'r','%s',%d,%d,'smsVideoRam'}" % (name, 0x2000, 192 * 32))
        self.t += 1
        return self

    def miss(self, on):
        self._add("{'m',%s}" % ("true" if on else "false"))
        return self

    def shot(self, path):
        self.names.append(path)
        self._add("{'s','%d'}" % (len(self.names) - 1))
        self.t += 1
        return self

    def run(self, save=None):
        """save: nombre para conservar la RAM con bateria entre corridas; si no, empieza sin guardado."""
        d = emulator()
        name = save or f"run{uuid.uuid4().hex}"
        rom = os.path.join(d, name + ".sms")
        shutil.copy(ROM, rom)
        ev = ",".join(f"[{t}]={{{','.join(v)}}}" for t, v in self.ev.items())
        fd, p = tempfile.mkstemp(".lua", dir=d)
        with os.fdopen(fd, "w") as f:
            f.write(LUA % dict(
                events=ev, last=self.t + 2, audio=SYM["irq@audio"], novid=SYM["irq@novid"], split=SYM["line_irq@set"],
                lines=262 if REGION == "Ntsc" else 313, fmw=SYM.get("fm_w", 0), psg="true" if self.psg else "false",
                psgouts=",".join(str(v) for k, v in SYM.items() if k.startswith("psgout")),
                stages=",".join(str(SYM[k]) for k in ("race_logic", "race_tables", "race_sprites", "race_frame"))))
        try:
            r = subprocess.run([os.path.join(d, "Mesen.exe"), "--testrunner", rom, p],
                               capture_output=True, text=True, timeout=120, cwd=d)
        finally:
            os.remove(p)
            if not save:
                forget(name)
        self.mem, self.log, self.fm, self.late = {}, [], [], None
        for l in r.stdout.splitlines():
            k, _, v = l.partition(" ")
            if k == "READ":
                n, h = v.split()
                self.mem[n] = bytes.fromhex(h)
            elif k == "SHOT":
                i, h = v.split()
                open(self.names[int(i)], "wb").write(bytes.fromhex(h))
            elif k == "MISS":
                self.missed = int(v)
            elif k == "STAG":
                self.stages = tuple(map(int, v.split()))
            elif k == "SPLT":
                self.split = tuple(int(float(x)) for x in v.split())
            elif k == "LATE":
                self.late = tuple(map(int, v.split()))
            elif k == "PSG":
                for a, b in (x.split() for x in v.split(";")):
                    b = int(b, 16)                                      # el bit 16 marca los registros del YM2413
                    if b >> 16:
                        self.fm.append((int(a), b >> 8 & 255, b & 255))
                    else:
                        self.log.append((int(a), b))
        assert self.late is not None, r.stdout[-2000:] + r.stderr
        return self


def check(name, got, want):
    assert got == want, f"{name}: {got} != {want}"
    print("ok", name)
