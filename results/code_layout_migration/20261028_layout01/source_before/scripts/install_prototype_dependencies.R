# Deliberately local installation; no packages are added to the system library.
lib <- file.path(getwd(), ".prototype-lib")
dir.create(lib, showWarnings = FALSE)
packages <- c("jsonlite", "brglm2", "detectseparation")
install.packages(packages, lib = lib, repos = "https://cloud.r-project.org",
                 type = "source")
cat("Installed in", normalizePath(lib), "\n")
