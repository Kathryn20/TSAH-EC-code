source('R/load_calibration.R',local=FALSE)
source('R/load_validation.R',local=FALSE)
source('R/reporting/table8_export.R',local=FALSE)
source('user/aim2_calibration.R',local=FALSE)
source('user/aim2_validation.R',local=FALSE)
files<-sort(unique(c(tsah_source_files('production'),'R/reporting/table8_export.R',
 'R/simulation/aim2_calibration_user.R','R/simulation/aim2_validation_user.R',
 'user/aim2_calibration.R','user/aim2_validation.R')))
section<-function(file){
 if(grepl('calibration/',file)||grepl('aim2_calibration',file))return('4.1-4.2;7.3;S1-S2')
 if(grepl('validation/|aim2_validation|reporting/',file))return('4.2;7.3;S2-S3.1;Table8')
 if(grepl('source_ps|ec_information|matching',file))return('5.1-5.3;S3-S4')
 if(grepl('recruitment|stage2_implementation',file))return('5.3;S3')
 if(grepl('final_analysis',file))return('6.1-6.3;S3.1')
 if(grepl('planning_helpers|target_size',file))return('4.1-4.2;S1-S2')
 if(grepl('design_stage1|design_reference|design_config',file))return('3;7.1;7.3')
 if(grepl('data_generation|simulation_data|reservoir',file))return('7.1.2;7.3;S2')
 if(grepl('simulate_complete_trial',file))return('3-6;7.3;S2-S3.1')
 if(grepl('simulation_summary|production_runtime|simulation_replicates',file))return('7.3;S2-S3.1')
 'engineering support; frozen-task source/RNG/error contracts'
}
rows<-unresolved<-list()
for(file in files){
 exprs<-parse(file,keep.source=TRUE); loc<-attr(exprs,'srcref');lines<-readLines(file,warn=FALSE)
 for(i in seq_along(exprs)){
  x<-exprs[[i]]
  if(!is.call(x)||!identical(x[[1L]],as.name('<-'))||!is.symbol(x[[2L]])||
     !is.call(x[[3L]])||!identical(x[[3L]][[1L]],as.name('function')))next
  name<-as.character(x[[2L]]);ln<-as.integer(loc[[i]][1L])
  preceding<-if(ln>1L)rev(lines[seq_len(ln-1L)])else character()
  nearest<-head(preceding,12L);comments<-nearest[grepl('^# (Purpose|Input|Output|Source)',nearest)]
  f<-get0(name,envir=.GlobalEnv,mode='function',inherits=TRUE)
  # Fresh AST closure avoids any later loader replacing an identically named function.
  f_ast<-eval(x[[3L]],envir=.GlobalEnv)
  calls<-codetools::findGlobals(f_ast,merge=FALSE)$functions
  missing<-calls[!vapply(calls,function(n)exists(n,envir=.GlobalEnv,mode='function',inherits=TRUE),logical(1))]
  if(length(missing))for(n in missing)unresolved[[length(unresolved)+1L]]<-data.frame(file=file,function_name=name,line=ln,call=n)
  rows[[length(rows)+1L]]<-data.frame(file=file,function_name=name,line=ln,
   inputs=paste(deparse(formals(f_ast),width.cutoff=500L),collapse=' '),
   manuscript=section(file),role=if(startsWith(name,'.'))'internal helper'else'engine or user API',
   review_basis='static method/interface audit plus scoped unit/compatibility checks',
   nearby_contract=paste(rev(comments),collapse=' | '))
 }
}
out<-'results/manuscript_code_audit/20261110_aim2_1110'
write.csv(do.call(rbind,rows),file.path(out,'function_inventory.csv'),row.names=FALSE)
write.csv(if(length(unresolved))do.call(rbind,unresolved)else data.frame(file=character(),function_name=character(),line=integer(),call=character()),file.path(out,'unresolved_calls.csv'),row.names=FALSE)
cat('Inventory:',length(files),'source files;',length(rows),'top-level functions;',length(unresolved),'static unresolved calls to inspect.\n')
.aim2_calibration_load(debug=TRUE)
.aim2_validation_load(debug=TRUE)
u<-read.csv(file.path(out,'unresolved_calls.csv'),stringsAsFactors=FALSE)
u$resolved_after_explicit_debug_load<-vapply(u$call,exists,logical(1),envir=.GlobalEnv,mode='function',inherits=TRUE)
stopifnot(all(u$resolved_after_explicit_debug_load))
u$reason<-'Explicit debug/fixture entry dependency; not a missing formal-engine function'
write.csv(u,file.path(out,'conditional_call_resolution.csv'),row.names=FALSE)
cat('PASS: all',nrow(u),'conditional debug calls resolve under their explicit loader; no patients or trials.\n')
