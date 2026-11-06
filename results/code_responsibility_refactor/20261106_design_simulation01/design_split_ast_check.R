# AST-only migration check. Never sources modules or invokes a function body.
root <- normalizePath(getwd(), mustWork = TRUE)
audit <- file.path(root, "results/code_responsibility_refactor/20261106_design_simulation01")
snapshot <- file.path(audit, "source_before")
old_paths <- c("R/design/prototype_source.R", "R/design/prototype_analysis.R",
               "R/design/prototype_ec.R", "R/design/aim1_methods.R")
new_paths <- c("R/design/source_ps.R", "R/design/final_analysis.R",
               "R/design/ec_information.R", "R/simulation/stage2_implementation.R",
               "R/design/matching_planning.R", "R/simulation/stage2_comparators.R")
definitions <- function(base, paths) {
  result <- list()
  for (path in paths) {
    exprs <- parse(file.path(base, path), keep.source = FALSE)
    for (expr in exprs) {
      if (is.call(expr) && identical(expr[[1L]], as.name("<-")) &&
          is.symbol(expr[[2L]]) && is.call(expr[[3L]]) &&
          identical(expr[[3L]][[1L]], as.name("function"))) {
        name <- as.character(expr[[2L]])
        if (!is.null(result[[name]])) stop("Duplicate function: ", name)
        result[[name]] <- list(path = path, expression = expr[[3L]])
      }
    }
  }
  result
}
old <- definitions(snapshot, old_paths)
new <- definitions(root, new_paths)
stopifnot(setequal(names(old), names(new)))
rows <- do.call(rbind, lapply(sort(names(old)), function(name) {
  same <- identical(old[[name]]$expression, new[[name]]$expression)
  stopifnot(same)
  data.frame(function_name = name, old_file = old[[name]]$path,
             new_file = new[[name]]$path, identical_function_AST = same)
}))
write.csv(rows, file.path(audit, "design_split_function_map.csv"), row.names = FALSE)
cat("PASS:", nrow(rows), "function ASTs identical across design/simulation split; no modules executed.\n")
