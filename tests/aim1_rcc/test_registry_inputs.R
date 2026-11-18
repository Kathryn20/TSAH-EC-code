# Pure path-list composition. No schedules, patients or random draws generated.
source('user/aim1_rcc.R')
before <- if (exists('.Random.seed', .GlobalEnv, inherits=FALSE)) .Random.seed else NULL
cfg <- aim1_rcc_config('/unit/validation', '/unit/aim1', 2026111891L,
  prior_rng_schedule_files=c('/unit/new.csv','/unit/shared.csv'))
engine <- new.env(parent=emptyenv())
engine$.aim1_rcc_prior_files <- c('/unit/older.csv','/unit/shared.csv')
wanted <- c('/unit/new.csv','/unit/shared.csv','/unit/older.csv','/unit/primary.csv')
stopifnot(identical(.aim1_rcc_prior_inputs(cfg,engine,'/unit/primary.csv'),wanted))
stopifnot(identical(before,if(exists('.Random.seed',.GlobalEnv,inherits=FALSE)) .Random.seed else NULL))
cat('PASS: additional schedules, original Validation registry and primary-plan reservation are unioned without duplicates.\n')
cat('Patients, RNG component streams, trials, bootstrap draws and Slurm submissions: 0.\n')
