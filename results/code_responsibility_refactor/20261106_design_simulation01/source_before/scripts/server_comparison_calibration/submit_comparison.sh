#!/bin/bash
set -euo pipefail
[[ $# -eq 1 ]] || { echo 'Usage: bash submit_comparison.sh /absolute/comparison-plan' >&2; exit 2; }
plan="$(cd "$1" && pwd -P)"
controller="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/comparison.R"
test -f "$plan/comparison_manifest.rds"
test -f "$plan/collect.sbatch"
Rscript --vanilla "$controller" status "$plan"
mkdir "$plan/submission" || { echo 'Inspect existing submission before resubmission.' >&2; exit 1; }
if [[ -f "$plan/candidates.sbatch" ]]; then
  array="$(sbatch --parsable "$plan/candidates.sbatch")"; array="${array%%;*}"
  [[ "$array" =~ ^[0-9]+$ ]]
  printf '%s\n' "$array" > "$plan/submission/array_job_id.txt"
  collect="$(sbatch --parsable --dependency="afterany:$array" "$plan/collect.sbatch")"
else
  collect="$(sbatch --parsable "$plan/collect.sbatch")"
fi
collect="${collect%%;*}"; [[ "$collect" =~ ^[0-9]+$ ]]
printf '%s\n' "$collect" > "$plan/submission/collection_job_id.txt"
printf 'Comparison collection job: %s\nSubmission directory: %s/submission\n' "$collect" "$plan"
