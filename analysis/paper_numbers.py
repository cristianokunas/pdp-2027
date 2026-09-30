#!/usr/bin/env python3
"""paper_numbers.py -- the numbers the paper quotes, computed from the tidy CSVs of one run. Usage: paper_numbers.py <tidy_dir>"""
import csv, sys, os, collections, statistics as st
D = sys.argv[1]
def load(n):
    p = os.path.join(D, n); return list(csv.DictReader(open(p))) if os.path.exists(p) else []
out = []
lin = load("lineage.csv")
for kernel, label in (("lz4", "LZ4 versions (Fig. 2)"), ("cascaded", "Cascaded versions (Fig. 3)")):
    rows = [r for r in lin if r["kernel"] == kernel]
    if not rows: continue
    out.append(f"== {label}: median compression throughput of the dense wavefield, GB/s")
    for r in rows:
        out.append(f"   {r['step']:10s} {r['ref']}  {float(r['comp']):9.2f} GB/s  gain over first {float(r['gain']):6.2f}x  factor over previous {float(r['factor']):5.2f}x  (n={r['n']})")
    out.append(f"   total gain: {float(rows[-1]['gain']):.2f}x  ({float(rows[0]['comp']):.2f} -> {float(rows[-1]['comp']):.2f} GB/s)")
ht = load("htsweep.csv")
for chunk in sorted({r["chunk"] for r in ht}, key=int):
    rows = sorted([r for r in ht if r["chunk"] == chunk], key=lambda r: -int(r["ht"]))
    base = float(rows[0]["comp"]); best = max(rows, key=lambda r: float(r["comp"]))
    out.append(f"== Hash table sweep (Fig. 1), chunk {int(chunk)//1024} KiB: {base:.2f} GB/s at {rows[0]['ht']} entries -> {float(best['comp']):.2f} GB/s at {best['ht']} entries, gain {float(best['comp'])/base:.2f}x")
    out.append("   " + "  ".join(f"{r['ht']}:{float(r['comp'])/base:.2f}x" for r in rows))
fl = load("fields.csv")
if fl:
    out.append("== Scientific datasets (Fig. 4): gain of the optimized library over the baseline, compression throughput")
    by = collections.defaultdict(dict)
    for r in fl: by[(r["codec"], r["dataset"])][r["version"]] = r
    for codec in ("lz4", "cascaded", "snappy"):
        items = [(ds, v) for (c, ds), v in sorted(by.items()) if c == codec and "baseline" in v and "optimized" in v]
        if not items: continue
        out.append(f"   {codec}:")
        for ds, v in items:
            b, o = v["baseline"], v["optimized"]
            out.append(f"      {ds:22s} {float(b['comp']):7.2f} -> {float(o['comp']):7.2f} GB/s ({float(o['comp'])/float(b['comp']):5.2f}x)   decompression {float(b['dec']):7.2f} -> {float(o['dec']):7.2f}   ratio {b['ratio']} -> {o['ratio']}")
pm = load("pmc.csv")
if pm:
    out.append("== Hardware counters of the LZ4 kernel (Tables III and IV)")
    for r in pm:
        acc, req, miss, cyc = (r.get("TCP_TOTAL_CACHE_ACCESSES_sum") or "-", r.get("TCP_TCC_READ_REQ_sum") or "-", r.get("TCC_MISS_sum") or "-", r.get("GRBM_GUI_ACTIVE") or "-")
        share = f"{100*float(req)/float(acc):.1f}%" if acc != "-" and req != "-" and float(acc) > 0 else "-"
        out.append(f"   {r['version']} L1 accesses {acc:>10s}  L1->L2 requests {req:>10s} ({share})  L2 misses {miss:>10s}  cycles {cyc:>10s}")
    s0 = next((r for r in pm if r["version"] == "S0"), None); s4 = next((r for r in pm if r["version"] == "S4"), None)
    if s0 and s4 and s0.get("TCP_TCC_READ_REQ_sum") and s4.get("TCP_TCC_READ_REQ_sum"):
        out.append(f"   L1->L2 requests S0 -> S4: {100*(1-float(s4['TCP_TCC_READ_REQ_sum'])/float(s0['TCP_TCC_READ_REQ_sum'])):.1f}% fewer; L2 misses: {100*(1-float(s4['TCC_MISS_sum'])/float(s0['TCC_MISS_sum'])):.1f}% fewer")
txt = "\n".join(out) + "\n"; open(os.path.join(D, "numbers.txt"), "w").write(txt); print(txt)
