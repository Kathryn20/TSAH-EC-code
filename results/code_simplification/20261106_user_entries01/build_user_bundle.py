from pathlib import Path
import hashlib,json,zipfile
root=Path(__file__).resolve().parents[3]
audit=Path(__file__).resolve().parent
runtime=['R/load_aim1.R','R/load_design.R','R/source_manifest.R',
 'R/common/prototype_core.R','R/design/aim1_methods.R','R/design/design_recruitment.R',
 'R/design/design_reference.R','R/design/design_stage1.R','R/design/design_target_size.R',
 'R/design/matching_selector.R','R/design/planning_helpers.R','R/design/prototype_analysis.R',
 'R/design/prototype_ec.R','R/design/prototype_source.R','R/design/target_size_planning.R',
 'R/simulation/aim1_plan.R','R/simulation/aim1_records.R','R/simulation/aim1_replicate.R',
 'R/simulation/prototype_data.R','R/simulation/simulation_audit.R',
 'R/workflows/aim1_user_runtime.R','user/simulation_aim1.R','user/simulation_aim2.R',
 'scripts/package/run_simulation_aim2.R']
docs=['user/README.md','docs/code_usage/AIM1_USER_MANUAL_EN.md',
 'docs/code_usage/AIM2_PACKAGE_USER_MANUAL_EN.md','docs/code_usage/CORE_CODE_MAP.md']
payload={p:(root/p).read_bytes() for p in runtime+docs}
pkg=root/'results/package_smoke/20261103_local01/dist/tsahec_0.1.0.tar.gz'
expected='366e3f8179b4a3ad414222232913662219dbef22b56fc11adad342f5681e3d95'
assert hashlib.sha256(pkg.read_bytes()).hexdigest()==expected
payload['install/tsahec_0.1.0.tar.gz']=pkg.read_bytes()
payload['install/README.md']=b'''# Existing package archive\n\nThis is the unchanged tsahec 0.1.0 source archive used by the accepted Aim 2\nruntime. It was not rebuilt for this delivery. Install it only into the intended\nlibrary; do not replace a package used by an active server job.\n\nAim 1 loads the maintained R source tree in this distribution. Its new interfaces\nare not added to tsahec 0.1.0 by installing this old archive.\n'''
payload['README.md']='''# TSAH-EC user files\n\nStart with [user/README.md](user/README.md). Use exactly one entry for the intended\naim, then configure, prepare and run explicitly.\n\n- Aim 1: `user/simulation_aim1.R` loads the maintained fixed-input source engine.\n- Aim 2: `user/simulation_aim2.R` delegates to the unchanged installed-package runner.\n- `install/tsahec_0.1.0.tar.gz` is the unchanged existing package, not a new build.\n- The two manuals are in `docs/code_usage/`.\n\nPreserve the directory structure on a local computer or server. Tests, historical\naudits, numerical pilots and old preview scripts are excluded. New tasks require\nnew output directories and checked random streams. Existing frozen plans and\nserver deployments are not updated by extracting this distribution.\n\nThese entries default to debug/preview. Aim 1 supplied M is not formally qualified,\nand its full Table3--7 exporters, shift profile and validated M handoff remain\nseparate tasks. No simulation was run to build this ZIP.\n'''.encode()
manifest={p:{'bytes':len(v),'sha256':hashlib.sha256(v).hexdigest()} for p,v in sorted(payload.items())}
payload['MANIFEST.json']=(json.dumps(manifest,indent=2)+'\n').encode()
payload['SHA256SUMS']=''.join(f'{hashlib.sha256(v).hexdigest()}  {p}\n' for p,v in sorted(payload.items())).encode()
path=audit/'TSAH-EC-user_20261106.zip'
with zipfile.ZipFile(path,'w',compression=zipfile.ZIP_DEFLATED,compresslevel=9) as z:
 for p,v in sorted(payload.items()):
  info=zipfile.ZipInfo('TSAH-EC-user/'+p,date_time=(2026,11,6,0,0,0))
  info.compress_type=zipfile.ZIP_DEFLATED;info.external_attr=0o100644<<16
  z.writestr(info,v)
with zipfile.ZipFile(path) as z:
 for p,v in payload.items(): assert z.read('TSAH-EC-user/'+p)==v
 assert not any('/development/' in p or '/tests/' in p or '/results/' in p for p in z.namelist())
summary={'archive':str(path.relative_to(root)),'sha256':hashlib.sha256(path.read_bytes()).hexdigest(),
 'bytes':path.stat().st_size,'files':len(payload),'R_files':len(runtime),
 'package_rebuilt':False,'package_sha256':expected,'source_files':runtime,'document_files':docs}
(audit/'delivery_manifest.json').write_text(json.dumps(summary,indent=2)+'\n')
(audit/(path.name+'.sha256')).write_text(summary['sha256']+'  '+path.name+'\n')
print(json.dumps({k:v for k,v in summary.items() if not isinstance(v,list)},indent=2))
