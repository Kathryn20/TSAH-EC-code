# Hand-built cost observations only; this test generates no trial or mapping.
source("development/debug/simulation_pilot.R")
checks <- 0L
check <- function(x, label) {
  checks <<- checks + 1L
  if (!isTRUE(x)) stop("Pilot helper check failed: ", label)
}
rejects <- function(expr) inherits(tryCatch({force(expr); NULL}, error = identity), "error")
records <- data.frame(task_id = c("a", "b", "c", "d", "e"), phase = "runtime",
  scenario_id = "H1", profile_id = c("p1", "p1", "p2", "p2", "p2"),
  status = c("completed", "completed", "completed", "failed", "not_started"),
  stage2_started = c(FALSE, TRUE, TRUE, NA, NA), stringsAsFactors = FALSE)
times <- data.frame(task_id = c("a", "b", "b", "c", "d"),
  stage = c("trial_total", "trial_total", "final_analysis", "trial_total", "trial_total"),
  elapsed_sec = c(1, 3, 2, 10, 20), stringsAsFactors = FALSE)
out <- summarize_pilot_runtime(times, records)
p1 <- subset(out, profile_id == "p1" & stage == "trial_total" & scope == "all_requested_tasks")
check(nrow(p1) == 1L && p1$requested_tasks_in_scope == 2L && p1$measured_tasks == 2L,
      "all requested tasks and measured tasks have explicit counts")
check(p1$mean_sec == 2 && p1$median_sec == 2 && p1$max_sec == 3,
      "hand-calculated costs")
p1s2 <- subset(out, profile_id == "p1" & stage == "trial_total" & scope == "known_stage2_tasks")
check(p1s2$requested_tasks_in_scope == 1L && p1s2$measured_tasks == 1L && p1s2$mean_sec == 3,
      "Stage 2 timing excludes known early stops")
p2 <- subset(out, profile_id == "p2" & stage == "trial_total" & scope == "all_requested_tasks")
check(p2$requested_tasks_in_scope == 3L && p2$measured_tasks == 2L &&
      p2$measured_failed_tasks == 1L && p2$mean_sec == 15,
      "failed costs retained and pending task not fabricated")
check(length(unique(out$profile_id)) == 2L && nrow(out) == 6L,
      "paired profiles are never pooled")
check(rejects(summarize_pilot_runtime(rbind(times, times[1L, ]), records)),
      "duplicate measurements rejected")
bad <- times; bad$elapsed_sec[1L] <- NA_real_
check(rejects(summarize_pilot_runtime(bad, records)), "missing elapsed value rejected")
bad <- times; bad$elapsed_sec[1L] <- -1
check(rejects(summarize_pilot_runtime(bad, records)), "negative time rejected")
bad <- times; bad$task_id[1L] <- "foreign"
check(rejects(summarize_pilot_runtime(bad, records)), "foreign task rejected")
check(rejects(summarize_pilot_runtime(times, rbind(records, records[1L, ]))),
      "duplicate requested tasks rejected")
check(nrow(summarize_pilot_runtime(times[FALSE, ], records)) == 0L,
      "no measurements remains explicit empty table")
failed <- data.frame(task_id = c("d", "d"), stage = "trial_failed_attempt",
  elapsed_sec = c(12, 18), attempt_id = c(1L, 2L))
cost <- subset(summarize_pilot_runtime(failed, records), scope == "all_requested_tasks")
check(cost$measured_tasks == 1L && cost$measured_observations == 2L &&
      cost$mean_sec == 15 && cost$timing_unit == "failed_attempt",
      "retry costs are attempts, not extra independent requested trials")
cat("Simulation-pilot helper tests passed:", checks, "\n")
