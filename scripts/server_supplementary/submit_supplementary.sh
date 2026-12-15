#!/bin/bash
# Explicit operator commands only; sourcing or checking never submits a job.
set -euo pipefail
directory=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
command=${1:-check}
if [ "$#" -gt 1 ] || [[ ! "$command" =~ ^(check|prepare|submit|status)$ ]]; then
  echo 'Use submit_supplementary.sh check|prepare|submit|status.' >&2
  exit 2
fi
source "$directory/common.sh"
supplementary_environment
directory="$TSAHEC_SUPPLEMENTARY_PROJECT/scripts/server_supplementary"
entry="$directory/run_supplementary.R"

save_environment() {
  local record=$1 name
  printf 'variable\tvalue\n' > "$record/submission_environment.tsv"
  for name in TSAHEC_SUPPLEMENTARY_PROJECT TSAHEC_SUPPLEMENTARY_OUTPUT \
      TSAHEC_SUPPLEMENTARY_VALIDATION_REVIEW TSAHEC_SUPPLEMENTARY_PRIMARY_RESULTS \
      TSAHEC_SUPPLEMENTARY_SEEDS TSAHEC_SUPPLEMENTARY_PRIOR_LIST \
      TSAHEC_SUPPLEMENTARY_RSCRIPT R_LIBS_USER; do
    printf '%s\t%s\n' "$name" "${!name-}" >> "$record/submission_environment.tsv"
  done
}

# Save each scheduler reply immediately; ambiguous failures retain the reservation.
submit_job() {
  local label=$1 record=$2 reply job_id
  shift 2
  local -a invocation=(sbatch --parsable --propagate=NONE --export=ALL "$@")
  printf '%q ' "${invocation[@]}" > "$record/$label.command.txt"
  printf '\n' >> "$record/$label.command.txt"
  if ! "${invocation[@]}" > "$record/$label.sbatch.stdout" 2> "$record/$label.sbatch.stderr"; then
    cat "$record/$label.sbatch.stderr" >&2
    echo "STOP: inspect the retained $label submission record before retrying." >&2
    return 1
  fi
  reply=$(cat "$record/$label.sbatch.stdout")
  job_id=${reply%%;*}
  if [[ ! "$job_id" =~ ^[0-9]+$ ]]; then
    echo "STOP: unexpected scheduler reply; inspect $record/$label.sbatch.stdout." >&2
    return 1
  fi
  printf '%s\n' "$job_id" > "$record/$label.job_id.txt"
  printf '%s\n' "$job_id"
}

case "$command" in
  check)
    "$TSAHEC_SUPPLEMENTARY_RSCRIPT" --vanilla "$entry" preview
    printf 'PASS: read-only preview; no preparation, RNG reservation or submission.\n'
    ;;
  prepare)
    test ! -e "$TSAHEC_SUPPLEMENTARY_OUTPUT" || {
      echo 'STOP: the output exists; inspect its original preparation rather than replacing it.' >&2
      exit 1
    }
    launch="${TSAHEC_SUPPLEMENTARY_OUTPUT}.launch"
    test -d "$(dirname "$launch")" || {
      echo 'STOP: create and inspect the output parent before preparation.' >&2
      exit 1
    }
    mkdir "$launch" # Atomic reservation; preserved if scheduler status is ambiguous.
    cp "$directory/prepare_supplementary.sbatch" "$launch/submitted_script.sbatch"
    cp "$directory/supplementary_config.R" "$launch/supplementary_config.R"
    cp "$TSAHEC_SUPPLEMENTARY_PROJECT/SHA256SUMS" "$launch/deployment_SHA256SUMS"
    save_environment "$launch"
    date -u '+%Y-%m-%dT%H:%M:%SZ' > "$launch/submitted_at_utc.txt"
    prepare_job=$(submit_job prepare "$launch" \
      --output="$launch/prepare-%j.out" --error="$launch/prepare-%j.err" \
      "$directory/prepare_supplementary.sbatch")
    printf 'stage\tjob_id\nprepare\t%s\n' "$prepare_job" > "$launch/job_ids.tsv"
    cat "$launch/job_ids.tsv"
    printf 'Prepare records: %s\n' "$launch"
    ;;
  submit)
    test -r "$TSAHEC_SUPPLEMENTARY_OUTPUT/frozen.rds" || {
      echo 'STOP: review a completed supplementary preparation first.' >&2
      exit 1
    }
    test ! -e "$TSAHEC_SUPPLEMENTARY_OUTPUT/collection.rds" || {
      echo 'STOP: a completed collection exists; inspect the saved results.' >&2
      exit 1
    }
    # Existing frozen-study reader validates identity/source/runtime before submission.
    "$TSAHEC_SUPPLEMENTARY_RSCRIPT" --vanilla "$entry" status
    record="$TSAHEC_SUPPLEMENTARY_OUTPUT/submission"
    mkdir "$record" # Refuses a second full-array submission.
    mkdir -p "$TSAHEC_SUPPLEMENTARY_OUTPUT/slurm"
    cp "$directory/run_supplementary.sbatch" "$record/submitted_array.sbatch"
    cp "$directory/collect_supplementary.sbatch" "$record/submitted_collect.sbatch"
    cp "$directory/supplementary_config.R" "$record/supplementary_config.R"
    cp "$TSAHEC_SUPPLEMENTARY_PROJECT/SHA256SUMS" "$record/deployment_SHA256SUMS"
    save_environment "$record"
    date -u '+%Y-%m-%dT%H:%M:%SZ' > "$record/submitted_at_utc.txt"
    array_job=$(submit_job array "$record" \
      --output="$TSAHEC_SUPPLEMENTARY_OUTPUT/slurm/supp-%A_%a.out" \
      --error="$TSAHEC_SUPPLEMENTARY_OUTPUT/slurm/supp-%A_%a.err" \
      "$directory/run_supplementary.sbatch")
    printf 'stage\tjob_id\narray\t%s\n' "$array_job" > "$record/job_ids.tsv"
    collect_job=$(submit_job collect "$record" --dependency="afterok:$array_job" \
      --output="$TSAHEC_SUPPLEMENTARY_OUTPUT/slurm/collect-%j.out" \
      --error="$TSAHEC_SUPPLEMENTARY_OUTPUT/slurm/collect-%j.err" \
      "$directory/collect_supplementary.sbatch")
    printf 'collect\t%s\n' "$collect_job" >> "$record/job_ids.tsv"
    cat "$record/job_ids.tsv"
    printf 'Submission records: %s\n' "$record"
    ;;
  status)
    "$TSAHEC_SUPPLEMENTARY_RSCRIPT" --vanilla "$entry" status
    record="$TSAHEC_SUPPLEMENTARY_OUTPUT/submission/job_ids.tsv"
    if [ -r "$record" ]; then
      cat "$record"
      ids=$(awk 'NR>1 && $2 ~ /^[0-9]+$/ {if (n++) printf ","; printf "%s", $2}' "$record")
      if [ -n "$ids" ]; then
        sacct -X -j "$ids" --format=JobID%22,State%16,Elapsed,ExitCode
      fi
    fi
    ;;
esac
