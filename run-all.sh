#!/bin/bash
# run-all.sh -- reproduce the measurements of the paper on this node, end to end:
#   00 check the node   10 fetch the datasets   20 verify the pinned source
#   30 run the stages   40 analyze (tidy CSVs, numbers, figures)   50 pack a zip
#
# Usage:  ./run-all.sh              full protocol (3 to 4 hours on one GPU)
#         QUICK=1 ./run-all.sh      smoke run (about 30 minutes)
#         STAGES="K5" ./run-all.sh  a subset of the stages
# Every step is idempotent: a second invocation skips what is already done.
set -u
set -o pipefail
ARTIFACT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; export ARTIFACT_ROOT
# shellcheck disable=SC1091
source "$ARTIFACT_ROOT/lib/common.sh"

step() { echo; echo "=================== $1 ($(date +%H:%M:%S))"; }
T0=$(date +%s)
step "00 check node";      bash "$ARTIFACT_ROOT/bin/00-check-node.sh"      || exit 1
step "10 fetch data";      bash "$ARTIFACT_ROOT/bin/10-fetch-data.sh"      || exit 1
step "20 prepare source";  bash "$ARTIFACT_ROOT/bin/20-prepare-source.sh"  || exit 1
step "30 run stages";      bash "$ARTIFACT_ROOT/bin/30-run.sh"             || echo "[run-all] some stage failed; continuing with the analysis of what exists"
step "40 analyze";         bash "$ARTIFACT_ROOT/bin/40-analyze.sh"         || echo "[run-all] analysis incomplete (see messages above)"
step "50 pack";            bash "$ARTIFACT_ROOT/bin/50-pack.sh"            || exit 1
echo; echo "[run-all] done in $(( ($(date +%s) - T0) / 60 )) min. Results: $RESULTS_ROOT/$RUN_ID"
