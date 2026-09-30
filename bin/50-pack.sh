#!/bin/bash
# 50-pack.sh -- one zip per run with everything a reader needs: raw per-repetition CSVs, provenance and node
# snapshot of every stage, the tidy CSVs, the numbers, the comparison, the figures and a sha256 manifest.
# Build directories are not included (they live in SCRATCH).
set -u
# shellcheck disable=SC1091
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
cd "$RESULTS_ROOT" || exit 1
( cd "$RUN_ID" && find . -type f ! -name MANIFEST.sha256 -print0 | sort -z | xargs -0 sha256sum > MANIFEST.sha256 )
Z="$RESULTS_ROOT/artifact-$RUN_ID-$(date +%Y%m%d-%H%M).zip"
rm -f "$Z"; zip -qr "$Z" "$RUN_ID" -x "*/work/*" && log "packed: $Z ($(du -h "$Z" | cut -f1))"
