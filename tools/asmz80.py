"""Ensamblador Z80 minimo, sin dependencias.

- secciones .code (ROM), .ram y .sram; .org, .align, .byte, .word, .res, .include
- etiquetas globales (nombre:) y locales (@nombre:), constantes (nombre = expr)
- expresiones: $hex, %binario, 'c', lo(x), hi(x) y operadores de Python
- 'jr' se convierte solo en 'jp' cuando el destino queda lejos o la condicion no existe en jr
"""
import os
import re

R8 = dict(b=0, c=1, d=2, e=3, h=4, l=5, a=7)
R8["(hl)"] = 6
R16 = dict(bc=0, de=1, hl=2, sp=3)
RP = dict(bc=0, de=1, hl=2, af=3)
CC = dict(nz=0, z=1, nc=2, c=3, po=4, pe=5, p=6, m=7)
ALU = dict(add=0, adc=1, sub=2, sbc=3, xor=5, or_=6, cp=7)
ALU["and"], ALU["or"] = 4, 6
ROT = dict(rlc=0, rrc=1, rl=2, rr=3, sla=4, sra=5, srl=7)
PLAIN = dict(nop=[0], rlca=[7], rrca=[15], rla=[0x17], rra=[0x1F], daa=[0x27], cpl=[0x2F], scf=[0x37], ccf=[0x3F],
             halt=[0x76], ret=[0xC9], exx=[0xD9], di=[0xF3], ei=[0xFB], neg=[0xED, 0x44], reti=[0xED, 0x4D],
             retn=[0xED, 0x45], ldi=[0xED, 0xA0], ldd=[0xED, 0xA8], ldir=[0xED, 0xB0], lddr=[0xED, 0xB8],
             outi=[0xED, 0xA3], otir=[0xED, 0xB3], cpir=[0xED, 0xB1])
BASE = dict(code=0x0000, ram=0xC000, sram=0x8000)


class Err(Exception):
    pass


def split(s):
    """Separa por comas fuera de comillas y parentesis."""
    out, cur, depth, q = [], "", 0, None
    for i, ch in enumerate(s):
        if q:
            q = None if ch == q else q
        elif ch == '"' or (ch == "'" and s[i + 2:i + 3] == "'"):
            q = ch
        elif ch in "()":
            depth += 1 if ch == "(" else -1
        elif ch == "," and not depth:
            out.append(cur.strip())
            cur = ""
            continue
        cur += ch
    if cur.strip():
        out.append(cur.strip())
    return out


def strip_comment(s):
    q = None
    for i, ch in enumerate(s):
        if q:
            q = None if ch == q else q
        elif ch == '"' or (ch == "'" and s[i + 2:i + 3] == "'"):
            q = ch
        elif ch == ";":
            return s[:i]
    return s


