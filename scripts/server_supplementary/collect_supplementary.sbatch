#!/bin/bash
#SBATCH --account=genacc_q
#SBATCH --partition=genacc_q
#SBATCH --job-name=tsahec-supp-tables
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=1
#SBATCH --mem=16G
#SBATCH --time=12:00:00

set -euo pipefail
: "${SLURM_JOB_ID:?Run inside a Slurm allocation.}"
: "${TSAHEC_SUPPLEMENTARY_PROJECT:?Set the verified supplementary project directory.}"
source "$TSAHEC_SUPPLEMENTARY_PROJECT/scripts/server_supplementary/common.sh"
supplementary_environment
exec /usr/bin/time -v "$TSAHEC_SUPPLEMENTARY_RSCRIPT" --vanilla \
  "$TSAHEC_SUPPLEMENTARY_PROJECT/scripts/server_supplementary/run_supplementary.R" collect
