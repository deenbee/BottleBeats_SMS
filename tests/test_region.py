"""Enciende el ROM varias veces y comprueba que detecte la consola. REGION: Ntsc o Pal."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sms import REGION, SYM, Sms

got = [Sms().read("r", "region").read("b", "base", 2).run().mem for _ in range(12)]
want = (["Ntsc", "Pal"].index(REGION), SYM["BASE_NTSC"] if REGION == "Ntsc" else SYM["BASE_PAL"])
got = {(m["r"][0], int.from_bytes(m["b"], "little")) for m in got}
assert got == {want}, (got, want)
print("ok", REGION, "detectada en 12 encendidos")
