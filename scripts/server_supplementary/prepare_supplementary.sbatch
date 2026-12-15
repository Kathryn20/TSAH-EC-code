#!/bin/bash
#SBATCH --account=genacc_q
#SBATCH --partition=genacc_q
#SBATCH --job-name=tsahec-supp-prepare
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=1
#SBATCH --mem=32G
#SBATCH --time=02:00:00

set -euo pipefail
: "${SLURM_JOB_ID:?Run inside a Slurm allocation.}"
: "${TSAHEC_SUPPLEMENTARY_PROJECT:?Set the verified supplementary project directory.}"
source "$TSAHEC_SUPPLEMENTARY_PROJECT/scripts/server_supplementary/common.sh"
supplementary_environment
test ! -e "$TSAHEC_SUPPLEMENTARY_OUTPUT" || {
  echo "STOP: preserve the existing output and inspect its preparation before recovery." >&2
  exit 1
}
exec /usr/bin/time -v "$TSAHEC_SUPPLEMENTARY_RSCRIPT" --vanilla \
  "$TSAHEC_SUPPLEMENTARY_PROJECT/scripts/server_supplementary/run_supplementary.R" prepare
