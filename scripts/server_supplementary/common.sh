#!/bin/bash
# Source from a wrapper, or use the exported project path inside Slurm.
supplementary_environment() {
  local directory bootstrap_library metadata bootstrap_rscript
  directory=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
  export TSAHEC_SUPPLEMENTARY_PROJECT="${TSAHEC_SUPPLEMENTARY_PROJECT:-$(cd "$directory/../.." && pwd)}"
  export TSAHEC_SUPPLEMENTARY_OUTPUT="${TSAHEC_SUPPLEMENTARY_OUTPUT:-/example/rcc/tsahec_runs/supplementary_run01}"
  export TSAHEC_SUPPLEMENTARY_VALIDATION_REVIEW="${TSAHEC_SUPPLEMENTARY_VALIDATION_REVIEW:-/example/rcc/tsahec_runs/manuscript_grid155_b5ae76e_01/validation_R4000_review.kOzeDK}"
  export TSAHEC_SUPPLEMENTARY_PRIMARY_RESULTS="${TSAHEC_SUPPLEMENTARY_PRIMARY_RESULTS:-/example/rcc/tsahec_runs/aim1_n70_x42_M155_R2000_01}"
  directory="$TSAHEC_SUPPLEMENTARY_PROJECT/scripts/server_supplementary"
  test -r "$TSAHEC_SUPPLEMENTARY_PROJECT/SHA256SUMS" || {
    echo "STOP: verify an extracted supplementary deployment with SHA256SUMS." >&2
    return 1
  }
  (cd "$TSAHEC_SUPPLEMENTARY_PROJECT" && sha256sum --quiet -c SHA256SUMS) || return 1
  bootstrap_rscript=${TSAHEC_SUPPLEMENTARY_BOOTSTRAP_RSCRIPT:-/usr/bin/Rscript}
  bootstrap_library=${TSAHEC_SUPPLEMENTARY_BOOTSTRAP_LIBRARY:-${R_LIBS_USER:-/example/rcc/TSAH-EC-b5ae76e/R-library:/example/rcc/TSAH-EC-1451614/R-library:$HOME/R/x86_64-redhat-linux-gnu-library/4.2}}
  metadata=$(R_LIBS_USER="$bootstrap_library" "$bootstrap_rscript" --vanilla \
    "$directory/runtime_environment.R" paths "$TSAHEC_SUPPLEMENTARY_VALIDATION_REVIEW") || return 1
  if [[ "$metadata" != *$'\n'* ]]; then
    echo "STOP: original Validation runtime metadata was not read." >&2
    return 1
  fi
  export TSAHEC_SUPPLEMENTARY_RSCRIPT="${metadata%%$'\n'*}"
  export R_LIBS_USER="${metadata#*$'\n'}"
  if [[ "$R_LIBS_USER" == *$'\n'* ]] || [ ! -x "$TSAHEC_SUPPLEMENTARY_RSCRIPT" ]; then
    echo "STOP: invalid saved R executable/library metadata." >&2
    return 1
  fi
  export OMP_NUM_THREADS=1 OPENBLAS_NUM_THREADS=1 MKL_NUM_THREADS=1
  "$TSAHEC_SUPPLEMENTARY_RSCRIPT" --vanilla "$directory/runtime_environment.R" \
    check "$TSAHEC_SUPPLEMENTARY_VALIDATION_REVIEW"
}
