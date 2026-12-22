#!/usr/bin/env python3
# bmap.py [OUT.md]: the port's memory map as built (docs/memory-map.md, "The
# map"), from the build's symbols (3-assembled-output/<assembly>-symbols.txt),
# the constants of elite-map.asm and gfx-rws.asm and the generated
# gfx-faces.asm, and the sizes the assemblies print (compile.txt): every
# place in main RAM and in the four sideways RAM banks, with its addresses,
# what it holds, and the bytes used and free. Run by the Makefile after
# mapcheck.py; writes 3-assembled-output/memory-map.md (or OUT.md), the
# table that docs/memory-map.md's map is.
import re, sys

OUT = "3-assembled-output/"
SRC = "1-source-files/main-sources/"
dest = sys.argv[1] if len(sys.argv) > 1 else OUT + "memory-map.md"


def syms(name):
    d = {}
    for m in re.finditer(r"'([^']+)':(-?\d+)", open(OUT + name + "-symbols.txt").read()):
        d.setdefault(m.group(1), int(m.group(2)))
    return d


def constants(files):
    out = {}
    for f in files:
        for l in open(f, encoding="latin-1"):
            m = re.match(r"^\s*([A-Za-z_][\w%]*)\s*=\s*([^\\]+)", l)
            if not m:
                continue
            e = re.sub(r"&([0-9A-Fa-f]+)", r"0x\1", m.group(2)).strip()
            e = re.sub(r"\bDIV\b", "//", e)
            e = re.sub(r"\bAND\b", "&", e).replace("%", "_P")
            try:
                out[m.group(1).replace("%", "_P")] = eval(e, {}, dict(out))
            except Exception:
                pass
    return out


C = constants([SRC + "elite-map.asm", SRC + "gfx-rws.asm", SRC + "gfx-faces.asm", SRC + "gfx-glue.asm"])
LD, FL, DK, B5, B6 = syms("loader"), syms("flight"), syms("docked"), syms("bank5"), syms("bank6")
cp = open(OUT + "compile.txt", encoding="latin-1").read()


def printed(pat):
    m = re.search(pat, cp)
    return [int(x, 16) for x in m.groups()] if m else None


rows = []


def row(space, start, end, what, used=None):
    """[start, end) holding what, used bytes from start (None: all)"""
    n = end - start
    u = n if used is None else used
    rows.append((space, start, end, what, u, n - u))


progm, progm_end = C["PROGM_P"], C["PROGM_END_P"]
resa_end, = printed(r"Resident block A: &0400-&([0-9A-F]+)")
row("main RAM", 0x0000, 0x0100, "zero page: the game's (the rasteriser's &06-&27 and the frame layer's &D2-&E1 during a frame, which keeps the game's XX0, INF and K3+10 across it)")
row("main RAM", 0x0100, 0x0200, "the stack, down from `&01FF`, and `XX3`, the heap of projected vertices, up from `&0100`, sharing the page as in the original (as measured over the gate's runs and an eight-session soak, `page1Watch`: in flight the stack down to `&01BA` and `XX3` up to `&016F`, 74 bytes untouched; docked the stack down to `&01B1`, `XX3` up to `&0193` and the filing system's writes up to `&010B`, 29 untouched)")
row("main RAM", 0x0300, 0x03D0, "`UP`, the game's workspace")
row("main RAM", 0x0400, C["PFVA_P"], "resident block A (`elite-resident.asm`): `BANKS`, the far calls, `PCLI` with `dfsin`, `dfsout`, `pload`, `WRCHR`, `BRKR`, the last saved commander and the break handler, `IRQG`", resa_end + 1 - 0x0400)
pfva_used = FL.get("PFVA_END%", C["PFVA_P"]) - C["PFVA_P"]
row("main RAM", C["PFVA_P"], C["GLUE_P"], "the circle engine's variables (main low: `gfx-merid.asm`)", pfva_used)
row("main RAM", C["GLUE_P"], 0x07C0, "the glue: the trampolines into bank 5, `GCALL`; then `pcb_o`, the circle engine's table that banks 4 and 6 read (main: `gfx-merid.asm`)", LD["pcb_o"] + 5 - C["GLUE_P"])
row("main RAM", 0x07C0, 0x0800, "`SNE`, `UNIV`")
row("main RAM", 0x0880, 0x08C0, "`QQ16`")
row("main RAM", 0x0900, 0x0D00, "`K%` and the line heaps (the loader's `LOAD` at `&0B00` before the game)")
row("main RAM", 0x0D7A, 0x0D9E, "`CATD`")
row("main RAM", 0x0E00, 0x0FD3, "`WP`")
row("main RAM (flight)", FL["SUNPK"], FL["SUNPF"] + 1, "the parked sun, `SUNPK` and `SUNPF`, in `WP`'s tail (DFS's catalogue's end between disc commands: `CATD` reads it back before each one, and `ovload` keeps `WP` across an overlay's load)")
row("main RAM", C["BUF0"], C["SCREEN_P"], "buffer 0 (DFS's page `&1000` between disc commands kept in bank 5, `DFSTAIL%`; `STAGE%` from `&1600` during a load)")
row("main RAM", C["SCREEN_P"], C["PANEL_P"], "buffer 1, the screen")
row("main RAM", C["PANEL_P"], C["PANEL_P"] + C["PANELROWS"] * 0x100, "the dashboard (`P.DIALS`)")
row("main RAM", C["RUPT_P"], progm, "the rupture (`elite-rupture.asm`, copied there by the loader): the clock switches, the frames' registers, the flip, the display off during disc commands; its variables after its code", LD["RUPT_END"] - C["RUPT_P"])
for prog, sy in (("flight", FL), ("docked", DK)):
    row("main RAM (%s)" % prog, progm, progm_end, "the main RAM part: the low pass, then `hotm` and `hotx` (main RAM\'s code is one run, from the rupture\'s)", sy["PROGM_USED%"] - progm)
