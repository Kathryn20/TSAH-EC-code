#!/bin/bash
#SBATCH --account=genacc_q
#SBATCH --partition=genacc_q
#SBATCH --job-name=tsahec-supp
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=1
#SBATCH --mem=16G
#SBATCH --time=24:00:00
#SBATCH --array=1-120%10

set -euo pipefail
: "${SLURM_JOB_ID:?Run inside a Slurm allocation.}"
: "${TSAHEC_SUPPLEMENTARY_PROJECT:?Set the verified supplementary project directory.}"
[[ "${SLURM_ARRAY_TASK_ID:-}" =~ ^[1-9][0-9]*$ ]] || exit 2
(( SLURM_ARRAY_TASK_ID >= 1 && SLURM_ARRAY_TASK_ID <= 120 )) || exit 2
source "$TSAHEC_SUPPLEMENTARY_PROJECT/scripts/server_supplementary/common.sh"
supplementary_environment
exec /usr/bin/time -v "$TSAHEC_SUPPLEMENTARY_RSCRIPT" --vanilla \
  "$TSAHEC_SUPPLEMENTARY_PROJECT/scripts/server_supplementary/run_supplementary.R" \
  run "$SLURM_ARRAY_TASK_ID"
