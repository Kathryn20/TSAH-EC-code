.layout_loader_worker <-
function (loader, output) 
{
    Sys.setenv(R_PARALLEL_PORT = "11000")
    seed_existed <- exists(".Random.seed", .GlobalEnv, inherits = FALSE)
    seed_before <- if (seed_existed) 
        get(".Random.seed", .GlobalEnv)
    else NULL
    kind_before <- RNGkind()
    loaded <- character()
    for (name in c("rnorm", "runif", "rbinom", "rchisq", "rgamma", 
        "rbeta", "rpois", "rexp", "rt")) {
        suppressMessages(trace(name, tracer = quote(stop("A loader attempted an RNG draw.")), 
            print = FALSE, where = asNamespace("stats")))
    }
    for (name in c("sample", "sample.int", "set.seed")) {
        suppressMessages(trace(name, tracer = quote(stop("A loader attempted RNG allocation.")), 
            print = FALSE, where = baseenv()))
    }
    source <- function(file, ...) {
        loaded <<- c(loaded, as.character(file))
        base::source(file, ...)
    }
    assign("source", source, envir = .GlobalEnv)
    error <- tryCatch({
        source(loader, local = FALSE)
        NULL
    }, error = identity)
    report <- list(loader = loader, success = is.null(error), 
        message = if (is.null(error)) NULL else conditionMessage(error), 
        loaded = unique(loaded), functions = ls(.GlobalEnv, all.names = TRUE), 
        rng_unchanged = identical(seed_existed, exists(".Random.seed", 
            .GlobalEnv, inherits = FALSE)) && identical(seed_before, 
            if (exists(".Random.seed", .GlobalEnv, inherits = FALSE)) get(".Random.seed", 
                .GlobalEnv) else NULL) && identical(kind_before, 
            RNGkind()))
    saveRDS(report, output, version = 3L)
    if (!report$success || !report$rng_unchanged) 
        quit(save = "no", status = 1L)
}

args <- commandArgs(TRUE)
.layout_loader_worker(args[1L], args[2L])
