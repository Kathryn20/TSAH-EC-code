root <- 'results/aim1_current_debug/20261118_pair02'
files <- list.files(root,pattern='^result[.]rds$',recursive=TRUE,full.names=TRUE)
rows<-lapply(files,function(f){
 a<-readRDS(f); an<-a$analysis; d<-a$outcomes$trial
 nE<-sum(d$arm=='E');nCC<-sum(d$arm=='CC'); muE<-mean(d$Y[d$arm=='E']);muCC<-mean(d$Y[d$arm=='CC'])
 ess<-NA_real_;tau<-muE-muCC
 if(an$analysis_branch=='hybrid'){
  w<-an$weights$weight; ids<-an$weights$id; y<-a$outcomes$historical$Y[match(ids,a$outcomes$historical$id)]
  stopifnot(!anyNA(y),length(w)==length(ids),all(w>0));ess<-sum(w)^2/sum(w^2)
  omega<-min(ess/(nCC+ess),.9);tau<-muE-((1-omega)*muCC+omega*sum(w*y)/sum(w))
 }
 b<-an$bootstrap; v<-b[b$branch==an$analysis_branch & b$valid,,drop=FALSE]; stopifnot(nrow(v)==1000L)
 se<-sd(v$estimate);lo<-tau-qnorm(.975)*se;hi<-tau+qnorm(.975)*se;p<-pnorm(tau/se,lower.tail=FALSE)
 dif<-max(abs(c(tau-an$estimate,se-an$se,lo-an$ci_lower,hi-an$ci_upper,p-an$p_one_sided,if(is.finite(ess))ess-an$ess_final else 0)))
 stopifnot(dif<1e-10,an$phi2==as.integer(tau/se>qnorm(.95)),nE==155L)
 ind<-an$bootstrap_indices[[an$analysis_branch]];stopifnot(length(ind)==1000L)
 dup<-vapply(ind,function(z){stopifnot(length(z$E)==nE,length(z$CC)==nCC,all(z$E>=1L & z$E<=nE),all(z$CC>=1L & z$CC<=nCC)); if(an$analysis_branch=='hybrid')stopifnot(length(z$EC)==length(an$locked_ids),all(z$EC>=1L & z$EC<=length(an$locked_ids)));anyDuplicated(z$E)>0L},logical(1));stopifnot(all(dup))
 data.frame(scenario=if(grepl('__H0__',f))'H0' else 'H1',method=basename(dirname(f)),n_E=nE,n_CC=nCC,n_locked_EC=length(an$locked_ids),branch=an$analysis_branch,valid_bootstrap=1000L,recomputed_ATE=tau,recomputed_SE=se,recomputed_ESS=ess,recomputed_CI_lower=lo,recomputed_CI_upper=hi,recomputed_p_one_sided=p,recomputed_phi2=an$phi2,max_abs_difference=dif,stringsAsFactors=FALSE)
})
z<-do.call(rbind,rows);write.csv(z,file.path(root,'independent_recomputation.csv'),row.names=FALSE)
for(sc in c('H0','H1')){
 dir<-file.path(root,paste0('moderate__',sc,'__00001'));m<-read.csv(file.path(dir,'artifact_manifest.csv'),stringsAsFactors=FALSE);p<-file.path(dir,m$file);stopifnot(all(file.exists(p)),identical(unname(tools::md5sum(p)),m$md5));
 actual<-list.files(dir,recursive=TRUE,all.files=FALSE);actual<-setdiff(actual,'artifact_manifest.csv');stopifnot(setequal(actual,m$file))
 fs<-files[grepl(paste0('__',sc,'__'),files)];paired<-do.call(rbind,lapply(fs,function(f)readRDS(f)$outcomes$pairing));v<-split(paired,paired$outcome_key);stopifnot(all(vapply(v,function(g)length(unique(g$Y))==1L && length(unique(g$uniform))==1L && length(unique(g$response_probability))==1L,logical(1))))
 cat('PASS',sc,':',nrow(m),'manifest files,',length(v),'ID-arm/history keys agree\n')
}
checks<-read.csv(file.path(root,'invariant_checks.csv'));stopifnot(all(checks$passed));cat('PASS invariant checks:',nrow(checks),'\n')
print(z[c('scenario','method','n_CC','n_locked_EC','recomputed_ATE','recomputed_SE','recomputed_ESS','max_abs_difference')],row.names=FALSE)
cat('Saved:',file.path(root,'independent_recomputation.csv'),'\n')
