#!/bin/bash
# Submit one array of candidate owners, then collect after all array tasks end.
set -euo pipefail
if [[ $# -ne 1 ]]; then
  echo 'Usage: bash submit_calibration.sh /absolute/prepared/plan' >&2
  exit 2
fi
plan="$(cd "$1" && pwd -P)"
controller="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/calibration.R"
test -f "$plan/deployment_manifest.rds"
test -f "$plan/collect.sbatch"
Rscript --vanilla "$controller" status "$plan"
mkdir "$plan/submission" || {
  echo 'A submission record already exists. Inspect it before any resubmission.' >&2
  exit 1
}
if [[ -f "$plan/candidates.sbatch" ]]; then
  array="$(sbatch --parsable "$plan/candidates.sbatch")"
  array="${array%%;*}"
  [[ "$array" =~ ^[0-9]+$ ]]
  printf '%s\n' "$array" > "$plan/submission/array_job_id.txt"
  collect="$(sbatch --parsable --dependency="afterany:$array" "$plan/collect.sbatch")"
else
  collect="$(sbatch --parsable "$plan/collect.sbatch")"
fi
collect="${collect%%;*}"
[[ "$collect" =~ ^[0-9]+$ ]]
printf '%s\n' "$collect" > "$plan/submission/collection_job_id.txt"
printf 'Collection job: %s\nSubmission records: %s/submission\n' "$collect" "$plan"
