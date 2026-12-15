#!/bin/bash
# Restore the accepted runtime without changing the installed package.
aim1_shift_environment() {
  local directory bootstrap_rscript bootstrap_library metadata
  directory=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
  export TSAHEC_AIM1_SHIFT_PROJECT="${TSAHEC_AIM1_SHIFT_PROJECT:-$(cd "$directory/../.." && pwd)}"
  export TSAHEC_AIM1_SHIFT_OUTPUT="${TSAHEC_AIM1_SHIFT_OUTPUT:-/example/rcc/tsahec_runs/aim1_x5_shift_run01}"
  export TSAHEC_AIM1_SHIFT_VALIDATION_REVIEW="${TSAHEC_AIM1_SHIFT_VALIDATION_REVIEW:-/example/rcc/tsahec_runs/manuscript_grid155_b5ae76e_01/validation_R4000_review.kOzeDK}"
  export TSAHEC_AIM1_SHIFT_PRIMARY_RESULTS="${TSAHEC_AIM1_SHIFT_PRIMARY_RESULTS:-/example/rcc/tsahec_runs/aim1_n70_x42_M155_R2000_01}"
  export TSAHEC_AIM1_SHIFT_SUPPLEMENTARY_RESULTS="${TSAHEC_AIM1_SHIFT_SUPPLEMENTARY_RESULTS:-/example/rcc/tsahec_runs/supplementary_run01}"
  directory="$TSAHEC_AIM1_SHIFT_PROJECT/scripts/server_aim1_shift"
  test -r "$TSAHEC_AIM1_SHIFT_PROJECT/SHA256SUMS" || {
    echo 'STOP: use a verified X5-shift deployment containing SHA256SUMS.' >&2
    return 1
  }
  (cd "$TSAHEC_AIM1_SHIFT_PROJECT" && sha256sum --quiet -c SHA256SUMS) || return 1
  bootstrap_rscript=${TSAHEC_AIM1_SHIFT_BOOTSTRAP_RSCRIPT:-/usr/bin/Rscript}
  bootstrap_library=${TSAHEC_AIM1_SHIFT_BOOTSTRAP_LIBRARY:-/example/rcc/TSAH-EC-b5ae76e/R-library:/example/rcc/TSAH-EC-1451614/R-library:$HOME/R/x86_64-redhat-linux-gnu-library/4.2}
  metadata=$(R_LIBS_USER="$bootstrap_library" "$bootstrap_rscript" --vanilla \
    "$directory/runtime_environment.R" paths "$TSAHEC_AIM1_SHIFT_VALIDATION_REVIEW") || return 1
  if [[ "$metadata" != *$'\n'* ]]; then
    echo 'STOP: original Validation runtime metadata was not read.' >&2
    return 1
  fi
  export TSAHEC_AIM1_SHIFT_RSCRIPT="${metadata%%$'\n'*}"
  export R_LIBS_USER="${metadata#*$'\n'}"
  if [[ "$R_LIBS_USER" == *$'\n'* ]] || [ ! -x "$TSAHEC_AIM1_SHIFT_RSCRIPT" ]; then
    echo 'STOP: invalid saved R executable/library metadata.' >&2
    return 1
  fi
  export OMP_NUM_THREADS=1 OPENBLAS_NUM_THREADS=1 MKL_NUM_THREADS=1
  "$TSAHEC_AIM1_SHIFT_RSCRIPT" --vanilla "$directory/runtime_environment.R" \
    check "$TSAHEC_AIM1_SHIFT_VALIDATION_REVIEW"
}
