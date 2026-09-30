#!/usr/bin/env python3
"""compare.py -- compare the tidy CSVs of a run with the reference measurements of the paper.

Two kinds of checks:
  bytes     the compressed size of every fixture in every version must be IDENTICAL to the reference of the
            same wavefront width (64-thread: MI50, MI210, MI300A, MI300X; 32-thread: RX 7900 XT). This is the
            correctness gate of the paper: a difference means the code did not build or run as pinned.
  gains     throughput gains (lineage steps, hash table sweep, fields) compared with the reference GPU of the
            same gfx target when there is one, otherwise with the closest wavefront width; reported, not judged,
            except for the sign (an optimization that gains in the paper is expected to gain here too).
Usage: compare.py <tidy_dir> <expected_root> <gfx>"""
import csv, os, sys, glob
T, E, GFX = sys.argv[1], sys.argv[2], (sys.argv[3] if len(sys.argv) > 3 else "")
WAVE32 = GFX.startswith(("gfx10", "gfx11", "gfx12"))
def load(d, n):
    p = os.path.join(d, n); return list(csv.DictReader(open(p))) if os.path.exists(p) else []
refs = sorted(glob.glob(os.path.join(E, "*-gfx*")))
same = [r for r in refs if r.endswith("-" + GFX)] if GFX else []
width = [r for r in refs if r.endswith("-gfx1100")] if WAVE32 else [r for r in refs if not r.endswith("-gfx1100")]
ref = (same or width or refs)[0] if refs else None
print(f"[compare] run gfx={GFX or '?'} ({'32' if WAVE32 else '64'}-thread wavefronts); reference: {os.path.basename(ref) if ref else 'none'}{' (same GPU)' if same else ' (same wavefront width, different GPU)'}")
ok = True
# ---- byte gate
mine = {(r["stage"], r["ref"], r["fixture"]): r["bytes"] for r in load(T, "bytes.csv")}
theirs = {(r["stage"], r["ref"], r["fixture"]): r["bytes"] for r in load(ref, "bytes.csv")} if ref else {}
if mine and theirs:
    diff = [(k, mine[k], theirs[k]) for k in mine if k in theirs and mine[k] != theirs[k]]
    common = [k for k in mine if k in theirs]
    if diff:
        ok = False; print(f"[compare] BYTE GATE FAILED: {len(diff)} of {len(common)} compressed sizes differ from the reference")
        for k, a, b in diff[:10]: print(f"    {k[0]} {k[1]} {k[2]}: {a} vs {b}")
    else: print(f"[compare] byte gate: {len(common)} compressed sizes identical to the reference")
else: ok = False; print("[compare] byte gate: no compressed sizes to compare (K5/K9 did not run)")
# ---- gains
def lineage(d):
    out = {}
    for r in load(d, "lineage.csv"): out[(r["kernel"], r["step"])] = (float(r["gain"]), float(r["factor"]), float(r["comp"]))
    return out
a, b = lineage(T), lineage(ref) if ref else {}
for kernel, last in (("lz4", "optimized"), ("cascaded", "optimized")):
    if (kernel, last) in a:
        g = a[(kernel, last)][0]; gr = b.get((kernel, last), (None,))[0]
        print(f"[compare] {kernel} total gain: {g:.2f}x here" + (f", {gr:.2f}x in the reference" if gr else ""))
        for step in ("S1", "S2", "S3", "S4", "C1", "C2", "C3", "C4", "C5"):
            if (kernel, step) in a:
                f = a[(kernel, step)][1]; fr = b.get((kernel, step), (None, None))[1]
                flag = "" if fr is None or (f >= 1) == (fr >= 1) or abs(f - 1) < 0.05 else "   <-- sign differs from the reference"
                print(f"    {step}: x{f:.2f}" + (f" (reference x{fr:.2f})" if fr else "") + flag)
ht = load(T, "htsweep.csv")
for chunk in sorted({r["chunk"] for r in ht}, key=int):
    rows = [r for r in ht if r["chunk"] == chunk]; base = [r for r in rows if r["ht"] == "16384"]
    if base:
        best = max(rows, key=lambda r: float(r["comp"])); g = float(best["comp"]) / float(base[0]["comp"])
        rr = [r for r in load(ref, "htsweep.csv") if r["chunk"] == chunk] if ref else []
        gr = (max(float(r["comp"]) for r in rr) / float([r for r in rr if r["ht"] == "16384"][0]["comp"])) if rr and any(r["ht"] == "16384" for r in rr) else None
        print(f"[compare] hash table sweep, chunk {int(chunk)//1024} KiB: gain {g:.2f}x here" + (f", {gr:.2f}x in the reference" if gr else ""))
fl = {(r["codec"], r["dataset"], r["version"]): float(r["comp"]) for r in load(T, "fields.csv")}
fr = {(r["codec"], r["dataset"], r["version"]): float(r["comp"]) for r in load(ref, "fields.csv")} if ref else {}
for codec in ("lz4", "cascaded"):
    gs = [fl[(codec, ds, "optimized")] / fl[(codec, ds, "baseline")] for (c, ds, v) in fl if c == codec and v == "optimized" and (codec, ds, "baseline") in fl]
    grs = [fr[(codec, ds, "optimized")] / fr[(codec, ds, "baseline")] for (c, ds, v) in fr if c == codec and v == "optimized" and (codec, ds, "baseline") in fr]
    if gs: print(f"[compare] {codec} on the fields: gains {min(gs):.1f} to {max(gs):.1f}x here" + (f", {min(grs):.1f} to {max(grs):.1f}x in the reference" if grs else ""))
print("[compare] RESULT: " + ("consistent with the paper" if ok else "NOT verified, see above"))
sys.exit(0 if ok else 1)
