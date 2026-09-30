#!/usr/bin/env python3
"""tidy.py -- turn the raw outputs of one run (<results>/<run_id>/<stage>/) into the tidy CSVs the figures
and the numbers use. Every per-repetition value is kept; the medians are computed here, never in the runner.

  perrep.csv           run,stage,ref,codec,dataset,rep,chunk,dup,unc_bytes,comp_gbs,decomp_gbs      (K1, K5, K9)
  fields.csv           run,ref,version,codec,dataset,n,comp,dec,comp_q1,comp_q3,ratio               (K1: medians + ratio)
  lineage.csv          run,kernel,step,ref,n,comp,dec,gain,factor                                    (K5 LZ4, K9 Cascaded)
  bytes.csv            run,stage,ref,fixture,bytes                                                   (byte gate of K5/K9)
  htsweep.csv          run,chunk,ht,n,comp,dec,ratio                                                 (K4, one process per rep)
  pmc.csv              run,stage_version,sha,<counters...>                                           (K7, LZ4 kernel sums)
Usage: tidy.py <run_dir> <out_dir>"""
import csv, glob, os, re, sys, statistics as st, collections
RUN, OUT = sys.argv[1], sys.argv[2]; os.makedirs(OUT, exist_ok=True); run = os.path.basename(RUN.rstrip("/"))
LZ4 = {"8c9d684": "S0", "61a3e6c": "S1", "998ea9a": "S2", "5658ba5": "S3", "a1c1328": "S4", "33b3909": "final", "5c60be3": "optimized"}
CAS = {"777135f": "C0", "512834e": "o1", "7ef2ea4": "C1", "e48d24c": "C2", "d7a572b": "C3", "f05fa5f": "o2", "8fa0cd5": "o3", "de53021": "o4",
       "bfbe09a": "o5", "9dd9203": "C4", "c375cab": "o6", "725a536": "C5", "b489c28": "o7", "4e87813": "o8", "8f05c42": "o9", "4498adf": "o10",
       "9da953c": "o11", "ddf1fd0": "o12", "5c60be3": "optimized"}
CAS_ORDER = list(CAS)
def q(v, p):
    v = sorted(v); i = (len(v) - 1) * p; lo = int(i); hi = min(lo + 1, len(v) - 1); return v[lo] + (v[hi] - v[lo]) * (i - lo)
def w(name, header, rows):
    with open(os.path.join(OUT, name), "w", newline="") as f: cw = csv.writer(f); cw.writerow(header); cw.writerows(rows)
    print(f"[tidy] {name}: {len(rows)} rows")
def parse_tag(tag):
    m = re.match(r"^([0-9a-f]{7,})(?:_(.*))?$", tag)
    if not m: return tag, "", ""
    sha, rest = m.group(1), m.group(2) or ""
    if rest == "": return sha, "", "lineage"
    parts = rest.split("_", 1); return sha, parts[0], (parts[1] if len(parts) > 1 else "")
# ---- per-repetition rows of K1, K5, K9
rows = []; per = collections.defaultdict(list)
for stage in ("K1", "K5", "K9"):
    p = os.path.join(RUN, stage, "perrep.csv")
    if not os.path.exists(p): continue
    for r in csv.DictReader(open(p)):
        if r["Tag"] == "Tag": continue
        sha, codec, ds = parse_tag(r["Tag"])
        if stage == "K9": codec = "cascaded"
        if stage == "K5": codec = "lz4"
        rows.append([run, stage, sha, codec, ds, r["Rep"], r["ChunkSize"], r["Duplicates"], r["UncompressedBytes"], r["CompThroughputGBs"], r["DecompThroughputGBs"]])
        per[(stage, sha, codec, ds)].append((float(r["CompThroughputGBs"]), float(r["DecompThroughputGBs"])))
w("perrep.csv", "run,stage,ref,codec,dataset,rep,chunk,dup,unc_bytes,comp_gbs,decomp_gbs".split(","), rows)
# ---- K1: medians per (ref, codec, dataset) with the compression ratio from the summary CSV of each configuration
ratio = {}
for p in glob.glob(os.path.join(RUN, "K1", "*.csv")):
    fn = os.path.basename(p)
    if fn == "perrep.csv" or fn.startswith("ratio_"): continue
    try: r = list(csv.DictReader(open(p)))
    except Exception: continue
    if r: ratio[fn[:-4]] = r[0].get("Compression ratio", "")
