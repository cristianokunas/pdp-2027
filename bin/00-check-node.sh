#!/bin/bash
# 00-check-node.sh -- what this node offers, written to <run>/env-report.txt. Fails only on the three
# hard requirements: a container runtime, the image and an AMD GPU. Everything else (counters, sudo,
# R) is reported as available or not, and the later steps adapt to it.
set -u
# shellcheck disable=SC1091
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
R="$RUN_DIR/env-report.txt"
{
  echo "date=$(date -Is)"; echo "host=$(hostname)"; echo "run_id=$RUN_ID"; echo "kernel=$(uname -r)"
  echo "runtime=${RUNTIME_BIN:-none} $([ -n "$RUNTIME_BIN" ] && "$RUNTIME_BIN" --version 2>/dev/null | head -1)"
  echo "sif=$SIF exists=$([ -f "$SIF" ] && echo yes || echo no) sha256=$([ -f "$SIF" ] && sha256sum "$SIF" | cut -c1-16 || echo -)"
  echo "gfx=$(gfx_detect)"
  echo "gpu_device=$([ -e /dev/kfd ] && echo yes || echo no)"
  echo "rocm_smi=$(command -v rocm-smi >/dev/null && rocm-smi --showproductname 2>/dev/null | grep -m1 -i 'series\|name' | sed 's/.*: *//' || echo -)"
  echo "nproc=$(nproc)"; echo "mem_gb=$(awk '/MemTotal/ {printf "%d", $2/1048576}' /proc/meminfo)"
  echo "cpu_governor=$(cpu_governor_now)"
  echo "sudo=$(sudo -n true 2>/dev/null && echo yes || echo no)"
  echo "rocprofv3=$(command -v rocprofv3 >/dev/null && echo yes || echo no)"
  echo "python3=$(python3 -c 'import sys; print(sys.version.split()[0])' 2>/dev/null || echo no) pandas=$(python3 -c 'import pandas; print(pandas.__version__)' 2>/dev/null || echo no)"
  echo "Rscript=$(command -v Rscript >/dev/null && Rscript -e 'cat(as.character(getRversion()))' 2>/dev/null || echo no) r_packages=$(Rscript -e 'cat(all(sapply(c("ggplot2","dplyr","tidyr","readr","scales","patchwork"), requireNamespace, quietly=TRUE)))' 2>/dev/null || echo FALSE)"
  echo "scratch=$SCRATCH free_gb=$(df -BG "$SCRATCH" 2>/dev/null | awk 'NR==2 {gsub("G","",$4); print $4}')"
  echo "data_dir=$DATA_DIR"; echo "results=$RUN_DIR"
} > "$R"
cat "$R"
rc=0
[ -n "$RUNTIME_BIN" ] || { echo "[check] no apptainer/singularity on this node" >&2; rc=1; }
[ -f "$SIF" ] || { echo "[check] image not found: $SIF  (run container/build.sh or download it, see README)" >&2; rc=1; }
grep -q "^gfx=gfx" "$R" || { echo "[check] no AMD GPU detected (rocminfo found no gfx target)" >&2; rc=1; }
grep -q "^sudo=yes" "$R" || echo "[check] no passwordless sudo: the CPU governor is left as is, and hardware counters (K7) need counter access"
grep -q "^rocprofv3=yes" "$R" || echo "[check] rocprofv3 not on the host: K7 (counters) will be skipped"
grep -q "r_packages=TRUE" "$R" || echo "[check] R packages missing: figures are skipped, CSVs and numbers are still produced"
exit $rc
