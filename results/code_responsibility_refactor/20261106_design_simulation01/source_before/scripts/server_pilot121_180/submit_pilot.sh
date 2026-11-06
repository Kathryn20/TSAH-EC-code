#!/bin/bash
# This script submits pilot jobs only. The accepted formal deployment is separate.
set -euo pipefail
[[ $# -eq 1 ]] || { echo 'Usage: bash submit_pilot.sh /absolute/pilot-plan' >&2; exit 2; }
plan="$(cd "$1" && pwd -P)"
controller="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/pilot.R"
test -f "$plan/pilot_plan.rds"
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
printf 'Pilot collection job: %s\nSubmission directory: %s/submission\n' "$collect" "$plan"
