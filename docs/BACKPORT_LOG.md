# Back-porting the BBC Master port's latest speed-ups: the log

The BBC Master port (`solid-elite-bbc-master`, branch `cpc-backport`, ac16ec3 to 552ed1c) took about 55 ideas
from the Amstrad CPC port's speed campaign, one per commit, and went from 120,599 to 110,240 cycles per flight
iteration (its `docs/BACKPORT_LOG.md`). This is the log of carrying them over to this port, by hand, in the
Model B's source (Mark Moxon's disc source, not the Master source the Master port is built on), for the NMOS
6502 (no `STZ`, `BRA`, `PHX`, `TRB`, `INC A`, `BIT #`) and without shadow RAM.

Each change was made on its own commit, built, and measured with the gate's comparison (`bcompare.mjs --iters
10000 --loose --deadregs --needsites '^MV40'`, the first step of `make verify`): its game state is the
original's at all 10,000 iterations, and the cycles per flight iteration it prints are exact (the emulation
is deterministic, and as the game state is identical both builds fly the same iterations). A figure differs
from the commit before it by the change and by the page crossings that move with the code. Bytes are the free
space the build reports, by region, before and after (+ spent, - freed).

**Result:** `make verify` passes on the series' tip (`VERIFY PASS 11.47 9.30 0.810 215130.5`, on 73fc1d3 and again on 3527b32, the soak's fix), at **215,130.5
cycles per flight iteration against 218,651.0 at b4b51aa: 3,520.5 saved (1.6%)**, 9.30 flight iterations per
emulated second against 9.15, and against the original's 11.47 (0.810 times, from 0.797).

## Commits

| Commit | Id | Change | Cycles/iter after | Saved | Bytes (+ spent, - freed) |
|---|---|---|---:|---:|---|
| (b4b51aa) | | the start | 218,651.0 | | |
| d53b811 | M1, M2, M4 | `ACT` gone (flight `UNIV` in its place at `&07E0`); `LASLI2`'s drawing and the main loop's call of it gone; `SIGHT`'s `TT15` tail gone | 218,626.6 | 24.4 | hot -34, cold 6 -44, bank 7 cold pass -17 |
| 05bd981 | D1 | The disc rows' window clamps gone (`r_dp2`, `r_drg`) | 218,204.5 | 422.1 | bank 7 window -24 |
| 3bfaf2f | G14, C10 | `MA15`'s energy copy in `MA14`; `pc_a9` zeroed only when d = 0 | 218,196.0 | 8.5 | hot -2, cold 6 +4 |
| cf267e5 | C2 | `PC_ROWS`: one pass over the thresholds, the next one kept in X; `f_dforget` moved to the bank's free bytes before `DISC7%` (`GAP7%`) | 217,448.1 | 747.9 | bank 7 window +23, bank 7 gap +35 |
| 02e7312 | F3 | `F_FRAME` keeps XX0, INF and K3+10 only (5 bytes of zero page, not 50) | 216,593.9 | 854.2 | bank 6 frame code -27 |
| 757375a | F5 | `F_FRAME` skips `f_ships`, `f_dots` and `f_lasers` when they have nothing to do | 216,540.9 | 53.0 | bank 6 frame code +2 |
| e486200 | grind, S2 | The blueprint slot ends at `&BB42` (`hot4` +96); `stl_q0`: the stardust's pitch step skipped when \|Q\| = 0 | 216,398.4 | 142.5 | hot -96 +18 |
| 7194e18 | G8 | `MV45`: z -= `DELTA` in line, `MVT1`'s tail for a carry | 216,280.5 | 117.9 | hot +34 |
| f0b715d | G3 | `lv_mul` by quarter squares (`lv_qs`) | 216,150.0 | 130.5 | hot +23 |
| fc1ca7b | grind, G2 | `MAS3` in the cold 6 pass; `MVS4`'s four `MAD`s through `mv4m`, \|alpha\| or \|beta\| patched in | 215,999.3 | 150.7 | hot -33 +86, cold 6 +33 |
| 1068c1c | (test) | `make fpoison=yes`: a build whose `F_FRAME` poisons the zero page it does not keep (F3's check) | 215,999.3 | 0 | none in the standard build |
| a69ca4d | grind, D4 | `ESCAPE` in overlay 2, the bulbs in the cold 5 pass, `SIGHT` in the cold 6 pass, `C6SZ` the pass's size; black strips through `r_swk` and `rs_putk` | 215,130.5 | 868.8 | bank 7 gap +143 (overlay region -65, cold pass -79), bank 7 after the disc part's tables +7, cold 6 +24 (its room +17, bank 6 frame code's room -17), cold 5 +40 |
| 3527b32 | (fix) | The E.C.M. bulb: `ECBLB` loads Y with `HI(ECBT)` itself and `ECBT` runs on into `SPBT` (D4's grind had put them in different pages of the cold 5 pass; found by the soak, below) | 215,130.5 | 0 | cold 5 +2 |

## How each change was checked

- **The gate**, `make verify`, on b4b51aa first (to prove the harness: it passes, `VERIFY PASS 11.47 9.15 0.797
  218651.0`) and on the series' tip (`VERIFY PASS 11.47 9.30 0.810 215130.5`: every step, the escape pods, deaths,
  bombs and ECM of bsunslot.mjs's events scene included; the commits were reworded after it, with the same trees).
  Each commit's game state is the original's at all 10,000 iterations of the gate's comparison (the figures above).
  Changes that move no game state were also checked where they act:
  - **F3** (the zero page the frame no longer keeps): before it was made, a zero-page taint (a working tool,
    not in the tree, hooked into `blib.mjs`'s machine: every read of a byte of `&06-&27` or `&D2-&E1` after a frame, before a write) over the
    gate's 10,000 iterations of b4b51aa: the only one is K3+10 (`&DC`, TACTICS at `TN13`, the original's
    quirk), 156 times, so it is kept with XX0 and INF; on F3's build, the views run reads none, and the screens
    run reads K3 and K4 only in `ovload`'s copy of the zero page into its stash and back, which puts back what
    it took (`ovl2`, `&848A`). SHPPT's read of K3+1 and K4 after a `PROJ` that overflows (the Master port keeps
    those) cannot happen here: `LL10` has left |x| and |y| less than z, so `PLS6`'s quotient is below 256. Then
    a poison build (`make fpoison=yes`: `F_FRAME` writes &A5 EOR MCNT to all of `&06-&27` and `&D2-&E1` before
    putting back the five it keeps, at every frame's end), built from the series as it stood before D4's last
    version (which changed only the painter), passes the gate's comparison over 10,000 iterations (game state
    identical), its views run (1,500), its screens run (1,500), `bsunslot.mjs`'s six scenes (the events scene
    with its deaths, escape pods, bombs and ECM) and `bredock.mjs`.
  - **D1, C2, D4** (the painter): `test_frame.py` (the disc layer against its model, single frames and a moving
    sequence, the incremental disc, the planet's kept records) on G2's tree (D1 and C2 in) and on D4's; for D4
    also `6-harness/swktest.py`, `r_swk` against `r_sw` with A = 0 on py65 from the bank 7 image: 10,000 random rows and spans, a third of them long, the
    screen identical. A first version failed both (its fallback to `r_sw` had lost Y); its fix passed, but sent
    the 22% of black strips with more than one whole byte to `r_sw`, which cost what the rest gained (64 cycles
    net, with the grind): the version kept has the run of whole bytes in it, and the masks moved out to make
    room, and is about 20 cycles faster than `r_sw` at every length.
  - **G3**: `6-harness/lvtest.py`, `lv_mul` of b4b51aa and of G3 on py65: every a (0 to 255) for X = 0, 1,
    2 and &FF, 100 random vectors each (102,400 calls), (X A) identical; 72 instructions a call against 108.
  - **S2, G2** (with G8 and G3 in): `test_routines.py --quick` (STARS1's 150 passes, MAD's 20,000 inputs,
    MVS4's 4,000) passes.
- **Tooling changed with the code**: `ovlcheck.py` allows the main loop's part 9's call of `HFS2` (overlay 1)
  from code reachable from overlay 2's `ESCAPE`: it is `GOIN`'s, which then goes to the docking bay and never
  returns into the overlay (the check works on whole routines, and `ESCAPE` reaches part 9 through `LL9F`'s
  frame, `MFRAME`, `M%`); `bankcheck.py`, `layout-info.py`, `mapcheck.py` and both layouts know the new bank 7
  passes (`gfx-raster_disc-bank7gap.asm`, `gfx-raster_disc-bank7low.asm`); `bmap.py` counts the gap's code (the
  map showed its bytes as free since C2) and says which zero page `F_FRAME` keeps; the Makefile's `fpoison=yes`
  (`_FPOISON`); `6-harness/lvtest.py` and `swktest.py`, the two py65 tests above, are new.

## The soak (elite-agent, 22-23 December)

`6-harness/agentplay`: elite-agent's player plays the original (the gate's reference, with its patches) while the
port replays every read in lockstep; game state compared at every iteration, the dashboard byte for byte at every
iteration in flight, saves, BRKs, hangs and crashes checked. The setup was proved first on b4b51aa (a 5-minute
session with every chaos action: clean). Then the soak plan and the publish plan again with new seeds (+1000), and
eight sessions weighted to what this series moved (the escape pod now in overlay 2, deaths, energy bombs, E.C.M.,
the flight screens' overlays), at one or three jobs as the machine allowed:

- **On 73fc1d3** (the series as first committed): 8 sessions, 122,469 iterations, game state identical in all;
  the dashboard differed in 7, at the left dials' cell r5c7 from the first E.C.M. on. **A back-port bug**: D4's
  grind moved the bulbs and their bitmaps to the cold 5 pass, which is flowed into pieces, and `ECBT` went to
  `&91FD`, `SPBT` to `&8FF8`; `ECBLB` jumped to `BULB-2` (Y = `HI(SPBT)`, the original's assumption that the two
  share a page), so the E.C.M. bulb EORed 8 bytes of bank 5 onto the dashboard instead of the "E". b4b51aa
  replays the same log clean. Fixed in 3527b32 (`ECBLB` loads `HI(ECBT)` itself, `ECBT` runs on into `SPBT`, whose
  first five bytes are the E's last five; 2 bytes of cold 5); `make verify` passes on it with the same figures
  (`VERIFY PASS 11.47 9.30 0.810 215130.5`). Repro: `6-harness/agentplay/repro/ecm-bulb.jsonl`.
- **On 3527b32**: 52 sessions, 1,202 game minutes, **777,309 iterations compared (703,461 in flight), game state
  identical in every one**, 668,630 dashboard checks; 28 of the sessions with the candidate's dead registers
  scrambled (`--deadregs`, 4.7 million scrambles). Eleven commanders, the curious, fair, efficient, nosave and load
  modes (six loads of commanders saved by earlier sessions), all eight galaxies; in the reference, 44 escape pods,
  76 deaths, 44 energy bombs, 308 E.C.M.s, 263 launches, 284 dockings, 91 galactic jumps, 21 mis-jumps, both
  missions, 234 save-file checks (all the same). (Three of the scoop sessions, seeds 1033, 1040 and 1042, played
  the same game: their chaos never found a canister.) What remains is older than the series:
  - the dashboard's bars after an escape pod or drained shields and a docking (the shields and energy banks, or
    the cabin temperature, drawn differently from the original's for 15 to 539 iterations; game state identical):
    3 sessions here and 1 on 73fc1d3, each log replayed on b4b51aa with the same difference. Not fixed; repro
    `6-harness/agentplay/repro/dashboard-after-pod.jsonl`;
  - `orig-disc-lost` once (a save after a death loses the original's disc, the original's own behaviour).

## The byte grind

The memory was full at the start (the hot side 0 bytes free, the cold 6 pass 0, bank 7's window 3 and its free
bytes before `DISC7%` 23, bank 6's frame code 10, the cold 5 pass 92, 51 of them in its place at bank 5's top and the rest in
pieces of 4 or less). Every byte the
series spent was found, cheapest first, by moving code that runs at events, not every iteration, to a place
with room, or by giving back room that was never used:

| Where | Bytes freed | Cycles/iter it costs | How |
|---|---:|---:|---|
| hot side | 34 | 0 | M1, M2, M4 (dead code; `UNIV` into `ACT`'s place) |
| cold 6 pass | 44 | 0 | M2 |
| bank 7 cold pass | 17 | 0 | M4 |
| bank 7 window | 24 | (a saving) | D1 |
| bank 7 window | 35 | 0 (it runs when a buffer is blanked) | C2: `f_dforget` into the bank's free bytes before `DISC7%` (new place `GAP7%`) |
| bank 6 frame code | 27 | (a saving) | F3 |
| hot side (`hot4`) | 96 | 0 | grind for S2: the blueprint slot's unused tail (set 2, the largest, leaves 106) |
| hot side | 33 | about 1 (MAS3 runs once in 60 iterations, with three calls back to `SQUA2`) | grind for G2: `MAS3` into the cold 6 pass, using 33 of its 40 |
| bank 7 gap | 65 | 0 (loads the other overlay only when the escape pod is launched) | grind for D4: `ESCAPE` from overlay 1, which sizes the region, to overlay 2 |
| bank 7 gap | 45 | 0 (ECM and station bulbs: events) | grind for D4: `ECBLB`, `SPBLB`, `BULB` and their bitmaps into the cold 5 pass |
| bank 7 gap | 34 | 0 (a saving: `LOOK1`'s call of it and its `LO2` are direct now) | grind for D4: `SIGHT` into the cold 6 pass (its stub to `LO2` goes too) |
| bank 7 gap | 7 | 0 | D4: `r_swk`'s masks after the disc part's tables (9 bytes free there) |
| cold 6 pass | 17 | page crossings of the frame layer, which moves up by 17 | grind for SIGHT: `C6SZ` from 6,491 to 6,508, the pass's exact size, taken from the frame code's room that F3 freed |

The grind's cost, measured: profiles of G2's tree and of D4's first version (`bprofile.mjs`, by label) differ
by bank 6 +4 cycles an iteration (the frame layer moved up 17 bytes), main RAM -6, ROM -51: nothing beyond the
page crossings' noise.

Free at the end, against the start: hot side 4 (0), cold 6 pass 0 (0), bank 6 frame code's room 18 (10), cold 5
pass 52 (92; 16 of them at bank 5's top), bank 7 window 4 (3), bank 7 gap 6 (23 before C2),
bank 7 after the disc part's tables 2 (9), the resident block at `&07E0` 6 (0).

## Not done, and why

The rate is the estimated saving over the bytes it needs, in cycles per iteration per byte; no byte was left
that could be found below the rates of the ideas left.

| Id | The Master's change (its saving there) | Why not here |
|---|---|---|
| B1 | `F_DROK` cleared where a frame empties the kept disc rows (10) | The bug is not here: the Model B's key for the kept rows is the table's page in `fpr_ld2`; `fds9` (no disc) clears it, and `f_disc2` clears it whenever its batches write the rows. |
| M3 | `ylookup` worked out (5) | The disc version has no `ylookup`. |
| M5, M6, M7 | `BOMBOFF`'s lines, `DOVDU19`/`VNT3`, `TT224`'s set-up | Master-only routines. |
| Q policy | `Q` = 0 at the altitude check | Already here. |
| F1 | `f_sight2` settles a bit-7 hit in line (443) | The Model B's `f_sight2` asks bank 5 once (`R_GETW`) and has no row loop. |
| G7 | `MALW` copies back only what `MVEIT` changed, planet and sun (122) | About 70 cycles here (the first page's blocks are copied by an unrolled copy, which would need reordering with entry points; the sun is parked whenever a station is near) for about 26 bytes of the hot side, which has 4: no event-only code is left there that a cold pass has room for. |
| S7, S4 | `STL1`'s dead machinery; `MU8` in line for `MLSA`/`MLS2A` | Already here (the Electron port's stardust loop). |
| D5 | `R_SETBUF` patches lazily (84) | The Model B's painter has its own `dp_patch` (311 cycles an iteration); about 50 for about 25 bytes of the renderer's window, which has 4. |
| G9 | `ZEKTRAN` unrolled (97) | The disc version's `U%`: about 100 cycles for 40 bytes of the hot side (2.5 a byte); none left. |
| G10 | `MA26`: one test of `QQ11 OR VIEW`, `HITCH`'s exit in line (78) | The front view's skip of `PU1` is already here; the rest is about 15 cycles. |
| G13 | `MALC` sets `INF` from `malct` (25) | No `malct` here (the block's page is tested); about 27 cycles. |
| F2 | `f_text2`'s fast path (150) | `f_text2` costs 21 cycles an iteration here. |
| C9 | `PF_HOOK` keeps `XC`, `COL`, `YC`, `QQ17` only when it makes records (38) | The Model B's `PF_HOOK` keeps none of them. |
| G1 | Dashboard indicators drawn only when changed (1,311) | The disc version's `DIALS` runs its parts 3 and 4 and `COMPAS` one iteration in four, and `DIL`/`DIL2` already return at once for an unchanged indicator: the whole of `DIALS` is about 300 cycles here; a test that skips the call would save at most about 180 for 47 bytes of the hot side. |
| G4 | `NORM`'s square root by table (332) | `NORM` and `LL5` together are 165 cycles an iteration here (318 bytes). |
| G6 | `SPS2`'s A / 10 by table (227) | `SPS2` is 17 cycles an iteration here. |
| S3 | `STL1`'s y - beta * 256 with -beta patched in (598) | Here already in part (the addition in line, -beta and its sign made once a pass in zero page); immediates would save a cycle a use. |
| S1 | `STL1`'s multiplies through an offset table (899; 512 bytes) | The multipliers are patched into the operands here already; the table would remove three compares a particle, about 270 cycles for 512 bytes (0.5 a byte). |
| C1 | `PC_ROWS` moves the last call's rows when the records were kept (1,445; 387 bytes) | The records are kept only in deep space on odd iterations: in the gate's run `f_hrec`'s kept path runs 0.003 times an iteration (the planet is close on the approaches, where `PC_ROWS`' 31,900 cycles an iteration are). |
| S6 | `R_STARPLOT`: no clip tests inside the window (226) | The disc version's `STC1` stores moved and new particles alike, so the flag costs a load and a store a particle: about 100 net, for a change to the mailbox's contract. |
| G18 | `IRQ1` reads the ADC only when configured (82) | The Model B's interrupt handler does not read the ADC (the MOS does). |
| D2 | `r_dmb`'s row loop ends on a sentinel (64) | 63% of `r_dmb`'s rows are changed rows here, each of which would pay the end test: a loss. |
| X4, S8 | `STL1`'s kill tests and coordinates from tables (60; 1,024 bytes) | 0.06 a byte. |
| X5, D2b, D3 | `r_dpe`'s head in line (71); a row whose right end alone moved (227; 258 bytes) | 1 to 1.5 a byte, for bytes of the renderer's window or the gap (10 left in all). |
| S11 | `KILL1`'s three `DORND`s in line (61; 48 bytes) | 1.3 a byte; none left on the hot side. |
| G5 | `SCAN`'s deferred erase (124; 174 bytes) | 0.7 a byte. |
| Harness | `msunslot.mjs`'s `SUNUP` watch | `bsunslot.mjs` counts `SUNUP`'s entries and has no watch on it. |
| Tooling | `test_stars.py`, `raster_model.py` (S6, S8), `msavetest.mjs` (S1), `mfbcmp.mjs`/`mfbdump.mjs` | Their contracts (S1's tables, S6's clip bit, S8's V) did not change here. |
