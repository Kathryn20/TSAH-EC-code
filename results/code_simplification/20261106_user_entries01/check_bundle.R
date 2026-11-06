# Definitions-only checks on an extracted clean distribution. No engine execution.
args <- commandArgs(TRUE)
root <- normalizePath(args[[1L]], mustWork=TRUE)
stopifnot(!exists(".Random.seed", .GlobalEnv, inherits=FALSE))
namespaces <- loadedNamespaces()
previous <- getwd()
setwd(tempdir())
e1 <- new.env(parent=globalenv()); e2 <- new.env(parent=globalenv())
source(file.path(root,"user","simulation_aim1.R"), local=e1)
source(file.path(root,"user","simulation_aim2.R"), local=e2)
stopifnot(all(vapply(c("aim1_config","prepare_aim1_user","run_aim1_user"),
  exists, logical(1), envir=e1, inherits=FALSE)))
stopifnot(all(vapply(c("aim2_config","prepare_aim2_user","run_aim2_user"),
  exists, logical(1), envir=e2, inherits=FALSE)))
stopifnot(!exists(".Random.seed", .GlobalEnv, inherits=FALSE),
  identical(sort(namespaces),sort(loadedNamespaces())))
for (p in list.files(root,"\\.R$",recursive=TRUE,full.names=TRUE)) parse(p)
setwd(previous)
cat("PASS: clean distribution imports both user entries from unrelated cwd;\n")
cat("all 24 R files parse; no engine/package/RNG/patient execution.\n")