class Asm:
    def __init__(self):
        self.lines, self.sym, self.long = [], {}, set()

    def load(self, path):
        for i, raw in enumerate(open(path, encoding="utf-8")):
            s, where = strip_comment(raw).strip(), f"{os.path.basename(path)}:{i + 1}"
            m = re.match(r'\.include\s+"(.+)"', s)
            if m:
                self.load(os.path.join(os.path.dirname(path), m.group(1)))
                continue
            m = re.match(r"(@?\w+):\s*(.*)", s)
            if m:
                self.lines.append((where, "label", m.group(1)))
                s = m.group(2)
            if not s:
                continue
            m = re.match(r"(\w+)\s*=\s*(.+)", s)
            if m:
                self.lines.append((where, "equ", (m.group(1), self.compile(m.group(2)))))
                continue
            op, _, rest = s.partition(" ")
            self.lines.append((where, op.lower(), split(rest.strip())))

    cache = {}

    def compile(self, e):
        if e not in self.cache:
            p = re.sub(r"'(.)'", lambda m: str(ord(m.group(1))), e)
            p = re.sub(r"\$([0-9A-Fa-f]+)", r"0x\1", p)
            p = re.sub(r"(?<![\w)])%([01]+)", r"0b\1", p)
            p = re.sub(r"@(\w+)", r"_L_\1", p)
            self.cache[e] = compile(p.replace("/", "//").strip(), e, "eval")
        return self.cache[e]

    def ev(self, e):
        code = self.compile(e) if isinstance(e, str) else e
        env = {}
        for n in code.co_names:
            if n in ("lo", "hi"):
                env[n] = (lambda v: v & 255) if n == "lo" else (lambda v: v >> 8 & 255)
                continue
            k = self.scope + "@" + n[3:] if n.startswith("_L_") else n
            if k in self.sym:
                env[n] = self.sym[k]
            elif self.final:
                raise Err("simbolo sin definir: " + n)
            else:
                env[n] = self.here
        return eval(code, {"__builtins__": {}}, env)

    def b(self, e, lo=-128, hi=255):
        v = self.ev(e)
        if self.final and not lo <= v <= hi:
            raise Err(f"fuera de rango: {e} = {v}")
        return v & 255

    def w(self, e):
        v = self.ev(e)
        if self.final and not -32768 <= v <= 65535:
            raise Err(f"fuera de rango: {e} = {v}")
        return [v & 255, v >> 8 & 255]

    def r8(self, o):
        """Registro de 8 bits -> (prefijo, codigo, [desplazamiento]) o None."""
        if o in R8:
            return [], R8[o], []
        m = re.fullmatch(r"(ix|iy)([hl])", o)
        if m:
            return [0xDD if m.group(1) == "ix" else 0xFD], 4 + (m.group(2) == "l"), []
        m = re.fullmatch(r"\((ix|iy)\s*(?:([+-])(.+))?\)", o)
        if m:
            d = self.b((m.group(2) or "+") + "(" + (m.group(3) or "0") + ")", -128, 127)
            return [0xDD if m.group(1) == "ix" else 0xFD], 6, [d]
        return None

    def r16(self, o, t=R16):
        if o in t:
            return [], t[o]
        if o in ("ix", "iy"):
            return [0xDD if o == "ix" else 0xFD], 2
        return None

    def ins(self, op, a, idx):
        n = len(a)
        a = [x if x.startswith("'") else re.sub(r"\s+", " ", x) for x in a]
        low = [x.lower() for x in a]
        if op in PLAIN and not a:
            return PLAIN[op]
        if op == "ret":
            return [0xC0 | CC[low[0]] << 3]
        if op == "im":
            return [0xED, {"0": 0x46, "1": 0x56, "2": 0x5E}[a[0]]]
        if op == "rst":
            return [0xC7 | self.ev(a[0])]
        if op in ("push", "pop"):
            p, r = self.r16(low[0], RP)
            return p + [(0xC5 if op == "push" else 0xC1) | r << 4]
        if op in ("jp", "call", "jr", "djnz"):
            t = a[-1]
            if op == "jp" and low[0] in ("(hl)", "(ix)", "(iy)"):
                return self.r16(low[0][1:3])[0] + [0xE9]
            cc = CC[low[0]] if n == 2 else None
            if op == "call":
                return [0xCD if cc is None else 0xC4 | cc << 3] + self.w(t)
            if op == "djnz" or op == "jr":
                d = self.ev(t) - self.here - 2
                far = not -128 <= d <= 127
                if op == "djnz":
                    if self.final and far:
                        raise Err("djnz lejos")
                    return [0x10, d & 255]
                if far and self.stable or (cc or 0) > 3:
                    self.long.add(idx)
                if idx not in self.long:
                    if self.final and far:
                        raise Err("jr lejos")
                    return [0x18 if cc is None else 0x20 | cc << 3, d & 255]
            return [0xC3 if cc is None else 0xC2 | cc << 3] + self.w(t)
        if op == "ex":
            k = ",".join(low)
            t = {"de,hl": [0xEB], "af,af'": [0x08], "(sp),hl": [0xE3], "(sp),ix": [0xDD, 0xE3], "(sp),iy": [0xFD, 0xE3]}
            return t[k]
        if op == "in":
            return [0xED, 0x40 | R8[low[0]] << 3] if low[1] == "(c)" else [0xDB, self.b(a[1][1:-1])]
        if op == "out":
            return [0xED, 0x41 | R8[low[1]] << 3] if low[0] == "(c)" else [0xD3, self.b(a[0][1:-1])]
        if op in ("inc", "dec"):
            r = self.r8(a[0])
            if r:
                return r[0] + [(4 if op == "inc" else 5) | r[1] << 3] + r[2]
            p, r = self.r16(low[0])
            return p + [(3 if op == "inc" else 11) | r << 4]
        if op in ROT or op in ("bit", "set", "res"):
            r = self.r8(a[-1])
            code = ROT[op] << 3 if op in ROT else dict(bit=0x40, res=0x80, set=0xC0)[op] | self.ev(a[0]) << 3
            return r[0] + [0xCB] + r[2] + [code | r[1]]
        if op in ALU:
            if n == 2 and self.r16(low[0]):
                p, _ = self.r16(low[0])
                rr = low[1]
                k = 2 if rr == low[0] else R16[rr]
                return p + [9 | k << 4] if op == "add" else [0xED, (0x4A if op == "adc" else 0x42) | k << 4]
            o = a[-1]
            r = self.r8(o)
            if r:
                return r[0] + [0x80 | ALU[op] << 3 | r[1]] + r[2]
            if o.startswith("(") and split(o)[0] == o and o.endswith(")") and re.fullmatch(r"\(\w+\)", o):
                raise Err("modo no valido: " + o)
            return [0xC6 | ALU[op] << 3, self.b(o)]
        if op == "ld":
            d, s = low
            if d == "sp" and s in ("hl", "ix", "iy"):
                return self.r16(s)[0] + [0xF9]
            if d == "a" and s in ("(bc)", "(de)"):
                return [0x0A if s == "(bc)" else 0x1A]
            if s == "a" and d in ("(bc)", "(de)"):
                return [0x02 if d == "(bc)" else 0x12]
            rd, rs = self.r8(a[0] if "(" in a[0] else d), self.r8(a[1] if "(" in a[1] else s)
            mem = lambda x: x.startswith("(") and x.endswith(")") and self.closed(x)
            if rd and rs:
                if rd[1] == 6 and rs[1] == 6:
                    raise Err("ld invalido")
                return (rd[0] or rs[0]) + [0x40 | rd[1] << 3 | rs[1]] + rd[2] + rs[2]
            if rd and not mem(a[1]):
                return rd[0] + [6 | rd[1] << 3] + rd[2] + [self.b(a[1])]
            if d == "a" and mem(a[1]):
                return [0x3A] + self.w(a[1])
            if s == "a" and mem(a[0]):
                return [0x32] + self.w(a[0])
            q = self.r16(d)
            if q:
                if mem(a[1]):
                    return q[0] + ([0x2A] if q[1] == 2 else [0xED, 0x4B | q[1] << 4]) + self.w(a[1])
                return q[0] + [1 | q[1] << 4] + self.w(a[1])
            q = self.r16(s)
            if q and mem(a[0]):
                return q[0] + ([0x22] if q[1] == 2 else [0xED, 0x43 | q[1] << 4]) + self.w(a[0])
        raise Err(f"instruccion no valida: {op} {', '.join(a)}")

    @staticmethod
    def closed(x):
        """'(a)+(b)' no es una direccion; '(a+b)' si."""
        d = 0
        for i, ch in enumerate(x):
            d += (ch == "(") - (ch == ")")
            if d == 0:
                return i == len(x) - 1

    def run(self, final, stable):
        self.final, self.stable = final, stable
        self.pc, self.sec, self.scope = dict(BASE), "code", ""
        self.psg = []                                         # direcciones de cada 'out (PSG),a', para las pruebas
        self.out, seen = bytearray(b"\xff" * 0x8000), set()
        self.used = bytearray(0x8000)
        for idx, (where, op, a) in enumerate(self.lines):
            self.here = pc = self.pc[self.sec]
            try:
                if op == "label":
                    k = self.scope + a if a[0] == "@" else a
                    if a[0] != "@":
                        self.scope = a
                    if k in seen:
                        raise Err("etiqueta repetida: " + k)
                    seen.add(k)
                    self.sym[k] = pc
                    continue
                if op == "equ":
                    self.sym[a[0]] = self.ev(a[1])
                    continue
                if op in (".code", ".ram", ".sram"):
                    self.sec = op[1:]
                    continue
                if op == ".org":
                    self.pc[self.sec] = self.ev(a[0])
                    continue
                if op == ".align":
                    k = self.ev(a[0])
                    self.pc[self.sec] = (pc + k - 1) // k * k
                    continue
                if op == ".res":
                    self.pc[self.sec] = pc + self.ev(a[0])
                    continue
                if op == ".byte":
                    data = []
                    for x in a:
                        data += x[1:-1].encode() if x[0] == '"' else [self.b(x)]
                elif op == ".word":
                    data = sum((self.w(x) for x in a), [])
                else:
                    data = self.ins(op, a, idx)
                    if bytes(data) == b"\xd3\x7f":
                        self.psg.append(pc)
                if self.sec != "code":
                    raise Err("codigo fuera de .code")
                end = pc + len(data)
                if end > 0x7FF0:
                    raise Err("ROM fija llena")
                if any(self.used[pc:end]):
                    raise Err(f"codigo superpuesto en ${pc:04X}")
                self.out[pc:end] = bytes(data)
                self.used[pc:end] = b"\1" * len(data)
                self.pc["code"] = end
            except (Err, KeyError, TypeError, SyntaxError, IndexError) as e:
                raise SystemExit(f"{where}: {type(e).__name__} {e}")


def assemble(path):
    a = Asm()
    a.load(path)
    prev = None
    for i in range(40):
        a.run(False, i > 1)
        now = (dict(a.sym), len(a.long))
        if now == prev and i > 2:
            break
        prev = now
    a.run(True, True)
    assert dict(a.sym) == now[0], "el ensamblado no converge"
    return a
