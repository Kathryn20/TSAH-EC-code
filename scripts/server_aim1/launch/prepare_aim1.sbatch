#!/bin/bash
#SBATCH --account=genacc_q
#SBATCH --partition=genacc_q
#SBATCH --job-name=tsahec-aim1-prepare
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=1
#SBATCH --mem=32G
#SBATCH --time=02:00:00

# Future explicit preparation only. No package installation or simulation.
set -euo pipefail
: "${SLURM_JOB_ID:?Run this template inside a Slurm allocation.}"
: "${TSAHEC_AIM1_PROJECT:?Set the verified fd5d1c6 deployment directory.}"
: "${TSAHEC_AIM1_OUTPUT:?Set a new Aim 1 result directory.}"
: "${TSAHEC_AIM1_SEED:?Supply the prespecified formal seed; preview did not select one.}"
: "${TSAHEC_AIM1_PRIOR_LIST:?Supply the additional prior RNG schedule path list.}"
: "${R_LIBS_USER:?Reuse the exact accepted Validation library environment.}"
test -r "$TSAHEC_AIM1_PRIOR_LIST"
test ! -e "$TSAHEC_AIM1_OUTPUT" || {
  echo "STOP: output already exists; preserve it and inspect before recovery." >&2
  exit 1
}
export OMP_NUM_THREADS=1 OPENBLAS_NUM_THREADS=1 MKL_NUM_THREADS=1
launch=${TSAHEC_AIM1_LAUNCH:-/gpfs/home/yk20y/TSAH-EC-aim1-launch}
(
  cd "$launch"
  sha256sum --quiet -c SHA256SUMS
)
cd "$TSAHEC_AIM1_PROJECT"
sha256sum --quiet -c SHA256SUMS
# Existing CLI performs full R4000 evidence/readiness and RNG checks before
# freezing either Aim 1 plan. Missing or nonpassing Validation stops it.
exec /usr/bin/time -v /usr/bin/Rscript --vanilla \
  "$TSAHEC_AIM1_PROJECT/scripts/server_aim1/current/run_aim1.R" prepare
