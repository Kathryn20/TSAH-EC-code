# Local-only planner. Launch from repository root: shiny::runApp("development/planner")
library(shiny)
source("planner.R",local=TRUE)
source("../pilots/fixed_planning.R",local=TRUE)
pc_data <- read.csv("example.csv")
pc_root <- normalizePath("../..")
pc_ready <- file.exists(file.path(pc_root,"R/source_manifest.R")) &&
  all(vapply(c("brglm2","detectseparation","jsonlite"),requireNamespace,logical(1),quietly=TRUE))
pct <- function(x,d=2) paste0(formatC(x*100,format="f",digits=d),"%")
num <- function(x) formatC(x,format="f",digits=2)
pick <- function(id,title,choices,selected) selectInput(id,title,choices,selected,selectize=FALSE)
ui <- fluidPage(
  tags$head(tags$link(rel="stylesheet",href="planner.css")),
  title="TSAH-EC | Recruitment planner",lang="en",
  tags$header(div(class="top",div(class="brand",span(class="mark","T"),"TSAH-EC"),
    span(class="purpose","Hybrid trial design"),span(class="tag","Synthetic data only"))),
  tags$main(
    div(class="intro",h1("When should external controls be locked?"),
      p("Compare the risk of falling short of the control target with the demands on recruitment after the checkpoint.")),
    div(class="shell",
      tags$aside(
        div(class="sidegroup",h3("Study assumptions"),
          pick("source","Data source",c("Worked example"="example","New simulation"="new"),"example"),
          pick("pool","Fixed historical pool",pc_pools,"P50"),
          pick("mode","Stage 1 baselines",c("Same cohort & forecast"="post","Redraw in each trial"="pre"),"post"),
          conditionalPanel("input.source=='new'",
            if (pc_ready) tagList(
              numericInput("M","Experimental target (M)",155,60,300,1),
              div(class="pair",numericInput("floor","CC floor %",10,5,100,1),
                  numericInput("xi","Forecast %ile",50,5,95,1)),
              numericInput("n","Paired paths (10–500)",50,10,500,1),
              numericInput("seed","Simulation seed",87192743,1,2e9,1),
              actionButton("go","Run simulation",class="btn-primary"),
              p(class="help","All four shifts. Run locally. Small runs illustrate the workflow; more paths improve precision.")) else
              p(class="warn","New runs require the full repository and brglm2, detectseparation and jsonlite. The worked example is available."))),
        div(class="sidegroup",h3("Screening criteria"),
          checkboxGroupInput("shifts","Stage 2 shift in X5 (SD)",choices=c("0"="0","0.4"="0.4","1"="1","2"="2"),
                             selected=c("0","0.4","1"),inline=TRUE),
          pick("ratio","Remaining CC : experimental",c("Flag above 1 : 1"="1","Flag above 2 : 1"="2"),"1"),
          numericInput("short","Max. shortfall risk (%)",10,.1,99.9,.5),
          numericInput("over","Max. allocation risk (%)",10,.1,99.9,.5),
          p(class="help","Illustrative thresholds. The ratio flags the remaining assignments; it does not cap them.")),
        actionButton("restore","Reset example",class="reset")),
      div(class="outputArea",
        uiOutput("headline"),
        uiOutput("screen"),
        div(class="box",h2("Observed risks by lock timing"),
          p(class="note","Each line is a case-mix shift. The dashed line marks your tolerance, not the statistical upper bound."),
          uiOutput("key"),
          plotOutput("risks",height="300px"),
          uiOutput("interpret")),
        div(class="box",div(class="rowTitle",h2("Enrollment & shortfall"),downloadButton("save","Export CSV")),
            uiOutput("detail")),
        tags$details(class="box",tags$summary("How to read this analysis"),
          includeHTML("guide.html")))),
    tags$footer("Research use only. No treatment outcomes, live allocation or patient uploads. Estimates are conditional on synthetic assumptions.")))

