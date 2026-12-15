# Generate an external launcher for an existing independent-validation plan.
# This entry checks the plan and writes scripts. It does not execute trials.

validation_write_sbatch <- function(path, review, rscript, library) {
  launcher <- file.path(review, "launcher")
  logs <- file.path(launcher, "logs")
  lines <- c(
    "#!/bin/bash -l",
    "#SBATCH --job-name=tsahec-validation",
    "#SBATCH --account=genacc_q",
    "#SBATCH --partition=genacc_q",
    "#SBATCH --nodes=1",
    "#SBATCH --ntasks=1",
    "#SBATCH --cpus-per-task=1",
    "#SBATCH --mem=16G",
    "#SBATCH --time=3-00:00:00",
    paste0("#SBATCH --output=", shQuote(file.path(logs, "validation-%j.out"))),
    paste0("#SBATCH --error=", shQuote(file.path(logs, "validation-%j.err"))),
    "",
    "set -euo pipefail",
    paste0("export R_LIBS_USER=", shQuote(library)),
    "export OMP_NUM_THREADS=1 OPENBLAS_NUM_THREADS=1 MKL_NUM_THREADS=1",
    paste0("review=", shQuote(review)),
    "mode=${1:-run}",
    "case \"$mode\" in",
    "  run|resume) ;;",
    "  *) printf 'Use run or resume.\\n' >&2; exit 2 ;;",
    "esac",
    "cd \"$review\"",
    "sha256sum --quiet -c SHA256SUMS",
    "cd \"$review/launcher\"",
    "sha256sum --quiet -c SHA256SUMS",
    paste("exec /usr/bin/time -v -o",
      '"$review/launcher/logs/resources-${SLURM_JOB_ID}.txt"',
      shQuote(rscript), "--vanilla", shQuote(file.path(launcher, "validation_job.R")),
      '"$mode" "$review"')
  )
  writeLines(lines, path)
  invisible(path)
}

configure_validation_launcher <- function(review, directory) {
  review <- normalizePath(review, mustWork = TRUE)
  directory <- normalizePath(directory, mustWork = TRUE)
  required <- file.path(review, c("validation_plan.rds", "preflight.json", "SHA256SUMS"))
  if (!all(file.exists(required))) stop("Use the completed validation prepare directory.")
  if (!nzchar(Sys.getenv("R_LIBS_USER"))) stop("Use the accepted RCC R library.")
  spec <- jsonlite::read_json(file.path(review, "preflight.json"), simplifyVector = TRUE)
  if (!identical(spec$status, "prepared_not_started") ||
      !identical(spec$selected_candidate_id, "candidate-2d3d32b16232d272") ||
      spec$requested_trials != 8000L || spec$component_states != 88000L ||
      spec$budget$R != 4000L || spec$budget$B != 1000L || spec$budget$B_boot != 1000L ||
      spec$formal_validation_trials_executed != 0L || spec$reused_states != 0L) {
    stop("Preparation does not match the selected rule and requested validation budget.")
  }
  launcher <- file.path(review, "launcher")
  rscript <- normalizePath(file.path(R.home("bin"), "Rscript"), mustWork = TRUE)
  library <- Sys.getenv("R_LIBS_USER")
  scripts <- c("validation_job.R", "configure.R")
  if (dir.exists(launcher)) {
    originals <- file.path(directory, scripts)
    copies <- file.path(launcher, scripts)
    if (!all(file.exists(copies)) ||
        !identical(unname(tools::md5sum(originals)), unname(tools::md5sum(copies)))) {
      stop("An existing launcher has different sources. Preserve it for inspection.")
    }
    saved <- jsonlite::read_json(file.path(launcher, "launch_configuration.json"),
                                simplifyVector = TRUE)
    if (!identical(saved$review_dir, review) || !identical(saved$rscript, rscript) ||
        !identical(saved$R_LIBS_USER, library) ||
        !identical(saved$plan_md5, unname(tools::md5sum(required[[1L]])))) {
      stop("The existing launcher belongs to another plan or R environment.")
    }
  } else {
    if (!dir.create(launcher)) stop("Cannot create the launcher directory.")
    if (!dir.create(file.path(launcher, "logs"))) stop("Cannot create the log directory.")
    if (!all(file.copy(file.path(directory, scripts), file.path(launcher, scripts)))) {
      stop("Cannot copy launcher sources.")
    }
    config <- list(
      schema = "tsahec_external_amended_validation_launcher_v1",
      source_commit = "b5ae76e1d867c6e83cc9a2c3cf78a7e43d68ff51",
      review_dir = review, plan_path = required[[1L]],
      plan_md5 = unname(tools::md5sum(required[[1L]])),
      amendment_path = file.path(review, "budget_amendment.rds"),
      amendment_md5 = unname(tools::md5sum(file.path(review, "budget_amendment.rds"))),
      validation_plan_signature = spec$validation_plan_signature,
      frozen_design_id = spec$frozen_design_id,
      selected_candidate_id = spec$selected_candidate_id,
      seed = spec$seed, budget = spec$budget, workflow_dir = spec$workflow_dir,
      rscript = rscript, R_LIBS_USER = library,
      resources = list(account = "genacc_q", partition = "genacc_q", cpus = 1L,
                       memory_gb = 16L, hours = 72L),
      formal_validation_trials_executed = 0L
    )
    jsonlite::write_json(config, file.path(launcher, "launch_configuration.json"),
                        auto_unbox = TRUE, pretty = TRUE, digits = 16)
    validation_write_sbatch(file.path(launcher, "submit_validation.sbatch"),
                            review, rscript, library)
    previous <- getwd()
    tryCatch({
      setwd(launcher)
      status <- system2("sha256sum", c(scripts, "submit_validation.sbatch",
        "launch_configuration.json"), stdout = "SHA256SUMS")
      if (status != 0L) stop("Cannot hash launcher files.")
    }, finally = setwd(previous))
  }
  status <- system2(rscript, c("--vanilla", shQuote(file.path(launcher, "validation_job.R")),
                              "check", shQuote(review)))
  if (status != 0L) stop("The saved-plan pre-submit check failed.")
  cat("PASS: validation launcher prepared; no job submitted.\n")
  cat("Slurm script:", file.path(launcher, "submit_validation.sbatch"), "\n")
  invisible(launcher)
}

if (sys.nframe() == 0L) {
  args <- commandArgs(TRUE)
  if (length(args) != 1L) stop("Use configure.R VALIDATION_REVIEW_DIRECTORY")
  script <- sub("^--file=", "", grep("^--file=", commandArgs(), value = TRUE))
  directory <- dirname(normalizePath(script, mustWork = TRUE))
  configure_validation_launcher(args[[1L]], directory)
}
