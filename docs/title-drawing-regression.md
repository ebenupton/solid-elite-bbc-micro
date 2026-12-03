# Title and commander-return drawing regression

The corrected SSD has SHA256 `db8348f8559cf54847450f7535127d6d4d686950f484e678bbf8628e7843df72`.

## Reproduction

1. At Load New Commander, choose Y, Load, RETURN for JAMESON, then drive 0. Exercise both a saved commander and the missing-file return.
2. Watch the whole Krait approach and rotation: alternating bars appear at the top after disk activity, the distant dot is off-centre, and antenna lines briefly extend towards stale coordinates.
3. Save a commander and repeat the return to the title animation.

## Corrections

- Invalidate the reused screen buffer at common `dfsin`, covering OSFILE as well as PCLI.
- Set the docked dot's K3/K4 centre before calling the renderer.
- Limit docked Krait antenna details to distance 28, matching its actual endpoint vertices. The flight blueprint allows 30 and remains unchanged. The build checker derives the docked exception from the assembled blueprint.

## Validation, 3 December 2026

The unmodified source rebuilt byte-identically to the original SSD. Native reference emulation reproduced the issue without JIT optimisations. An independent jsbeeb trace saw two stale antenna-endpoint draws and 312 off-centre dots in the original; the corrected image had zero of either.

Full save (3,503 frames), fresh boot/load and missing-file return (5,005 frames each) passed the top-band corruption scan. Optimised ARM emulation under QEMU completed 5,005 load/animation frames and 4,004 launch/flight frames with constrained memory and no abort. Eight F0 launch timings passed the existing >99% correctly phased split-screen criterion. Final title and flight images were inspected. All sixteen flight blueprint binaries are unchanged. Build map and blueprint-table checks passed.

Hardware testing on a Pimoroni Presto confirmed clean Krait animation, commander save/load surviving a power cycle, and working launch and flight. Existing emulator firmware was retained. The original title approach timing is unchanged.