row("main RAM", C["MBOX"], C["MBOX_END"], "the mailbox, `MBOX`: the rasteriser's inputs (the stars at its end, `&67-&9F`); sharing its polygon vertices, `PCLI`'s command and OSFILE block, the circle records from `PF_HOOK` to the frame (`&00-&49`, `&52-&5D`) and the disc layer's batches (`&00-&65`)")
row("main RAM", 0x7F00, C["GVARS"], "the missile's blueprint (where the original has it)")
row("main RAM", C["GVARS"], C["RESH_P"], "`GVARS`, the renderer's shared variables (the game's hooks, the interrupt and the frame layer's)", C["PF_CLS"] + 1 - C["GVARS"])
row("main RAM", C["RESH_P"], C["PFVH_P"], "the high resident block: the palette", LD["RESH_END"] - C["RESH_P"])
pfvh_used = FL.get("PFVH_END%", C["PFVH_P"]) - C["PFVH_P"]
row("main RAM", C["PFVH_P"], 0x7FFE, "the circle engine's variables (main high: `gfx-planet7.asm`, `gfx-merid.asm`)", pfvh_used)
row("main RAM", 0x7FFE, 0x8000, "`VEC`")

qsl, bp, bp_end = C["QSL"], C["BPSLOT_P"], C["BPSLOT_END_P"]
circ = FL["CIRC_START%"]
row("bank 4 (flight)", 0x8000, circ, "`S%` and the hot pass")
row("bank 4 (flight)", circ, bp, "the planet's surface (bank 4 passes: `PF_HOOK`, `pc_circ`)", FL["HOME_END%"] - circ)
row("bank 4 (flight)", bp, bp_end, "the blueprint set (`D.MOx`), its normals and `FC_NORMTAB` (the image holds the main RAM part's image here)")
row("bank 4 (flight)", FL["HOT4%"], qsl, "the hot pass's container at bank 4's top (`hot4`: every blueprint file carries its bytes, as a set's load writes the slot's whole pages)", FL["HOT4_END%"] - FL["HOT4%"])
row("bank 4 (flight)", qsl, 0xC000, "the quarter squares `QSL`, `QSH` (made by the loader)")
progis = progm_end - progm
row("bank 4 (docked)", 0x8000, bp - progis, "`S%` and the hot pass", DK["HOME_END%"] - 0x8000)
row("bank 4 (docked)", bp - progis, bp, "the main RAM part's image")
row("bank 4 (docked)", bp, bp_end, "the docked code's blueprints, their normals and `FC_NORMTAB`", C["NORMTAB"] - bp)
row("bank 4 (docked)", bp_end, qsl, "(free)", 0)
row("bank 4 (docked)", qsl, 0xC000, "the quarter squares `QSL`, `QSH` (made by the loader)")
dfss = C["DFSSAVE_P"]
dpst = dfss - 0xC00
row("bank 7 (flight)", 0x8000, FL["OVL%"], "the cold pass, `QQ18`")
m = re.search(r"Flight overlays: &([0-9A-F]+) -&([0-9A-F]+)  \(1: (\d+)  bytes, 2: (\d+)", cp)
disc7, dpent = C["DISC7_P"], C["DPENT_P"]
row("bank 7 (flight)", FL["OVL%"], FL["GAP7%"], "the overlay region (`D.OV1` %s bytes, `D.OV2` %s)" % (m.group(3), m.group(4)), max(int(m.group(3)), int(m.group(4))))
row("bank 7 (flight)", FL["GAP7%"], disc7, "the renderer's code in the bank's free bytes (`GAP7%`: `gfx-frame.asm`'s and `gfx-raster_disc.asm`'s bank 7 gap passes, `f_dforget`, `rs_putk` and `r_swk`), then free bytes before the disc part's tables at their fixed place (`DISC7%`)", FL["GAP7_END%"] - FL["GAP7%"])
row("bank 7 (flight)", disc7, FL["WIN7%"], "the frame layer's disc part's tables, page aligned (`gfx-frame.asm`'s bank 7 low pass: the discs' half-widths `F_HW`, `F_HW2`, their rows `R_NDISCL` to `R_NDX3`, the planet's records kept), then free bytes before the renderer's window at its fixed place (`WIN7FIX%`)", FL["DISC7_END%"] - disc7)
row("bank 7 (flight)", FL["WIN7%"], dpent, "the renderer's window (bank 7 passes: the disc layer's painter with its strips, the second disc, their operands' patch, then the frame layer's disc part, `gfx-frame.asm`'s and `gfx-merid.asm`'s, which makes the rows)", FL["WIN7_END%"] - FL["WIN7%"])
row("bank 7 (flight)", dpent, dpst, "the disc part's entries (`DPENT%`), which the frame layer calls through `farC`", FL["DPENT_END%"] - dpent)
row("bank 7 (flight)", dpst, dfss, "the workspace: each buffer's disc state (not in the image: `DP_BEGIN` sets it up), buffer 0's sharing its first `&2E2` bytes with `ovload`'s stash of `WP` and the zero page during an overlay's load (`OVSTASH`)")
row("bank 7 (docked)", 0x8000, dpent, "the set's face lists, the cold pass, `QQ18`", DK["COLD_END%"] - 0x8000)
row("bank 7 (docked)", dpent, dfss, "the disc part's entries (`DPENT%`: a frame with no disc), then free bytes", DK["DPENT_END%"] - dpent)

