#!/bin/bash
# 30-run.sh -- the measurements of the paper, one stage per figure, each in <run>/<stage>/ with
# provenance.txt, node-snapshot/, the per-repetition CSVs and a .done marker (a stage with .done is skipped;
# remove the marker to redo it). Builds go to SCRATCH and are reused across stages.
#
#   K1  lossless-fields    sdrbench-run: LZ4, Snappy, Cascaded on the fields of DATA_DIR, ported and optimized
#   K4  hash-table         commit-sweep on the ported code + table-size knob, one process per repetition
#   K5  lz4-lineage        commit-sweep on S0..S4 and the optimized library (byte gate + REPS repetitions)
#   K9  cascaded-lineage   commit-sweep on C0..C5 and the optimized library
#   K7  counters           rocprofv3 on the K5 builds (optional; skipped without rocprofv3)
set -u
set -o pipefail
# shellcheck disable=SC1091
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
SWEEP="$ARTIFACT_ROOT/lib/singularity/commit-sweep.sh"; SDRB="$ARTIFACT_ROOT/lib/experiments/sdrbench/sdrbench-run.sh"
FIX=tests/data/tti_rsf_64x64x64_t050.bin   # the dense wavefield fixture, replicated 512 times, 513 copies in total (538 MB) by the benchmark
CHUNK=65536; DUP=512
if [ "$QUICK" = 1 ]; then REPS=5; HT_SIZES="16384 4096 1024 256 64"; K4_CHUNKS="65536"; else HT_SIZES="16384 8192 4096 2048 1024 512 256 128 64"; K4_CHUNKS="65536 8192"; fi
export REPS WARMUP

# CPU governor (optional). The paper set `performance` on every node; without sudo the node is left as is.
if [ -n "$CPU_GOVERNOR" ] && sudo -n true 2>/dev/null; then
  for GF in /sys/devices/system/cpu/cpufreq/policy*/scaling_governor; do echo "$CPU_GOVERNOR" | sudo -n tee "$GF" >/dev/null 2>&1; done
  log "cpu governor set: $(cpu_governor_now)"
elif [ -n "$CPU_GOVERNOR" ]; then log "cpu governor requested ($CPU_GOVERNOR) but no sudo: left as $(cpu_governor_now)"; fi

STAGE_DIR=""
stage_begin() {
  STAGE_DIR="$RUN_DIR/$1"
  if [ -f "$STAGE_DIR/.done" ]; then log "$1 already done ($(cat "$STAGE_DIR/.done")), skipping"; return 1; fi
  mkdir -p "$STAGE_DIR"; log "== $1 starts =="
  { echo "date=$(date -Is)"; echo "host=$(hostname)"; echo "run_id=$RUN_ID"; echo "stage=$1"; echo "sif=$SIF"
    echo "reps=$REPS warmup=$WARMUP quick=$QUICK"; echo "port=$ARCTO_PORT_TAG optimized=$ARCTO_RC_TAG"
    echo "HIP_VISIBLE_DEVICES=$HIP_VISIBLE_DEVICES"; echo "cpu_governor=$(cpu_governor_now)"; } > "$STAGE_DIR/provenance.txt"
}
stage_end() { if [ "$2" -eq 0 ]; then date -Is > "$STAGE_DIR/.done"; log "== $1 ok =="; else log "== $1 FAILED rc=$2 =="; fi; }

