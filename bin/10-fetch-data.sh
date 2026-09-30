#!/bin/bash
# 10-fetch-data.sh -- the five input fields of the paper into DATA_DIR, with checksum verification, and the
# MANIFEST.tsv the runner reads (name, path, dims, dtype, sha256, min, max).
#
#   nyx_baryon_density   SDRBench NYX, public copy on Zenodo (record 7164063)            downloaded here
#   miranda_{density,pressure,velocityx}  SDRBench Miranda, behind the SDRBench Globus login  manual, see below
#   tti_wavefield        our seismic wavefield (448 x 448 x 896 float32, 719 MB)          TTI_URL or TTI_FILE
#
# A field that is not present is skipped by the runner (K1 then covers fewer datasets); K4, K5 and K9 use
# the 1 MB fixtures shipped inside the ARCTO source and do not need any download.
set -u
# shellcheck disable=SC1091
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
mkdir -p "$DATA_DIR"; cd "$DATA_DIR"
SUMS="$ARTIFACT_ROOT/protocol/data.sha256"
get() { [ -f "$2" ] && return 0; echo "[fetch] downloading $2"; curl -fL --retry 3 -C - -o "$2.part" "$1" && mv "$2.part" "$2"; }
get "https://zenodo.org/api/records/7164063/files/baryon_density.f32.dat/content" nyx_baryon_density.f32 || echo "[fetch] NYX download failed (offline?)"
if [ ! -f tti_wavefield.f32 ]; then
  if [ -n "$TTI_FILE" ] && [ -f "$TTI_FILE" ]; then   # a hard link when on the same filesystem, a copy otherwise (symlinks would point outside the container binds)
    ln -f "$TTI_FILE" tti_wavefield.f32 2>/dev/null || cp "$TTI_FILE" tti_wavefield.f32; echo "[fetch] tti_wavefield.f32 <- $TTI_FILE"
  elif [ -n "$TTI_URL" ]; then get "$TTI_URL" tti_wavefield.f32
  else echo "[fetch] tti_wavefield.f32 not available: set TTI_URL (Zenodo record) or TTI_FILE (local copy) in artifact.env"; fi
fi
for f in miranda_density.f64 miranda_pressure.f64 miranda_velocityx.f64; do
  [ -f "$f" ] || echo "[fetch] $f missing: download the Miranda fields from SDRBench (https://sdrbench.github.io, Globus login) and place them in $DATA_DIR"
done
# files must be regular files: a symlink to a directory outside DATA_DIR is not visible inside the container
for f in *.f32 *.f64; do [ -L "$f" ] && { t=$(readlink -f "$f"); rm -f "$f"; ln -f "$t" "$f" 2>/dev/null || cp "$t" "$f"; echo "[fetch] $f: symlink replaced by a link/copy"; }; done 2>/dev/null
# verify what is present against the checksums of the paper
while read -r sum name; do
  [ -f "$name" ] || continue
  have=$(sha256sum "$name" | cut -d' ' -f1)
  [ "$have" = "$sum" ] && echo "[fetch] $name: sha256 ok" || { echo "[fetch] $name: sha256 MISMATCH (expected $sum, got $have)" >&2; }
done < "$SUMS"
# MANIFEST.tsv for the runner (dims and dtype are fixed by the datasets; min/max are computed for the record)
python3 - "$DATA_DIR" <<'PYEOF'
import sys, os, hashlib, struct, array
D = sys.argv[1]
FIELDS = [("nyx_baryon_density", "nyx_baryon_density.f32", "512,512,512", "f32"),
          ("miranda_density", "miranda_density.f64", "384,384,256", "f64"),
          ("miranda_pressure", "miranda_pressure.f64", "384,384,256", "f64"),
          ("miranda_velocityx", "miranda_velocityx.f64", "384,384,256", "f64"),
          ("tti_wavefield", "tti_wavefield.f32", "448,448,896", "f32")]
rows = []
for name, fn, dims, dt in FIELDS:
    p = os.path.join(D, fn)
    if not os.path.exists(p): continue
    h = hashlib.sha256(); a = array.array("f" if dt == "f32" else "d")
    with open(p, "rb") as fh:
        data = fh.read(); h.update(data)
    a.frombytes(data); mn, mx = min(a), max(a)
    rows.append((name, os.path.abspath(p), dims, dt, h.hexdigest(), repr(mn), repr(mx)))   # the DATA_DIR path, which is bound in the container
with open(os.path.join(D, "MANIFEST.tsv"), "w") as fh:
    fh.write("name\tpath\tdims\tdtype\tsha256\tmin\tmax\n")
    for r in rows: fh.write("\t".join(r) + "\n")
print(f"[fetch] MANIFEST.tsv: {len(rows)} of 5 fields present")
PYEOF
