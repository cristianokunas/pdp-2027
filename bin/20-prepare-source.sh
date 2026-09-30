#!/bin/bash
# 20-prepare-source.sh -- check that ARCTO_SOURCE (the shipped git bundle or a git URL) contains every
# commit the protocol pins, and keep a clone in SCRATCH/arcto-src with the six 1 MB fixtures the sweeps use.
set -u
# shellcheck disable=SC1091
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
SRC="$SCRATCH/arcto-src"; mkdir -p "$SCRATCH"
if [ ! -d "$SRC/.git" ]; then log "cloning $ARCTO_SOURCE"; git clone -q "$ARCTO_SOURCE" "$SRC" 2>/dev/null || { echo "[source] clone failed: $ARCTO_SOURCE" >&2; exit 1; }; fi
git -C "$SRC" fetch -q "$ARCTO_SOURCE" '+refs/tags/*:refs/tags/*' 2>/dev/null || true
[ -d "$SCRATCH/zfp-src/.git" ] || { log "cloning src/zfp.bundle (submodule)"; git clone -q --bare "$ARTIFACT_ROOT/src/zfp.bundle" "$SCRATCH/zfp-src" 2>/dev/null || { echo "[source] zfp bundle clone failed" >&2; exit 1; }; }
rc=0
need=$(grep -hv '^#' "$ARTIFACT_ROOT"/protocol/commits-{lineage,hashtable,cascaded}.txt | awk '{print $1}' | sort -u)
for c in $need; do git -C "$SRC" cat-file -e "$c^{commit}" 2>/dev/null || { echo "[source] pinned commit missing: $c" >&2; rc=1; }; done
for t in "$ARCTO_PORT_TAG" "$ARCTO_RC_TAG"; do git -C "$SRC" rev-parse -q --verify "$t^{commit}" >/dev/null 2>&1 || { echo "[source] pinned tag missing: $t" >&2; rc=1; }; done
[ -f "$SRC/tests/data/tti_rsf_64x64x64_t050.bin" ] || git -C "$SRC" checkout -q "$ARCTO_RC_TAG" 2>/dev/null
[ -f "$SRC/tests/data/tti_rsf_64x64x64_t050.bin" ] || { echo "[source] fixtures tests/data/*.bin not found in the source" >&2; rc=1; }
{ echo "source=$ARCTO_SOURCE"; echo "port=$ARCTO_PORT_TAG $(git -C "$SRC" rev-parse --short "$ARCTO_PORT_TAG^{commit}" 2>/dev/null)"
  echo "optimized=$ARCTO_RC_TAG $(git -C "$SRC" rev-parse --short "$ARCTO_RC_TAG^{commit}" 2>/dev/null)"
  echo "fixtures_sha256:"; (cd "$SRC/tests/data" && sha256sum ./*.bin 2>/dev/null | sed 's/^/  /'); } > "$RUN_DIR/source-report.txt"
[ $rc -eq 0 ] && log "source ok: all pinned commits present" || echo "[source] the source does not contain every pinned commit; the affected stages will fail" >&2
exit $rc
