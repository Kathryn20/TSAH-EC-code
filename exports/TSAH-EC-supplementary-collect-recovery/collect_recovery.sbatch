#!/bin/bash
#SBATCH --account=genacc_q
#SBATCH --partition=genacc_q
#SBATCH --job-name=tsahec-supp-recover
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=1
#SBATCH --mem=16G
#SBATCH --time=02:00:00

set -euo pipefail
: "${TSAHEC_SUPP_RECOVERY_BUNDLE:?Set the extracted standalone recovery bundle path.}"
exec /bin/bash "$TSAHEC_SUPP_RECOVERY_BUNDLE/run.sh" collect
