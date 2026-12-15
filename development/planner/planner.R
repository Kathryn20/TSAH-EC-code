# Pure helpers; run from the planner directory. The example only needs shiny.
pc_stop <- function(ok,msg) if (!isTRUE(ok)) stop(msg,call.=FALSE)

pc_load <- function(root) {
  env <- new.env(parent=environment(pc_load))
  source(file.path(root,"R/source_manifest.R"),local=env)
  files <- env$tsah_source_files("aim1")
  for (f in files[!basename(files) %in% c("source_manifest.R","load_design.R","load_aim1.R")])
    sys.source(file.path(root,f),envir=env)
  for (f in c("lock_timing.R","lock_timing_summary.R","fixed_history.R","fixed_planning.R"))
    sys.source(file.path(root,"development/pilots",f),envir=env)
  env
}

pc_presets <- c(0,.4,1,2)
pc_pools <- c("P10","P50","P90")
pc_example <- function(x,pool,mode) {
  pc_stop(pool %in% pc_pools && mode %in% c("pre","post"),"Select a pool and forecast setting.")
  u <- x[x$pool==pool & x$context==mode,]
  pc_stop(nrow(u)==12L && all(u$replicates==400L) && all(u$n_with_remaining==400L) &&
            !anyDuplicated(u[c("shift_SD","kappa")]) && setequal(u$shift_SD,pc_presets) &&
            setequal(u$kappa,c(.3,.5,.7)) && all(u$n_twice<=u$n_over) &&
            all(u$n_plan>=0 & u$n_plan<=400) &&
            all(abs(u$final_CC-u$planned_CC-u$topup_size)<1e-8),"Invalid example panel.")
  list(cells=u, M=155L, n=400L, pool=pool, mode=mode, floor=.10, xi=.5,
       seed=551903621L, source="Example", engine="cached",B=1000L)
}

pc_new <- function(engine,pool,mode,M,cc_floor,quantile,n,seed,progress=function(i,n) NULL) {
  pc_stop(pool %in% pc_pools && mode %in% c("pre","post"),"Choose a synthetic panel.")
  int <- function(x,a,b) is.numeric(x) && length(x)==1L && is.finite(x) && x==floor(x) && x>=a && x<=b
  pc_stop(int(M,60,300) && int(n,10,500) && int(cc_floor,5,100) &&
          int(quantile,5,95) && int(seed,1,2e9),
          "Use whole numbers: M 60–300, paths 10–500, floor 5–100%, quantile 5–95%, seed 1–2000000000.")
  pc_stop(!seed %in% c(551903621L,601286951L,65281937L,746128903L),
          "Choose a seed not reserved for the example or earlier pilots.")
  engine$require_prototype_dependencies()
  cfg <- engine$lt_config(seed=as.integer(seed))
  cfg$M <- cfg$n_cc_cap <- as.integer(M)
  cfg$rho_min <- cc_floor/100
  cfg$xi <- quantile/100
  bank <- engine$fh_catalog(cfg)
  prep <- engine$fh_prepare(bank$historical[[pool]],if (mode=="post") bank$stage1 else NULL,
                            cfg,"cached",forecast_seed=601286951L)
  streams <- engine$lt_streams(n,as.integer(seed))
  x <- do.call(rbind,lapply(seq_len(n),function(i) {
    out <- engine$fh_one(prep,i,streams[[i]],fast=TRUE)
    if (i==1 || i==n || i%%max(1L,floor(n/40))==0L) progress(i,n)
    out
  }))
  u <- engine$fh_summary(x,n,M,c(.3,.5,.7),pc_presets)$cells
  u$n_plan <- round(n*u$planonly_P_I_below_M)
  u$n_twice <- round(u$n_with_remaining*u$P_CC_gt_2E)
  list(cells=u,M=M,n=n,pool=pool,mode=mode,floor=cfg$rho_min,xi=cfg$xi,
       seed=seed,source="New simulation",engine="cached",B=cfg$B)
}

pc_review <- function(panel, shifts, ratio, short_pct, over_pct) {
  pc_stop(is.numeric(shifts) && length(shifts)>0 && !anyDuplicated(shifts) &&
            all(shifts %in% pc_presets),"Include at least one Stage 2 shift.")
  pc_stop(ratio %in% c(1,2),"Select 1:1 or 2:1.")
  valid <- function(x) is.numeric(x) && length(x)==1 && is.finite(x) && x>=.1 && x<=99.9
  pc_stop(valid(short_pct) && valid(over_pct),"Use thresholds from 0.1% to 99.9%.")
  u <- panel$cells[panel$cells$shift_SD %in% shifts,]
  u <- u[order(u$shift_SD,u$kappa),]
  pc_stop(nrow(u)==3L*length(shifts) && all(u$replicates==panel$n),"Incomplete panel.")
  pc_stop(all(u$n_with_remaining==u$replicates),
          "One or more paths had no assignments remaining. Review them outside this screen.")
  if (ratio==2) u$n_over <- u$n_twice
  sc <- fh_screen(u,short_pct/100,over_pct/100)
  s <- sc$by_timing
  z <- data.frame(source=panel$source,pool=panel$pool,stage1=panel$mode,M=panel$M,
    min_CC_fraction=panel$floor,forecast_quantile=panel$xi,prediction_draws=panel$B,
    paired_seed=panel$seed,catalog_seed=65281937L,
    frozen_forecast_seed=if (panel$mode=="post") 601286951L else NA_integer_,
    engine=panel$engine,n=panel$n,shift_SD=u$shift_SD,kappa=u$kappa,
    initial_CC_mean=u$planned_CC,final_CC_mean=u$final_CC,top_up_mean=u$topup_size,
    top_up_p90=u$p90_extra_CC,plan_only_short_risk=u$n_plan/panel$n,
    short_count=u$n_short,short_risk=u$n_short/panel$n,mean_gap=u$mean_shortfall,
    remaining_CC_per_E_limit=ratio,over_count=u$n_over,over_risk=u$n_over/panel$n,
    short_upper=sc$by_shift$upper_short,over_upper=sc$by_shift$upper_allocation,
    short_limit=short_pct/100,over_limit=over_pct/100,family_size=sc$family_size,
    MC_alpha=sc$alpha,within_scenario=sc$by_shift$within_limits,
    all_selected_scenarios=s$all_scenarios_within[match(u$kappa,s$kappa)],
    no_credit_final_count=u$n_fallback)
  list(summary=s, rows=z, panel=panel, short=short_pct/100,over=over_pct/100,
       ratio=ratio,shifts=sort(shifts),family=sc$family_size)
}
