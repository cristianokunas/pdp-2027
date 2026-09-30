#!/bin/bash
# 40-analyze.sh -- tidy CSVs, the numbers of the paper, the comparison with the reference, and the figures
# (figures need R with ggplot2, dplyr, tidyr, readr, scales and patchwork; without them this step still
# produces the CSVs and the numbers).
set -u
# shellcheck disable=SC1091
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
OUT="$RUN_DIR/analysis"; mkdir -p "$OUT"
python3 "$ARTIFACT_ROOT/analysis/tidy.py" "$RUN_DIR" "$OUT" || exit 1
python3 "$ARTIFACT_ROOT/analysis/paper_numbers.py" "$OUT" > /dev/null && log "numbers: $OUT/numbers.txt"
GFX=$(grep -m1 '^gfx=' "$RUN_DIR/env-report.txt" 2>/dev/null | cut -d= -f2)
python3 "$ARTIFACT_ROOT/expected/compare.py" "$OUT" "$ARTIFACT_ROOT/expected" "$GFX" | tee "$OUT/compare.txt"
if Rscript -e 'quit(status = !all(sapply(c("ggplot2","dplyr","tidyr","readr","scales","patchwork"), requireNamespace, quietly = TRUE)))' 2>/dev/null; then
  Rscript "$ARTIFACT_ROOT/analysis/make_figs.R" "$OUT" "$OUT/figures" "$RUN_ID" && log "figures: $OUT/figures"
else
  log "R packages not available: figures skipped (install ggplot2 dplyr tidyr readr scales patchwork and rerun bin/40-analyze.sh)"
fi
