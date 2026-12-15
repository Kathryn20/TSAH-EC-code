#!/bin/bash
# Read-only: check the uploaded files/runtime and display the 120-slot preview.
set -euo pipefail
directory=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
source "$directory/common.sh"
supplementary_environment
"$TSAHEC_SUPPLEMENTARY_RSCRIPT" --vanilla \
  "$TSAHEC_SUPPLEMENTARY_PROJECT/scripts/server_supplementary/run_supplementary.R" preview
printf 'PASS: deployment/runtime checked; preview only. No RNG reservation, prepare or submission.\n'
