# Isolated current-profile Aim 1 debug adapter. No installed namespace changes.
# Purpose/input/output: supplied fixed inputs -> existing paired packet engine.
# Basis: frozen b5ae76e, manuscript 477eec3 Sections 7.1/7.2. Not a validated M.

load_aim1_debug_engine <- function(source_files) {
  if (!requireNamespace("tsahec", quietly = TRUE)) stop("Install the frozen tsahec package first.")
  ns <- asNamespace("tsahec")
  if (!identical(ns$.tsahec_package_provenance()$source_commit,
                 "b5ae76e1d867c6e83cc9a2c3cf78a7e43d68ff51")) {
    stop("This isolated adapter requires the frozen b5ae76e package.")
  }
  ns$tsah_source_files("package")
  extra <- normalizePath(source_files, mustWork = TRUE)
  stopifnot(is.character(extra), length(extra) > 0L, !anyDuplicated(extra))
  scope <- new.env(parent = ns)
  bind <- function(name, fun) { environment(fun) <- scope; assign(name, fun, scope) }
  scope$.debug_sources <- extra
  scope$.debug_reference <- ns$design_reference_parameters()
  scope$.debug_original_sources <- ns$.aim1_sources
  scope$.debug_original_config <- ns$.aim1_config
  bind(".debug_matches", function(spec) {
    fixed <- list(n_S = 70L, x = 42L, M = 155L, n_H = 300L, R = 1L,
      B = 1000L, B_boot = 1000L, M_source = "supplied_debug",
      manuscript_commit = .debug_reference$manuscript_commit)
    all(vapply(names(fixed), function(name) identical(spec[[name]], fixed[[name]]), logical(1))) &&
      identical(spec$scenario_ids, c("H0", "H1")) &&
      identical(spec$settings, list(moderate = list(lambda = .50, baseline_profile = "stable"))) &&
      is.null(spec[["sensitivity"]]) && is.null(spec[["validation_dir"]])
  })
  # Replace only the historical debug dimension guard and its error text.
  # All other original spec checks, including formal qualification, are kept.
  original <- ns$.aim1_spec
  old <- quote(spec$n_S != 68L || spec$x <= 28L || spec$x >= 45L || spec$B_boot < 2L)
  replacement <- quote(!.debug_matches(spec))
  hits <- 0L
  rewrite <- function(node) {
    if (identical(node, old)) { hits <<- hits + 1L; return(replacement) }
    if (is.call(node)) for (i in seq_along(node)) node[[i]] <- rewrite(node[[i]])
    if (identical(node, "This fixed-input interface requires n_S=68, continuation x in 29:44, positive M and B_boot>=2.")) {
      return("This isolated debug requires 70/42/300/155, H0/H1 R=1, moderate overlap and B=B_boot=1000.")
    }
    node
  }
  body(original) <- rewrite(body(original))
  if (hits != 1L) stop("The frozen historical guard changed; inspect before using this adapter.")
  bind(".debug_spec_impl", original)
  bind(".aim1_spec", function(spec) {
    if (!is.list(spec) || !identical(spec[["M_source"]], "supplied_debug")) {
      stop("This entry accepts supplied_debug only; formal handoff is not supported here.")
    }
    .debug_spec_impl(spec)
  })
  bind(".aim1_sources", function() unique(c(.debug_original_sources(), .debug_sources)))
  bind(".aim1_config", function(plan, task) {
    config <- .debug_original_config(plan, task)
    ref <- .debug_reference
    config$r_L <- ref$r_L; config$r_U <- ref$r_U
    config$manuscript_project <- ref$manuscript_project
    config$manuscript_commit <- ref$manuscript_commit
    config$target_status <- "supplied_debug_target_not_validated"
    config$budget_interpretation <- "One debug packet per scenario; B=B_boot=1000."
    validate_prototype_config(config)
    config
  })
  for (name in c("prepare_aim1_plan", "validate_aim1_plan", "run_aim1_replicate",
                 ".aim1_run_replicate", ".aim1_build_packet")) {
    bind(name, get(name, ns, inherits = FALSE))
  }
  lockEnvironment(scope, bindings = TRUE)
  scope
}
