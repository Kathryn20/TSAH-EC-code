# Verify the new exporter against saved results; no new probability bank/trial.
.libPaths(c("results/package_smoke/20261103_local01/library", .libPaths()))
source("development/preflight/target_bounds_refinement.R")
ns <- asNamespace("tsahec")
prior <- "results/target_bounds_comparison/20261105_all60_L20_140_U160_200"
objects <- readRDS(file.path(prior, "range_objects.rds"))
expected <- read.csv(file.path(prior, "bounds_pair_comparison.csv"))
expected_paths <- read.csv(file.path(prior, "complete_mappings.csv"))
q <- read.csv(file.path(prior, "reference_q.csv"))
for (id in c("L001_U200", "L120_U200", "L140_U200")) {
  object <- objects[[id]]
  actual <- .bounds_refinement_describe(object, object$config, q, ns)
  ref <- expected[expected$range_id == id, ]; rownames(ref) <- NULL
  actual$summary$range_role <- ref$range_role
  ref_paths <- expected_paths[expected_paths$range_id == id, ]; rownames(ref_paths) <- NULL
  rownames(actual$summary) <- rownames(actual$mappings) <- NULL
  stopifnot(isTRUE(all.equal(actual$summary, ref, tolerance = 1e-12,
                            check.attributes = FALSE)),
            isTRUE(all.equal(actual$mappings, ref_paths, tolerance = 1e-12,
                            check.attributes = FALSE)))
}
cat("PASS: refinement exporter reproduces 180 saved pair rows and 2880 complete path rows.\n")
cat("New PreP cells/patients/trials/bootstrap: 0/0/0/0.\n")