rjt, img, st = B5["RJT"], B5["R_LOW"], B5["R_DIRTYL0"]
run0 = B5["r_run0"]                    # (a run page's tail, after its 190-byte run and the
tails = [sum(1 for v in set(B5.values()) if run0 + 0x100 * p + 191 <= v < run0 + 0x100 * (p + 1))   # spare byte)
         for p in range(24)]
tail_used = sum(min(65, max(0, max([v for v in B5.values() if run0 + 0x100 * p + 191 <= v < run0 + 0x100 * (p + 1)] or [run0 + 0x100 * p + 190]) - (run0 + 0x100 * p + 190))) for p in range(24))
empty = sum(1 for t in tails if t == 0) - 4   # (runs 11 to 14's hold DFS's page: DFSTAIL%)
c5tails = [r for r in range(24) if C["C5TAILS"] >> r & 1]   # (the flight code's cold 5 pass)
m = re.search(r"^c5 \(.*?: \d+ units and \d+ stubs, (\d+) bytes", open(OUT + "flow-flight.txt").read(), re.M)
c5used = int(m.group(1)) if m else 0
c5place = {k: int(x) for k, x in re.findall(r"^  &\w+-&\w+ place (\w+): (\d+) bytes", open(OUT + "flow-flight.txt").read(), re.M)}
c5used -= sum(v for k, v in c5place.items() if k in ("lo", "gap", "hi"))
                                       # (the tails' part: the places' are in their regions' rows)