stage_K1() {
  [ -f "$DATA_DIR/MANIFEST.tsv" ] || { echo "[K1] $DATA_DIR/MANIFEST.tsv missing: run bin/10-fetch-data.sh" >&2; return 1; }
  SDR_SKIP_ZFP=1 bash "$SDRB" --sif "$SIF" --source "$ARCTO_SOURCE" --data "$DATA_DIR" --out "$STAGE_DIR" \
    --work "$SCRATCH/sdrbench-work" --refs "$ARCTO_PORT_TAG $ARCTO_RC_TAG" --reps "$REPS"
}
stage_K4() { # the ported kernel with -D ARCTO_LZ4_MAX_HASH_TABLE_SIZE=N: builds via commit-sweep, then one process per repetition
  local C W B i N R rc=0 CF="$ARTIFACT_ROOT/protocol/commits-hashtable.txt"
  for C in $K4_CHUNKS; do
    W="$SCRATCH/K4-work-c$C/arcto"
    # the sweep builds the nine table sizes and runs the byte gate; this benchmark has no per-repetition output, so the repetitions run below
    SWEEP_ALLOW_EMPTY=1 bash "$SWEEP" --sif "$SIF" --source "$ARCTO_SOURCE" --commits "$CF" --out "$STAGE_DIR/chunk$C" --work "$SCRATCH/K4-work-c$C" \
      --reps 1 --chunk "$C" --dup "$DUP" --input "$FIX" || true
    i=0; mkdir -p "$STAGE_DIR/runs"
    for N in 16384 8192 4096 2048 1024 512 256 128 64; do
      i=$((i+1)); B=build_f3e70b7; [ $i -gt 1 ] && B=build_f3e70b7_v$i
      echo " $HT_SIZES " | grep -q " $N " || continue
      [ -x "$W/$B/bin/benchmark_lz4_chunked" ] || { log "K4: build $B missing"; rc=1; continue; }
      for R in $(seq 1 "$REPS"); do
        in_sif "cd $W && LD_LIBRARY_PATH=$W/$B/lib:/opt/rocm/lib $W/$B/bin/benchmark_lz4_chunked -f $FIX -p $C -x $DUP -w $WARMUP -i 1 -c true -g 0" \
          > "$STAGE_DIR/runs/ht${N}_c${C}_r${R}.csv" 2> "$STAGE_DIR/runs/ht${N}_c${C}_r${R}.err" || { rc=1; log "K4 failed ht=$N c=$C r=$R"; }
      done
      log "K4 ht=$N chunk=$C: $(ls "$STAGE_DIR/runs/ht${N}_c${C}"_r*.csv | wc -l) runs"
    done
  done
  return $rc
}
stage_K5() { bash "$SWEEP" --sif "$SIF" --source "$ARCTO_SOURCE" --commits "$ARTIFACT_ROOT/protocol/commits-lineage.txt" --out "$STAGE_DIR" --work "$SCRATCH/K5-work" --reps "$REPS" --chunk $CHUNK --dup $DUP --input "$FIX"; }
stage_K9() { bash "$SWEEP" --sif "$SIF" --source "$ARCTO_SOURCE" --commits "$ARTIFACT_ROOT/protocol/commits-cascaded.txt" --bench benchmark_cascaded_chunked --out "$STAGE_DIR" --work "$SCRATCH/K9-work" --reps "$REPS" --chunk $CHUNK --dup $DUP --input "$FIX"; }
stage_K7() { # hardware counters of the LZ4 kernel in S0, S1, S3, S4 (the K5 builds). Needs rocprofv3 on the host and counter access.
  command -v rocprofv3 >/dev/null || { log "K7: rocprofv3 not on the host, skipping (optional stage)"; echo "skipped: no rocprofv3" > "$STAGE_DIR/SKIPPED"; return 0; }
  local W="$SCRATCH/K5-work/arcto" S G B rc=0 ok=0
  for S in 8c9d684 61a3e6c 5658ba5 a1c1328; do
    B="$W/build_$S"; [ -x "$B/bin/benchmark_lz4_chunked" ] || { log "K7: build $S missing (run K5 first)"; return 1; }
    for G in "TCP_TOTAL_CACHE_ACCESSES_sum,TCP_TCC_READ_REQ_sum" "TCC_HIT_sum,TCC_MISS_sum" "SQ_WAVES,SQ_BUSY_CYCLES" "GRBM_COUNT,GRBM_GUI_ACTIVE" "SQ_INSTS_VALU,SQ_INSTS_LDS,SQ_INSTS_VMEM_RD,SQ_INSTS_VMEM_WR"; do
      mkdir -p "$STAGE_DIR/$S/${G%%,*}"
      if in_sif "cd $W && LD_LIBRARY_PATH=$B/lib:/opt/rocm/lib rocprofv3 --pmc ${G//,/ } --kernel-trace --output-format csv -d $STAGE_DIR/$S/${G%%,*} -o pmc -- $B/bin/benchmark_lz4_chunked -f $FIX -x 64 -p $CHUNK -w 1 -i 1 -c true -g 0" > "$STAGE_DIR/$S/${G%%,*}.log" 2>&1 \
         && [ -s "$STAGE_DIR/$S/${G%%,*}/pmc_counter_collection.csv" ]; then ok=$((ok+1)); else log "K7: group ${G%%,*} not available for $S (recorded)"; fi
    done
  done
  [ $ok -gt 0 ] || { echo "skipped: no counter group could be collected (counter access?)" > "$STAGE_DIR/SKIPPED"; }
  return $rc
}

rc_all=0
for S in $STAGES; do
  stage_begin "$S" || continue
  bash "$ARTIFACT_ROOT/lib/singularity/snapshot-node.sh" --out "$STAGE_DIR/node-snapshot" --sif "$SIF" --results-dir "$STAGE_DIR" >/dev/null 2>&1 || true
  "stage_$S"; rc=$?; stage_end "$S" $rc; [ $rc -eq 0 ] || rc_all=1
done
exit $rc_all
