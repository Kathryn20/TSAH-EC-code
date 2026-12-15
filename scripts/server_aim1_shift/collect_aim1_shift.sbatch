#!/bin/bash
#SBATCH --account=genacc_q
#SBATCH --partition=genacc_q
#SBATCH --job-name=tsahec-x5-tables
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=1
#SBATCH --mem=16G
#SBATCH --time=12:00:00

set -euo pipefail
: "${SLURM_JOB_ID:?Run inside a Slurm allocation.}"
: "${TSAHEC_AIM1_SHIFT_PROJECT:?Set the verified X5-shift project directory.}"
source "$TSAHEC_AIM1_SHIFT_PROJECT/scripts/server_aim1_shift/common.sh"
aim1_shift_environment
exec /usr/bin/time -v "$TSAHEC_AIM1_SHIFT_RSCRIPT" --vanilla \
  "$TSAHEC_AIM1_SHIFT_PROJECT/scripts/server_aim1_shift/run_aim1_shift.R" collect