row("bank 5", run0, img, "the 24 row runs, a page each; in their tails the stars' records and variables, `R_LINE`'s, DFS's workspace page between disc commands (`DFSTAIL%%`: 64 bytes in each of four), and in tails %s the flight code's cold 5 pass (`Area: cold 5`: `elite-flight-c5.asm`, `C5_r.bin`; `C5TAILS`), and in the ends of tails %s, from byte %d on, more of it (`C5_rp.bin`; `C5PTAILS`, `C5POFF`) (free: the %d other tails with nothing in them, 65 bytes each, the rest of the others, and the cold 5 tails' room)" % (", ".join(map(str, c5tails)), ", ".join(str(r) for r in range(24) if C["C5PTAILS"] >> r & 1), C["C5POFF"], empty - len(c5tails)),
    0x1800 - 65 * 24 + (B5["rl_nh"] + 1 - B5["rl_lct"]) + 8 * 48 + 4 + 2 + 9 + 4 * 64 + c5used)
row("bank 5", img, st, "`R_POLY`, `R_LINE`; at the top, the flight code's cold 5 pass's place `C5LO%%` (%d bytes)" % C["C5LOSZ"], B5["R_LOEND"] - img + c5place.get("lo", 0))
row("bank 5", st, st + 0x600, "the state: the dirty and written extents, `R_POLY`'s edge tables")
row("bank 5", st + 0x600, B5["r_tfree"], "`R_SETBUF`, `r_pgfix`, the spans' core, the arithmetic")
row("bank 5", B5["r_tfree"], B5["r_tables"], "the room below the per-x tables: `R_LINE`'s cold part, the private state, `R_RESETBUF`, `r_wq`, `R_MARKBOX`, `pf_tilt`; at the top, the cold 5 pass's place `C5GAP%%` (%d bytes)" % C["C5GAPSZ"], B5["R_GAPEND"] - B5["r_tfree"] + c5place.get("gap", 0))
row("bank 5", B5["r_tables"], rjt, "the per-x tables, the row pages, the stars, `r_setup`, the repair, `R_GETW`, `r_pclip`, `r_pset`, `R_SPAN`, `R_DOT`, `R_MARKDIRTY`, `R_INIT`")
row("bank 5", rjt, 0xC000, "`RJT`, the jump table; at the top, the cold 5 pass's place `C5HI%%` (%d bytes)" % C["C5HISZ"], B5["RJT_END"] - rjt + c5place.get("hi", 0))

fcslot, fjt = C["FCSLOT"], C["FJT"]
row("bank 6", C["C6_P"], B6["F_START"], "the flight code's cold 6 pass (`Area: cold 6`: `elite-flight-c6.asm`, `C6.bin`; the room `C6SZ`)", FL["C6_END%"] - C["C6_P"])
row("bank 6", B6["F_START"], B6["F_CODEEND"], "the frame layer's code (bank 6 passes)")
row("bank 6", B6["F_CODEEND"], B6["F_TABEND"], "the faces' and the lighting's tables")
if B6["F_RP"] > B6["F_TABEND"]:
    row("bank 6", B6["F_TABEND"], B6["F_RP"], "(free: the state that follows is placed as high as it goes)", 0)
row("bank 6", B6["F_RP"], B6["F_SMEND"], "the state: the ship records, the zero page `F_FRAME` keeps, the faces' levels (`F_INIT`'s code in their room until they are first written)")
row("bank 6", B6["F_TM"], fcslot, "the state, page aligned: the text map, its rows' counts, `F_PFHOLD`'s, the docking slot", B6["F_END"] - B6["F_TM"])
row("bank 6", fcslot, fjt, "`FCSLOT`: the face lists of the set loaded")
row("bank 6", fjt, 0xC000, "`FJT`, the dispatcher; in the last 12 bytes the hangar's background's jumps into the bank (`FHV%`)", B6["FJT_END"] - fjt + 12)

L = ["| Place | Addresses | Holds | Used | Free |", "|---|---|---|---:|---:|"]
for space, s, e, what, u, f in rows:
    L.append("| %s | `&%04X-&%04X` | %s | %d | %d |" % (space, s, e - 1, what, u, f))
tot = {}
for space, s, e, what, u, f in rows:
    k = space.split(" (")[0] if space.startswith("main") else space
    tot.setdefault(space, 0)
    tot[space] += f
L.append("")
L.append("Free, by place: " + ", ".join("%s %d" % (k, v) for k, v in tot.items()) + ".")
open(dest, "w").write("\n".join(L) + "\n")
print("bmap: %d places, written to %s" % (len(rows), dest))
