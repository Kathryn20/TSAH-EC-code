#!/bin/bash
set -euo pipefail
mode=${1:-check}
[[ "$mode" == check || "$mode" == collect ]] || { echo "Use check or collect." >&2; exit 1; }
bundle=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
(cd "$bundle" && sha256sum --quiet -c SHA256SUMS)
export TSAHEC_SUPPLEMENTARY_PROJECT=/example/rcc/TSAH-EC-supplementary
export TSAHEC_SUPPLEMENTARY_OUTPUT=/example/rcc/tsahec_runs/supplementary_run01
export TSAHEC_SUPPLEMENTARY_VALIDATION_REVIEW=/example/rcc/tsahec_runs/manuscript_grid155_b5ae76e_01/validation_R4000_review.kOzeDK
export TSAHEC_SUPPLEMENTARY_BOOTSTRAP_RSCRIPT=/usr/bin/Rscript
export TSAHEC_SUPPLEMENTARY_BOOTSTRAP_LIBRARY="/example/rcc/TSAH-EC-b5ae76e/R-library:/example/rcc/TSAH-EC-1451614/R-library:$HOME/R/x86_64-redhat-linux-gnu-library/4.2"
source "$TSAHEC_SUPPLEMENTARY_PROJECT/scripts/server_supplementary/common.sh"
supplementary_environment
if [[ "$mode" == check ]]; then
  exec "$TSAHEC_SUPPLEMENTARY_RSCRIPT" --vanilla "$bundle/recover_collect.R" \
    check "$TSAHEC_SUPPLEMENTARY_PROJECT" "$TSAHEC_SUPPLEMENTARY_OUTPUT"
fi
: "${SLURM_JOB_ID:?Collect recovery must run inside a Slurm allocation.}"
audit="$TSAHEC_SUPPLEMENTARY_OUTPUT/submission/collect_recovery_${SLURM_JOB_ID}"
exec /usr/bin/time -v "$TSAHEC_SUPPLEMENTARY_RSCRIPT" --vanilla "$bundle/recover_collect.R" \
  collect "$TSAHEC_SUPPLEMENTARY_PROJECT" "$TSAHEC_SUPPLEMENTARY_OUTPUT" "$audit"
