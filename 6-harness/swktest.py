#!/usr/bin/env python3
# swktest.py [OUTDIR [N]]: the painter's r_swk (gfx-raster_disc.asm: a strip in black) against r_sw with A = 0
# on py65, from the flight code's bank 7 image (D.CODEC), for N (default 20000) random rows and spans (seven in
# ten short, the rest anywhere) over a random screen: the screens must be identical (the BBC Master port's D4,
# docs/BACKPORT_LOG.md)
import sys, re, os, random
from py65.devices.mpu6502 import MPU
out = sys.argv[1] if len(sys.argv) > 1 else '3-assembled-output'; N = int(sys.argv[2]) if len(sys.argv) > 2 else 20000
sy = {}
for m in re.finditer(r"'([^']+)':(\d+)L?", open(os.path.join(out, 'flight-symbols.txt')).read()): sy.setdefault(m.group(1), int(m.group(2)))
img = open(os.path.join(out, 'D.CODEC.bin'), 'rb').read()
base = bytearray(65536); base[0x8000:0x8000 + len(img)] = img
def run(mem, entry, a, x, y):
    mpu = MPU(); mpu.memory = mem
    mem[0x1FE] = 0xFF; mem[0x1FF] = 0xFF
    mpu.sp = 0xFD; mpu.pc = entry; mpu.a = a; mpu.x = x; mpu.y = y
    n = 0
    while mpu.pc != 0 and n < 20000: mpu.step(); n += 1
    assert mpu.pc == 0, 'runaway at %04X' % mpu.pc
    return n
random.seed(2); bad = 0; cs = ck = 0
for i in range(N):
    row = random.randrange(192)
    x = random.randrange(256); y = random.randrange(256)
    if random.random() < 0.7: y = min(255, x + random.randrange(12))
    if x > y: x, y = y, x
    m0 = bytearray(base)
    for a in range(0x1000, 0x4000): m0[a] = random.randrange(256)
    # r_rowp's set-up for the row on buffer 0 (screen &1000): RZ_Y, RZ_PA, RZ_PB, RZ_PP
    m0[0x17] = row; lo = row & 7; hi = 0x10 + 2 * (row >> 3)
    m0[0x10] = lo; m0[0x11] = hi; m0[0x12] = lo; m0[0x13] = hi + 1; m0[0x14] = lo
    m1 = bytearray(m0)
    cs += run(m0, sy['r_sw'], 0, x, y)
    ck += run(m1, sy['r_swk'], 0x55, x, y)
    if m0[0x1000:0x4000] != m1[0x1000:0x4000]:
        bad += 1
        if bad < 6:
            d = [hex(0x1000 + k) for k in range(0x3000) if m0[0x1000 + k] != m1[0x1000 + k]][:6]
            print('DIFF row %d x %d y %d at %s' % (row, x, y, d))
print('%d cases, %d differ; instructions r_sw %.1f, r_swk %.1f' % (N, bad, cs / N, ck / N))
sys.exit(1 if bad else 0)
