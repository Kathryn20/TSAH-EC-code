args <- commandArgs(TRUE)
payload <- normalizePath(if (length(args)) args[[1L]] else
  "exports/TSAH-EC-RCC-b5ae76e/aim2_validation_R4000/aim2-validation-R4000-b5ae76e-rccfix2")
root <- "/private/tmp/tsahec-validation-launcher-tests"
Sys.setenv(PATH = paste(file.path(root, "bin"), Sys.getenv("PATH"), sep = ":"))
stopifnot(!isNamespaceLoaded("tsahec"))
for (file in c("configure.R", "validation_job.R")) {
  invisible(parse(file = file.path(payload, file)))
  sys.source(file.path(payload, file), envir = .GlobalEnv)
}
stopifnot(!isNamespaceLoaded("tsahec"))
cat("PASS: R syntax and definition-only loading, no tsahec namespace loaded.\n")

failure <- function(expression) inherits(tryCatch({force(expression); NULL}, error = identity), "error")
review <- tempfile("review-", tmpdir = root)
dir.create(review)
launcher <- file.path(review, "launcher")
dir.create(launcher)
dir.create(file.path(launcher, "logs"))
batch <- file.path(launcher, "submit_validation.sbatch")
validation_write_sbatch(batch, review, "/usr/bin/Rscript", "/test/library:/test/dependencies")
stopifnot(system2("bash", c("-n", shQuote(batch))) == 0L)
text <- readLines(batch)
stopifnot(any(text == "#SBATCH --time=3-00:00:00"), any(text == "#SBATCH --mem=16G"),
          any(text == "#SBATCH --cpus-per-task=1"), !any(grepl("^#SBATCH --array", text)))
cat("PASS: generated single-worker Slurm script, resources and shell syntax.\n")

claim <- validation_job_claim(review, "run")
stopifnot(failure(validation_job_claim(review, "run")))
stopifnot(failure(validation_job_main(c("check", review))))
foreign <- claim
foreign$owner$pid <- -1L
validation_job_release(foreign)
stopifnot(dir.exists(claim$path))
validation_job_release(claim)
stopifnot(!dir.exists(claim$path))
cat("PASS: exclusive execution lock, check-mode lock guard and owner-only release.\n")

stopifnot(failure(validation_job_checksums(review)))
file <- file.path(review, "data.txt")
writeLines("original", file)
previous <- getwd()
setwd(review)
stopifnot(system2("sha256sum", "data.txt", stdout = "SHA256SUMS") == 0L)
setwd(previous)
validation_job_checksums(review)
writeLines("changed", file)
stopifnot(suppressWarnings(failure(validation_job_checksums(review))))
cat("PASS: checksum verification accepts original and rejects missing/changed artifacts.\n")

stopifnot(failure(validation_job_resume_check(list(output_dir = file.path(review, "absent")))))
partial <- file.path(review, "partial")
dir.create(partial)
stopifnot(failure(validation_job_resume_check(list(output_dir = partial))))
stopifnot(failure(validation_job_main(c("unsupported", review))))
cat("PASS: missing/partial resume inputs and unsupported actions rejected.\n")

checker <- file.path(root, "partition_check.R")
invisible(parse(file = checker))
cases <- list(four_days = c("4-00:00:00"), unlimited = "infinite",
              repeated_equal = c("4-00:00:00", "4-00:00:00"),
              too_short = "2-12:00:00", ambiguous = c("4-00:00:00", "5-00:00:00"),
              unknown = "unknown")
accepted <- c(TRUE, TRUE, TRUE, FALSE, FALSE, FALSE)
for (i in seq_along(cases)) {
  file <- file.path(root, paste0("partition_", names(cases)[i], ".txt"))
  writeLines(cases[[i]], file)
  result <- suppressWarnings(system2(file.path(R.home("bin"), "Rscript"),
    c("--vanilla", shQuote(checker), shQuote(file)), stdout = TRUE, stderr = TRUE))
  status <- attr(result, "status")
  passed <- is.null(status) || status == 0L
  stopifnot(identical(passed, accepted[[i]]))
}
cat("PASS: 6 fixed partition-limit cases.\n")
cat("Validation trials executed: 0; patient generation: 0; bootstrap draws: 0; Slurm submissions: 0.\n")