opt_sha = None
for (stage, sha, codec, ds), v in per.items():
    if stage == "K1" and codec == "lz4" and not opt_sha and sha != "c8bee3f" and sha != "a2902c6": opt_sha = sha
fields = []
for (stage, sha, codec, ds), v in sorted(per.items()):
    if stage != "K1": continue
    c = [x[0] for x in v]; d = [x[1] for x in v]
    version = "optimized" if sha == opt_sha else "baseline"
    fields.append([run, sha, version, codec, ds, len(v), st.median(c), st.median(d), q(c, .25), q(c, .75), ratio.get(f"{sha}_{codec}_{ds}", "")])
w("fields.csv", "run,ref,version,codec,dataset,n,comp,dec,comp_q1,comp_q3,ratio".split(","), fields)
# ---- K5 / K9: lineage medians, gain over the first version and factor over the previous one
lin = []
for stage, names, kernel in (("K5", LZ4, "lz4"), ("K9", CAS, "cascaded")):
    seq = [(s, per[(stage, s, kernel, "lineage")]) for s in names if (stage, s, kernel, "lineage") in per]
    if not seq: continue
    base = st.median(x[0] for x in seq[0][1]); prev = None
    for s, v in seq:
        c = st.median(x[0] for x in v); d = st.median(x[1] for x in v)
        lin.append([run, kernel, names[s], s, len(v), c, d, c / base, (c / prev) if prev else 1.0]); prev = c
w("lineage.csv", "run,kernel,step,ref,n,comp,dec,gain,factor".split(","), lin)
# ---- byte gate: compressed size of each fixture in each version (must be identical across GPUs of the same wavefront width)
byt = []
for stage in ("K5", "K9"):
    for p in sorted(glob.glob(os.path.join(RUN, stage, "ratio_*_*.csv"))):
        m = re.match(r"ratio_([0-9a-f]+)_(.+)\.csv", os.path.basename(p))
        try: r = list(csv.DictReader(open(p)))
        except Exception: continue
        if m and r: byt.append([run, stage, m.group(1), m.group(2), r[0].get("Compressed size in bytes", "")])
w("bytes.csv", "run,stage,ref,fixture,bytes".split(","), byt)
# ---- K4: one process per repetition, files ht<N>_c<chunk>_r<rep>.csv
COL = "Compression throughput (uncompressed) in GB/s"; DCOL = "Decompression throughput (uncompressed) in GB/s"
hs = collections.defaultdict(list)
for p in glob.glob(os.path.join(RUN, "K4", "runs", "ht*_c*_r*.csv")):
    m = re.match(r"ht(\d+)_c(\d+)_r(\d+)\.csv", os.path.basename(p))
    try: r = list(csv.DictReader(open(p)))
    except Exception: continue
    if m and r: hs[(int(m.group(2)), int(m.group(1)))].append((float(r[0][COL]), float(r[0][DCOL]), r[0].get("Compression ratio", "")))
ht = [[run, c, n, len(v), st.median(x[0] for x in v), st.median(x[1] for x in v), v[0][2]] for (c, n), v in sorted(hs.items(), key=lambda k: (k[0][0], -k[0][1]))]
w("htsweep.csv", "run,chunk,ht,n,comp,dec,ratio".split(","), ht)
# ---- K7: counters of the LZ4 compression kernel, summed over its launches
COUNTERS = ["TCP_TOTAL_CACHE_ACCESSES_sum", "TCP_TCC_READ_REQ_sum", "TCC_HIT_sum", "TCC_MISS_sum", "GRBM_GUI_ACTIVE", "SQ_BUSY_CYCLES", "SQ_WAVES", "SQ_INSTS_VALU", "SQ_INSTS_LDS", "SQ_INSTS_VMEM_RD", "SQ_INSTS_VMEM_WR"]
pm = []
for sha, name in (("8c9d684", "S0"), ("61a3e6c", "S1"), ("5658ba5", "S3"), ("a1c1328", "S4")):
    acc = collections.defaultdict(float); seen = set()
    for f in glob.glob(os.path.join(RUN, "K7", sha, "*", "pmc_counter_collection.csv")):
        for r in csv.DictReader(open(f)):
            if "lz4CompressBatchKernel" not in r["Kernel_Name"]: continue
            acc[r["Counter_Name"]] += float(r["Counter_Value"]); seen.add(r["Counter_Name"])
    if seen: pm.append([run, name, sha] + [f"{acc[c]:.6g}" if c in seen else "" for c in COUNTERS])
w("pmc.csv", ["run", "version", "sha"] + COUNTERS, pm)
