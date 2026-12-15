#!/bin/bash
#SBATCH --account=genacc_q
#SBATCH --partition=genacc_q
#SBATCH --job-name=tsahec-x5-prepare
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=1
#SBATCH --mem=32G
#SBATCH --time=02:00:00

set -euo pipefail
: "${SLURM_JOB_ID:?Run inside a Slurm allocation.}"
: "${TSAHEC_AIM1_SHIFT_PROJECT:?Set the verified X5-shift project directory.}"
source "$TSAHEC_AIM1_SHIFT_PROJECT/scripts/server_aim1_shift/common.sh"
aim1_shift_environment
test ! -e "$TSAHEC_AIM1_SHIFT_OUTPUT" || {
  echo 'STOP: preserve the existing output and inspect preparation before recovery.' >&2
  exit 1
}
exec /usr/bin/time -v "$TSAHEC_AIM1_SHIFT_RSCRIPT" --vanilla \
  "$TSAHEC_AIM1_SHIFT_PROJECT/scripts/server_aim1_shift/run_aim1_shift.R" prepare
