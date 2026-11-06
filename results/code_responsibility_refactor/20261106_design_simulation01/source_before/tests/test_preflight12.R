# Deterministic scope/contract tests only; no simulation or bootstrap calls.
source("R/load_calibration_preflight12.R")
checks <- 0L
check <- function(ok) { stopifnot(isTRUE(ok)); checks <<- checks + 1L }
rejects <- function(expr) inherits(tryCatch({ force(expr); NULL }, error = identity), "error")
spec <- preflight12_specification()
check(identical(spec$budget, list(R = 2000L, B = 1000L, B_boot = 1000L)))
check(length(spec$search_config$eta_grid) * length(spec$search_config$theta_U_grid) == 60L)
check(identical(spec$search_config$candidates, 140:200))
check(!spec$launch_authorized && is.null(spec$selected_candidate_id))
before <- if (exists(".Random.seed", .GlobalEnv, inherits = FALSE)) get(".Random.seed", .GlobalEnv) else NULL
original <- prepare_hybrid_calibration
safe <- with_preflight12_no_data({ list(total = sum(1:5), r = make_complete_trial_streams(20261106L)) })
check(safe$value$total == 15 && safe$guard$random_variates_generated == 0L)
check(identical(original, prepare_hybrid_calibration))
after <- if (exists(".Random.seed", .GlobalEnv, inherits = FALSE)) get(".Random.seed", .GlobalEnv) else NULL
check(identical(before, after))
check(rejects(with_preflight12_no_data(stats::rnorm(1))))
check(rejects(with_preflight12_no_data(sample.int(4, 1))))
check(rejects(with_preflight12_no_data(prepare_hybrid_calibration())))
check(rejects(with_preflight12_no_data(make_stage2_reservoir())))
check(rejects(with_preflight12_no_data(tryCatch(stats::runif(1), error = function(e) NULL))))
check(!inherits(stats::rnorm, "functionWithTrace") && identical(original, prepare_hybrid_calibration))
check(identical(before, if (exists(".Random.seed", .GlobalEnv, inherits = FALSE)) get(".Random.seed", .GlobalEnv) else NULL))
prior <- preflight12_prior_paths(); states <- .production_prior_states(prior)
check(length(prior) == 19L && length(states) == 1884L)
fp <- trial_batch_source_fingerprints("development/preflight/calibration_preflight12.R")
m <- list(schema = "tsah_ec_preflight12_manifest_v1", specification = spec,
  source_fingerprints = fp, launch_authorized = FALSE, selected_candidate_id = NULL)
m$integrity_signature <- .simulation_signature(m)
check(isTRUE(validate_preflight12_manifest(m, spec, fp)))
wrapped <- with_preflight12_no_data(list(manifest = m))
check(isTRUE(validate_preflight12_manifest(wrapped$value$manifest, spec, fp)))
check(rejects(validate_preflight12_manifest(wrapped$manifest, spec, fp)))
json_path <- tempfile("batch12-json-", fileext = ".json")
.preflight12_json(m, json_path)
json_m <- jsonlite::read_json(json_path)
check("selected_candidate_id" %in% names(json_m) && is.null(json_m$selected_candidate_id))
check(is.null(jsonlite::fromJSON('{"selected_candidate_id":null}')$selected_candidate_id))
unlink(json_path)
bad <- m; bad$specification$budget$R <- 2001L
check(rejects(validate_preflight12_manifest(bad, spec, fp)))
bad <- spec; bad$master_seed <- 1L
check(rejects(validate_preflight12_manifest(m, bad, fp)))
badfp <- fp; badfp$md5 <- "tampered"
check(rejects(validate_preflight12_manifest(m, spec, badfp)))
bad <- m; bad$selected_candidate_id <- "manual_winner"
check(rejects(validate_preflight12_manifest(bad, spec, fp)))
bad <- m; bad$launch_authorized <- TRUE
check(rejects(validate_preflight12_manifest(bad, spec, fp)))
b80 <- cp_program_bounds(80,0,2000); b81 <- cp_program_bounds(81,0,2000)
check(b80$U <= .05 && b81$U > .05)
check(cp_program_bounds(1635,0,2000)$L < .80 && cp_program_bounds(1636,0,2000)$L >= .80)
check(identical(cp_program_bounds(79,1,2000)$U, b80$U))
check(rejects(cp_program_bounds(2000,1,2000)))
cat("Batch12 contracts/no-data:", checks, "deterministic checks passed; no random variates generated.\n")
