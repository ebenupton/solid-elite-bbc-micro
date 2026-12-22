#!/usr/bin/env python3
# lvtest.py OLDOUT NEWOUT [N]: the lighting's lv_mul (gfx-light.asm) of two builds' 3-assembled-output
# directories on py65 (bank 4's image, D.CODEH, the quarter squares at QSL/QSH as the loader makes them), for
# every a (0..255) and X in (0, 1, 2, &FF) with N (default 50) random v each: (X A) must be equal (the BBC
# Master port's G3, docs/BACKPORT_LOG.md: python3 6-harness/lvtest.py <b4b51aa's> 3-assembled-output 100)
import sys, re, os, random
from py65.devices.mpu6502 import MPU
def load(out):
    d = {}
    for m in re.finditer(r"'([^']+)':(\d+)L?", open(os.path.join(out, 'flight-symbols.txt')).read()): d.setdefault(m.group(1), int(m.group(2)))
    return d, open(os.path.join(out, 'D.CODEH.bin'), 'rb').read()
def machine(out):
    d, img = load(out)
    mem = bytearray(65536)
    mem[0x8000:0x8000 + len(img)] = img
    QSL = 0xB300 + 0x900
    for n in range(512):
        q = n * n // 4
        mem[QSL + n] = q & 255; mem[QSL + 0x200 + n] = (q >> 8) & 255
    return d, mem
def run(d, mem0, a, x, v, k2):
    mpu = MPU(); mem = bytearray(mem0); mpu.memory = mem
    for i in range(3):
        mem[d['LVL'] + i] = v[i] & 255; mem[d['LVH'] + i] = (v[i] >> 8) & 255
    mem[d['lv_k2']] = k2 & 255; mem[d['lv_k2'] + 1] = (k2 >> 8) & 255
    mem[0x1FE] = 0xFF; mem[0x1FF] = 0xFF        # return to &0000 (+1 = &0000): stop there
    mpu.sp = 0xFD; mpu.pc = d['lv_mul']; mpu.a = a; mpu.x = x
    n = 0
    while mpu.pc != 0x0000 and n < 5000: mpu.step(); n += 1
    assert mpu.pc == 0, "no return"
    return mpu.x, mpu.a, n
od, om = machine(sys.argv[1]); nd, nm = machine(sys.argv[2])
N = int(sys.argv[3]) if len(sys.argv) > 3 else 50
random.seed(1); bad = 0; cnt = 0; so = sn = 0
for a in range(256):
    for x in (0, 1, 2, 0xFF):
        for i in range(N):
            v = [random.choice([0, 1, 0xFF, 0x100, 0x7FFF, 0x8000, 0x8001, 0xFFFF, random.randrange(65536), random.randrange(65536), random.randrange(-0x3FFF, 0x4000) & 0xFFFF]) for _ in range(3)]
            k2 = random.randrange(65536)
            ro = run(od, om, a, x, v, k2); rn = run(nd, nm, a, x, v, k2)
            cnt += 1; so += ro[2]; sn += rn[2]
            if ro[:2] != rn[:2]:
                bad += 1
                if bad < 10: print("DIFF a=%02X x=%02X v=%s k2=%04X old=%s new=%s" % (a, x, [hex(t) for t in v], k2, ro, rn))
print("%d cases, %d differ; instructions per call: old %.1f, new %.1f" % (cnt, bad, so / cnt, sn / cnt))
sys.exit(1 if bad else 0)