pc_table <- function(header,rows) div(class="scroll",tags$table(
  tags$thead(tags$tr(lapply(header,function(h) tags$th(scope="col",h)))),
  tags$tbody(lapply(rows,function(row) tags$tr(lapply(row,tags$td))))))
pc_plot <- function(r) {
  z <- r$rows
  cols <- c("#50677F","#00766F","#B24C1B","#7946B5")[match(r$shifts,pc_presets)]
  layout <- if (dev.size("in")[1]<5.2) c(2,1) else c(1,2)
  old <- par(mfrow=layout,mar=c(4.5,3.5,2,1),oma=c(.1,.2,.4,.2),
             family="sans",fg="#446074",col.axis="#38566C",col.main="#14344B")
  on.exit(par(old))
  for (i in 1:2) {
    lim <- c(r$short,r$over)[i]
    v <- if (i==1) z$short_risk else z$over_risk
    ymax <- min(1,ceiling(10*max(.1,lim,v)*1.03)/10)
    plot(c(.258,.742),c(-.045*ymax,1.02*ymax),axes=FALSE,type="n",xlab="",ylab="",
         main=c("Proxy shortfall",paste0("Above ",r$ratio,":1 after lock"))[i],cex.main=1.06)
    ys <- seq(0,ymax,length.out=5)
    abline(h=ys,col="#DFE7EB",lwd=1)
    axis(2,at=ys,labels=paste0(round(100*ys,1),"%"),las=1,cex.axis=.87,lwd=0)
    grid <- c(.3,.5,.7)
    axis(1,at=grid,labels=pct(grid,0),lwd=0,cex.axis=.94)
    abline(h=lim,lty=2,col="#5E6874",lwd=1.5)
    for (j in seq_along(r$shifts)) {
      f <- z$shift_SD==r$shifts[j]
      lines(z$kappa[f],v[f],type="b",pch=c(1,15,17,18)[match(r$shifts[j],pc_presets)],
            lwd=2.1,col=cols[j],cex=1.3)
    }
    mtext("Lock threshold in each arm",1,line=2.55,cex=.82,col="#446074")
  }
}

