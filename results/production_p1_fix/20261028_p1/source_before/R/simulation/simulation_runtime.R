# Shared descriptive runtime summary, extracted unchanged from the Batch4 pilot.
# No patients, random streams, or controllers are executed by this module.

# Purpose: summarize measured elapsed times without pooling paired profiles.
# Input: long task/stage timings and ALL requested records. Output: long cost
# summary with counts, means/medians/p90/max by profile and Stage 2 membership.
summarize_pilot_runtime <- function(timings, records) {
  required <- c("task_id", "stage", "elapsed_sec")
  if (!is.data.frame(timings) || !all(required %in% names(timings))) {
    stop("Runtime summary needs task_id, stage and elapsed_sec.", call. = FALSE)
  }
  if (!"attempt_id" %in% names(timings)) timings$attempt_id <- rep(1L, nrow(timings))
  if (anyNA(timings$attempt_id) || any(timings$attempt_id < 1L |
      timings$attempt_id != floor(timings$attempt_id)) ||
      anyDuplicated(paste(timings$task_id, timings$stage, timings$attempt_id, sep = "\r")) ||
      any(!is.finite(timings$elapsed_sec) | timings$elapsed_sec < 0)) {
    stop("Runtime observations must have unique task/stage keys and finite elapsed time.", call. = FALSE)
  }
  matched <- match(timings$task_id, records$task_id)
  if (anyNA(matched) || anyDuplicated(records$task_id)) {
    stop("Runtime observations must bind to the requested task manifest.", call. = FALSE)
  }
  data <- cbind(timings[c(required, "attempt_id")], records[matched,
    c("phase", "scenario_id", "profile_id", "status", "stage2_started"), drop = FALSE])
  rownames(data) <- NULL
  out <- list()
  for (scope in c("all_requested_tasks", "known_stage2_tasks")) {
    take <- if (scope == "known_stage2_tasks") data$stage2_started %in% TRUE else rep(TRUE, nrow(data))
    d <- data[take, , drop = FALSE]
    if (!nrow(d)) next
    groups <- split(seq_len(nrow(d)), interaction(d$phase, d$scenario_id,
      d$profile_id, d$stage, drop = TRUE, lex.order = TRUE))
    for (index in groups) {
      g <- d[index, , drop = FALSE]
      id <- g[1L, c("phase", "scenario_id", "profile_id", "stage"), drop = FALSE]
      requested <- records$phase == id$phase & records$scenario_id == id$scenario_id &
                   records$profile_id == id$profile_id
      if (scope == "known_stage2_tasks") requested <- requested & records$stage2_started %in% TRUE
      out[[length(out) + 1L]] <- cbind(id, data.frame(scope = scope,
        requested_tasks_in_scope = sum(requested), measured_tasks = length(unique(g$task_id)),
        measured_observations = nrow(g),
        timing_unit = if (id$stage == "trial_failed_attempt") "failed_attempt" else "trial_stage",
        measured_completed_tasks = length(unique(g$task_id[g$status == "completed"])),
        measured_failed_tasks = length(unique(g$task_id[g$status == "failed"])),
        mean_sec = mean(g$elapsed_sec), median_sec = stats::median(g$elapsed_sec),
        p90_sec = unname(stats::quantile(g$elapsed_sec, .90)), max_sec = max(g$elapsed_sec),
        stringsAsFactors = FALSE))
    }
  }
  if (length(out)) { result <- do.call(rbind, out); rownames(result) <- NULL; result } else data.frame()
}

