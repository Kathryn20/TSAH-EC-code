# From the repository root. Does not write in the checkout or change a trial plan.
if (!requireNamespace("shiny",quietly=TRUE)) {
  message("SKIP: install shiny to test the optional planner.")
} else local({
  wd <- setwd("development/planner")
  on.exit(setwd(wd))
  source("app.R",local=TRUE)
  bad <- function(expr) inherits(try(force(expr),silent=TRUE),"try-error")
  for (id in pc_pools) for (ctx in c("post","pre")) {
    b <- pc_example(pc_data,id,ctx)
    z <- pc_review(b,pc_presets,1,10,10)
    w <- pc_review(b,pc_presets,2,10,10)
    stopifnot(all(w$rows$over_count<=z$rows$over_count),
              all(w$rows$short_count==z$rows$short_count),
              all(z$rows$over_risk==z$rows$over_count/b$n),nrow(z$rows)==12L,
              all(z$rows$all_selected_scenarios==
                z$summary$all_scenarios_within[match(z$rows$kappa,z$summary$kappa)]))
    if (ctx=="post") stopifnot(!any(z$summary$all_scenarios_within))
  }
  stopifnot(bad(pc_review(b,numeric(),1,10,10)),bad(pc_review(b,3,1,10,10)),
            bad(pc_review(b,1,1,0,10)),bad(pc_review(b,1,0,5,5)),
            bad(pc_example(pc_data[-1,],"P10","post")),
            bad(pc_new(NULL,"P10","pre",30,10,50,10,1)))
  shiny::testServer(server,{
    session$setInputs(source="example",pool="P50",mode="post",shifts=c("0","0.4","1"),
                      short=10,over=10,ratio="1",M=155,floor=10,xi=50,n=10,seed=87192743)
    z <- result()
    stopifnot(identical(z$summary$all_scenarios_within,c(FALSE,TRUE,FALSE)),
              identical(z$rows$over_count[z$rows$shift_SD==1],c(0L,6L,143L)) ||
                all(z$rows$over_count[z$rows$shift_SD==1]==c(0,6,143)),
              grepl("Within both limits: 50%",output$headline$html,fixed=TRUE),
              grepl("35.75%",output$detail$html,fixed=TRUE),
              grepl("8.81%",output$screen$html,fixed=TRUE),
              !is.null(output$risks$src))
    file <- read.csv(output$save)
    stopifnot(nrow(file)==9,all(file$over_count==z$rows$over_count))
    session$setInputs(ratio="2")
    stopifnot(result()$rows$over_count[9]==2, sum(result()$summary$all_scenarios_within)==2)
    session$setInputs(ratio="1",shifts=c("0","0.4","1","2"))
    stopifnot(!any(result()$summary$all_scenarios_within))
    session$setInputs(shifts=character(0))
    stopifnot(bad(result()))
    if(pc_ready) {
      session$setInputs(source="new",shifts=c("1"))
      stopifnot(bad(result()))
      session$setInputs(go=1)
      stopifnot(result()$panel$n==10,result()$panel$M==155,nrow(result()$rows)==3L)
      session$setInputs(M=160)
      stopifnot(bad(result()))
    }
  })
  message("PASS: planner inputs, bounds, strict ratios, CSV export, reactive outputs and stale results.")
})
