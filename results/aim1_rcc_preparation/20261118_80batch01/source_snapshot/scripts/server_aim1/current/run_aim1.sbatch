#!/bin/bash
#SBATCH --account=genacc_q
#SBATCH --partition=genacc_q
#SBATCH --job-name=tsahec-aim1
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=1
#SBATCH --mem=16G
#SBATCH --time=24:00:00
#SBATCH --array=1-80%10

set -euo pipefail
: "${TSAHEC_AIM1_PROJECT:?Set the absolute checkout directory before submitting.}"
: "${TSAHEC_AIM1_OUTPUT:?Set the prepared output directory before submitting.}"
: "${R_LIBS_USER:?Use the accepted RCC tsahec library.}"
[[ "${SLURM_ARRAY_TASK_ID:-}" =~ ^([1-9]|[1-7][0-9]|80)$ ]] || exit 2
export OMP_NUM_THREADS=1 OPENBLAS_NUM_THREADS=1 MKL_NUM_THREADS=1
cd "$TSAHEC_AIM1_PROJECT"
exec /usr/bin/time -v /usr/bin/Rscript --vanilla \
  "$TSAHEC_AIM1_PROJECT/scripts/server_aim1/current/run_aim1.R" \
  run "$SLURM_ARRAY_TASK_ID"
