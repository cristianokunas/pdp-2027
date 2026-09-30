#!/bin/bash
# build.sh -- the toolchain image (ROCm 7.0.1, cmake, hipcc, rocprofv3, git) from toolchain.def, into images/.
# Building needs root, fakeroot or a remote builder; if none is available, download the prebuilt image
# (see README, "Container image") and check its sha256 against ARTIFACT.md.
#
# Usage: container/build.sh [--fakeroot|--sudo|--remote] [-o images/arcto_toolchain_rocm701.sif]
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; ROOT="$(cd "$HERE/.." && pwd)"
OUT="$ROOT/images/arcto_toolchain_rocm701.sif"; MODE=""
while [ $# -gt 0 ]; do case "$1" in -o) OUT="$2"; shift 2 ;; --fakeroot|--sudo|--remote) MODE="$1"; shift ;; *) echo "unknown argument: $1" >&2; exit 2 ;; esac; done
RUNTIME=$(command -v apptainer || command -v singularity || true); [ -n "$RUNTIME" ] || { echo "no apptainer/singularity" >&2; exit 1; }
[ -f "$OUT" ] && { echo "[build] $OUT exists; remove it to rebuild"; exit 0; }
mkdir -p "$(dirname "$OUT")"
if [ -z "$MODE" ]; then
  if [ "$(id -u)" = 0 ]; then MODE=root; elif sudo -n true 2>/dev/null; then MODE=--sudo; elif "$RUNTIME" build --help 2>&1 | grep -q fakeroot; then MODE=--fakeroot; else MODE=--remote; fi
fi
echo "[build] $RUNTIME build ($MODE) -> $OUT  (20 to 40 minutes, about 6 GB)"
case "$MODE" in
  root) "$RUNTIME" build "$OUT" "$HERE/toolchain.def" ;;
  --sudo) sudo "$RUNTIME" build "$OUT" "$HERE/toolchain.def" ;;
  --fakeroot) "$RUNTIME" build --fakeroot "$OUT" "$HERE/toolchain.def" ;;
  --remote) "$RUNTIME" build --remote "$OUT" "$HERE/toolchain.def" ;;
esac && sha256sum "$OUT" | tee "$OUT.sha256"
