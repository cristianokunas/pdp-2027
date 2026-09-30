# common.sh -- shared setup for the bin/*.sh scripts: loads artifact.env and the pins, resolves the
# run id and the run directory, and defines the small helpers. Sourced, not executed.
: "${ARTIFACT_ROOT:="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"}"; export ARTIFACT_ROOT
# shellcheck disable=SC1091
source "$ARTIFACT_ROOT/artifact.env"
# shellcheck disable=SC1091
source "$ARTIFACT_ROOT/protocol/pins.env"
export REPS WARMUP

RUNTIME_BIN=$(command -v apptainer || command -v singularity || true)
gfx_detect() {   # gfxNNNN of the selected GPU, from the host rocminfo or from the container
  local g=""
  if command -v rocminfo >/dev/null 2>&1; then g=$(rocminfo 2>/dev/null | grep -oE 'gfx[0-9a-f]+' | sort -u | tail -1); fi
  if [ -z "$g" ] && [ -n "$RUNTIME_BIN" ] && [ -f "$SIF" ]; then g=$("$RUNTIME_BIN" exec --rocm "$SIF" rocminfo 2>/dev/null | grep -oE 'gfx[0-9a-f]+' | sort -u | tail -1); fi
  echo "$g"
}
if [ -z "$RUN_ID" ]; then
  GFX_CACHE="$SCRATCH/.gfx"; mkdir -p "$SCRATCH"
  [ -s "$GFX_CACHE" ] || gfx_detect > "$GFX_CACHE"
  RUN_ID="$(hostname -s)-$(cat "$GFX_CACHE")"; RUN_ID=${RUN_ID%-}
fi
export RUN_ID
RUN_DIR="$RESULTS_ROOT/$RUN_ID"; export RUN_DIR
mkdir -p "$RUN_DIR"

# The ARCTO build needs the zfp submodule (LLNL/zfp at the pinned commit). It is shipped in src/zfp.bundle and
# cloned once into SCRATCH by 20-prepare-source.sh; the URL rewrite below makes every `git submodule update`
# of the harness take it from there, so no node needs access to GitHub. Only this process tree sees it.
export GIT_CONFIG_COUNT=2 GIT_CONFIG_KEY_0="url.$SCRATCH/zfp-src.insteadOf" GIT_CONFIG_VALUE_0="https://github.com/LLNL/zfp.git" \
       GIT_CONFIG_KEY_1="protocol.file.allow" GIT_CONFIG_VALUE_1="always"   # git >= 2.38 blocks local submodule clones otherwise
log() { echo "[$(date +%H:%M:%S) $RUN_ID] $*"; }
in_sif() { "$RUNTIME_BIN" exec --rocm -B "$HOME" -B "$SCRATCH" -B "$RESULTS_ROOT" -B "$DATA_DIR" "$SIF" bash -c "$1"; }
cpu_governor_now() { sort /sys/devices/system/cpu/cpufreq/policy*/scaling_governor 2>/dev/null | uniq -c | awk '{printf "%s(x%s) ", $2, $1}'; }