server <- function(input,output,session) {
  current <- reactiveVal(NULL)
  problem <- reactiveVal(NULL)
  setup <- reactive(list(pool=input$pool,mode=input$mode,M=input$M,cc_floor=input$floor,
                         quantile=input$xi,n=input$n,seed=input$seed))
  observeEvent(input$go,{
    req(pc_ready, input$source=="new")
    args <- setup()
    problem(NULL)
    current(NULL)
    tryCatch({
      b <- withProgress(message="Simulating all four shifts",value=0,{
        do.call(pc_new,c(list(engine=pc_load(pc_root)),args,list(progress=function(i,n)
          setProgress(value=i/n,detail=paste("Path",i,"of",n)))))
      })
      current(list(settings=args,panel=b))
    }, error=function(e) problem(conditionMessage(e)))
  })
  observeEvent(input$restore,{
    updateSelectInput(session,"source",selected="example")
    updateSelectInput(session,"pool",selected="P50")
    updateSelectInput(session,"mode",selected="post")
    updateSelectInput(session,"ratio",selected="1")
    updateCheckboxGroupInput(session,"shifts",selected=c("0","0.4","1"))
    updateNumericInput(session,"short",value=10)
    updateNumericInput(session,"over",value=10)
    current(NULL)
    problem(NULL)
  })
  panel <- reactive({
    req(input$pool,input$mode,input$source)
    if (input$source=="example") return(pc_example(pc_data,input$pool,input$mode))
    validate(need(pc_ready,"Choose the worked example or install simulation dependencies."))
    v <- current()
    validate(need(!is.null(v) && identical(setup(),v$settings),
      if (is.null(problem())) "Run the simulation to see results for these assumptions." else problem()))
    v$panel
  })
  result <- reactive({
    b <- panel()
    tryCatch(pc_review(b,as.numeric(input$shifts),as.numeric(input$ratio),input$short,input$over),
             error=function(e) validate(need(FALSE,conditionMessage(e))))
  })
  output$headline <- renderUI({
    r <- result()
    b <- r$panel
    keep <- r$summary$kappa[r$summary$all_scenarios_within]
    div(class=if(length(keep)) "verdict" else "verdict none",
        span(class="eyebrow",paste(b$source,b$pool,if(b$mode=="post") "Fixed Stage 1" else "Redrawn Stage 1",sep="   /   ")),
        h2(if(length(keep)) paste("Within both limits:",paste(pct(keep,0),collapse=", "))
           else "No tested timing meets both limits"),
        p(paste0(b$n," paired paths per cell  ·  M = ",b$M,"  ·  CC floor ",pct(b$floor,0),
                 "  ·  Forecast quantile ",num(b$xi),"  ·  Seed ",b$seed)),
        if(!length(keep)) p("Review the binding scenarios and simulation precision before changing the design."),
        if(b$n<100) p("Small run: upper bounds can remain high even with no events."))
  })
  output$screen <- renderUI({
    r <- result()
    s <- r$summary
    fmt <- function(x,l) span(class=if(x>l)"high" else "below",pct(x))
    div(class="box", h2("Across all selected shifts"),
      p(class="note",paste0("Largest one-sided upper bounds. A timing must meet both limits in every selected scenario. ",
        "95% Monte Carlo coverage across ",r$family," bounds in this panel (Bonferroni).")),
      pc_table(c("Lock","Shortfall upper","Allocation upper","Screen"),
        lapply(seq_len(nrow(s)),function(i)
          list(strong(pct(s$kappa[i],0)),fmt(s$worst_short[i],r$short),fmt(s$worst_allocation[i],r$over),
            if (s$all_scenarios_within[i]) span(class="badgeOK","Within") else span(class="outside","Outside")))))
  })
  output$key <- renderUI({
      div(class="legend",lapply(result()$shifts,function(d) {
        j <- match(d,pc_presets)
        span(style=paste0("color:",c("#50677F","#00766F","#B24C1B","#7946B5")[j]),
             paste(c("○","■","▲","◆")[j],d,"SD"))
      }))
  })
  output$risks <- renderPlot({
    r <- result()
    pc_plot(r)
  },res=108,alt="Observed shortfall and post-lock allocation risks. Exact values in the enrollment table.")
  output$interpret <- renderUI({
    r <- result()
    z <- subset(r$rows, shift_SD==max(r$shifts))
    a <- z[2,]
    b <- z[3,]
    div(class="readout",strong(paste0("At +",a$shift_SD," SD, 50% vs 70%. ")),
      paste0("Mean final CCs: ",num(a$final_CC_mean)," vs ",num(b$final_CC_mean),
        ". Shortfalls: ",a$short_count," vs ",b$short_count," of ",b$n,
        ". Above ",r$ratio,":1 after lock: ",a$over_count," vs ",b$over_count," of ",b$n,"."))
  })
  output$detail <- renderUI({
    r <- result()
    z <- r$rows
    tagList(p(class="note","CC counts are means. Plan risk is the shortfall rate without reassessment. All risks below are observed, not upper bounds."),
      pc_table(c("Shift","Lock","Initial CC","Final CC","Added","Plan risk","Shortfall",paste0(">",r$ratio,":1")),
        lapply(seq_len(nrow(z)),function(i) list(paste0(z$shift_SD[i]," SD"),strong(pct(z$kappa[i],0)),
          num(z$initial_CC_mean[i]),num(z$final_CC_mean[i]),num(z$top_up_mean[i]),
          pct(z$plan_only_short_risk[i]),pct(z$short_risk[i]),pct(z$over_risk[i])))),
      if(any(z$no_credit_final_count>0))p(class="warn","Some final EC fits received zero credit. See no_credit_final_count in the export."))
  })
  output$save <- downloadHandler(filename=function() paste0("TSAH-EC_",result()$panel$pool,"_screen.csv"),
    content=function(file)write.csv(result()$rows,file,row.names=FALSE))
}
shinyApp(ui,server)
