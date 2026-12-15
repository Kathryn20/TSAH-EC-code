#!/bin/bash
# Explicit stages only. Inspect saved scheduler replies before any recovery.
set -euo pipefail
directory=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
command=${1:-check}
if [ "$#" -gt 1 ] || [[ ! "$command" =~ ^(check|prepare|submit|status)$ ]]; then
  echo 'Use submit_aim1_shift.sh check|prepare|submit|status.' >&2
  exit 2
fi
source "$directory/common.sh"
aim1_shift_environment
directory="$TSAHEC_AIM1_SHIFT_PROJECT/scripts/server_aim1_shift"
entry="$directory/run_aim1_shift.R"

save_environment() {
  local record=$1 name
  printf 'variable\tvalue\n' > "$record/submission_environment.tsv"
  for name in TSAHEC_AIM1_SHIFT_PROJECT TSAHEC_AIM1_SHIFT_OUTPUT \
      TSAHEC_AIM1_SHIFT_VALIDATION_REVIEW TSAHEC_AIM1_SHIFT_PRIMARY_RESULTS \
      TSAHEC_AIM1_SHIFT_SUPPLEMENTARY_RESULTS TSAHEC_AIM1_SHIFT_SEEDS \
      TSAHEC_AIM1_SHIFT_PRIOR_LIST TSAHEC_AIM1_SHIFT_RSCRIPT R_LIBS_USER; do
    printf '%s\t%s\n' "$name" "${!name-}" >> "$record/submission_environment.tsv"
  done
}

check_slots() {
  local required=$1 used
  used=$(squeue --array --noheader --user="$(id -un)" --account=genacc_q \
    --format='%i' | awk 'END {print NR+0}') || return 1
  [[ "$used" =~ ^[0-9]+$ ]] || return 1
  if (( used + required > 100 )); then
    printf 'STOP: need %s free genacc_q submission slots; %s are occupied (limit 100).\n' \
      "$required" "$used" >&2
    return 1
  fi
}

submit_job() {
  local label=$1 record=$2 reply job_id
  shift 2
  local -a invocation=(sbatch --parsable --propagate=NONE --export=ALL "$@")
  printf '%q ' "${invocation[@]}" > "$record/$label.command.txt" || return 1
  printf '\n' >> "$record/$label.command.txt" || return 1
  if ! "${invocation[@]}" > "$record/$label.sbatch.stdout" 2> "$record/$label.sbatch.stderr"; then
    cat "$record/$label.sbatch.stderr" >&2
    printf 'STOP: inspect retained %s submission records before retrying.\n' "$label" >&2
    return 1
  fi
  reply=$(cat "$record/$label.sbatch.stdout") || return 1
  job_id=${reply%%;*}
  [[ "$job_id" =~ ^[0-9]+$ ]] || {
    echo "STOP: unexpected scheduler reply; inspect $record/$label.sbatch.stdout." >&2
    return 1
  }
  printf '%s\n' "$job_id" > "$record/$label.job_id.txt" || return 1
  printf '%s\t%s\n' "$label" "$job_id" >> "$record/job_ids.tsv" || return 1
  printf '%s\n' "$job_id"
}

case "$command" in
  check)
    "$TSAHEC_AIM1_SHIFT_RSCRIPT" --vanilla "$entry" preview
    printf 'PASS: read-only preview; no preparation, stream reservation or submission.\n'
    ;;
  prepare)
    test ! -e "$TSAHEC_AIM1_SHIFT_OUTPUT" || {
      echo 'STOP: output exists; inspect its original preparation.' >&2
      exit 1
    }
    check_slots 1
    launch="${TSAHEC_AIM1_SHIFT_OUTPUT}.launch"
    test -d "$(dirname "$launch")" || {
      echo 'STOP: create and inspect the output parent before preparation.' >&2
      exit 1
    }
    mkdir "$launch"
    cp "$directory/prepare_aim1_shift.sbatch" "$launch/submitted_script.sbatch"
    cp "$directory/aim1_shift_config.R" "$launch/aim1_shift_config.R"
    cp "$TSAHEC_AIM1_SHIFT_PROJECT/SHA256SUMS" "$launch/deployment_SHA256SUMS"
    save_environment "$launch"
    date -u '+%Y-%m-%dT%H:%M:%SZ' > "$launch/submitted_at_utc.txt"
    printf 'stage\tjob_id\n' > "$launch/job_ids.tsv"
    prepare_job=$(submit_job prepare "$launch" \
      --output="$launch/prepare-%j.out" --error="$launch/prepare-%j.err" \
      "$launch/submitted_script.sbatch")
    cat "$launch/job_ids.tsv"
    printf 'Prepare records: %s\n' "$launch"
    ;;
  submit)
    test -r "$TSAHEC_AIM1_SHIFT_OUTPUT/frozen.rds" || {
      echo 'STOP: review a completed X5-shift preparation first.' >&2
      exit 1
    }
    test ! -e "$TSAHEC_AIM1_SHIFT_OUTPUT/collection.rds" || {
      echo 'STOP: inspect the saved completed collection.' >&2
      exit 1
    }
    "$TSAHEC_AIM1_SHIFT_RSCRIPT" --vanilla "$entry" status
    check_slots 41
    record="$TSAHEC_AIM1_SHIFT_OUTPUT/submission"
    mkdir "$record"
    mkdir -p "$TSAHEC_AIM1_SHIFT_OUTPUT/slurm"
    cp "$directory/run_aim1_shift.sbatch" "$record/submitted_array.sbatch"
    cp "$directory/collect_aim1_shift.sbatch" "$record/submitted_collect.sbatch"
    cp "$directory/aim1_shift_config.R" "$record/aim1_shift_config.R"
    cp "$TSAHEC_AIM1_SHIFT_PROJECT/SHA256SUMS" "$record/deployment_SHA256SUMS"
    save_environment "$record"
    date -u '+%Y-%m-%dT%H:%M:%SZ' > "$record/submitted_at_utc.txt"
    printf 'stage\tjob_id\n' > "$record/job_ids.tsv"
    array_job=$(submit_job array "$record" \
      --output="$TSAHEC_AIM1_SHIFT_OUTPUT/slurm/shift-%A_%a.out" \
      --error="$TSAHEC_AIM1_SHIFT_OUTPUT/slurm/shift-%A_%a.err" \
      "$record/submitted_array.sbatch")
    collect_job=$(submit_job collect "$record" --dependency="afterok:$array_job" \
      --output="$TSAHEC_AIM1_SHIFT_OUTPUT/slurm/collect-%j.out" \
      --error="$TSAHEC_AIM1_SHIFT_OUTPUT/slurm/collect-%j.err" \
      "$record/submitted_collect.sbatch")
    cat "$record/job_ids.tsv"
    printf 'Collect dependency: afterok:%s\nSubmission records: %s\n' "$array_job" "$record"
    ;;
  status)
    "$TSAHEC_AIM1_SHIFT_RSCRIPT" --vanilla "$entry" status
    record="$TSAHEC_AIM1_SHIFT_OUTPUT/submission/job_ids.tsv"
    if [ -r "$record" ]; then
      cat "$record"
      ids=$(awk 'NR>1 && $2 ~ /^[0-9]+$/ {if (n++) printf ","; printf "%s", $2}' "$record")
      if [ -n "$ids" ]; then
        sacct -X -j "$ids" --format=JobID%22,State%16,Elapsed,ExitCode
      fi
    fi
    ;;
esac
