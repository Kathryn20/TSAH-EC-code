#!/bin/bash
# Read-only deployment/runtime checks and fixed-budget preview.
set -euo pipefail
directory=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
source "$directory/common.sh"
aim1_shift_environment
"$TSAHEC_AIM1_SHIFT_RSCRIPT" --vanilla \
  "$TSAHEC_AIM1_SHIFT_PROJECT/scripts/server_aim1_shift/run_aim1_shift.R" preview
printf 'PASS: read-only preview; no preparation, stream reservation or submission.\n'
