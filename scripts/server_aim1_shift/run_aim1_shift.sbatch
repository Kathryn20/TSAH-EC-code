#!/bin/bash
#SBATCH --account=genacc_q
#SBATCH --partition=genacc_q
#SBATCH --job-name=tsahec-x5
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=1
#SBATCH --mem=16G
#SBATCH --time=24:00:00
#SBATCH --array=1-40%10

set -euo pipefail
: "${SLURM_JOB_ID:?Run inside a Slurm allocation.}"
: "${TSAHEC_AIM1_SHIFT_PROJECT:?Set the verified X5-shift project directory.}"
[[ "${SLURM_ARRAY_TASK_ID:-}" =~ ^[1-9][0-9]*$ ]] || exit 2
(( SLURM_ARRAY_TASK_ID >= 1 && SLURM_ARRAY_TASK_ID <= 40 )) || exit 2
source "$TSAHEC_AIM1_SHIFT_PROJECT/scripts/server_aim1_shift/common.sh"
aim1_shift_environment
exec /usr/bin/time -v "$TSAHEC_AIM1_SHIFT_RSCRIPT" --vanilla \
  "$TSAHEC_AIM1_SHIFT_PROJECT/scripts/server_aim1_shift/run_aim1_shift.R" \
  run "$SLURM_ARRAY_TASK_ID"
