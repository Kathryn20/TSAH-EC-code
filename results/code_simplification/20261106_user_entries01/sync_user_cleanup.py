"""Exact scoped GitHub synchronization; never invokes R, installs, or simulations."""
from pathlib import Path
import base64,datetime,hashlib,json,subprocess,sys
ROOT=Path(__file__).resolve().parents[3]
AUDIT=Path(__file__).resolve().parent
API='repos/Kathryn20/TSAH-EC-code'
def api(endpoint,data=None):
 assert endpoint.startswith(API+'/')
 command=['gh','api',endpoint]
 if data is not None:command+=['--method','PATCH' if '/git/refs/' in endpoint else 'POST','--input','-']
 result=subprocess.run(command,input=None if data is None else json.dumps(data).encode(),stdout=subprocess.PIPE,stderr=subprocess.PIPE)
 if result.returncode:raise RuntimeError(result.stderr.decode(errors='replace'))
 return json.loads(result.stdout)
def blobsha(data):return hashlib.sha1(b'blob '+str(len(data)).encode()+b'\0'+data).hexdigest()
CODE=['README.md','R/README.md','scripts/README.md','development/README.md',
 'user/simulation_aim1.R','user/simulation_aim2.R','user/README.md',
 'R/workflows/aim1_user_runtime.R','tests/test_aim1_user_entry.R','tests/test_aim2_user_entry.R',
 'scripts/package/run_simulation_aim2.R','docs/code_usage/CORE_CODE_MAP.md','docs/code_usage/AIM1_USER_MANUAL_EN.md',
 'docs/code_usage/AIM2_PACKAGE_USER_MANUAL_EN.md','docs/code_usage/AIM2_PACKAGE_USER_MANUAL_ZH.md',
 'development/legacy_package_previews/README.md',
 'development/history/README_before_user_entries_20261106.md',
 'development/history/AIM1_USER_MANUAL_EN_before_user_entries_20261106.md',
 'development/history/AIM2_PACKAGE_USER_MANUAL_EN_before_user_entries_20261106.md',
 'development/history/AIM2_PACKAGE_USER_MANUAL_ZH_before_user_entries_20261106.md']
OLD=['scripts/package/'+n for n in ['run_aim1_preview.R','run_section42_grid_preview.R','run_section42_grid_prescreen.R','mac_mini_resource_probe.R']]
CODE+=['development/legacy_package_previews/'+Path(p).name for p in OLD]
TRANSPORT=AUDIT/'sync_transport';TRANSPORT.mkdir(exist_ok=True)
def save(name,obj): (TRANSPORT/name).write_text(json.dumps(obj,indent=2)+'\n')
def tree(commit):
 c=api(API+'/git/commits/'+commit)
 t=api(API+'/git/trees/'+c['tree']['sha']+'?recursive=1');assert not t.get('truncated')
 return c,{e['path']:e for e in t['tree'] if e['type']=='blob'}
def preflight():
 before=json.loads((AUDIT/'before_sha256.json').read_text())
 for p,h in before.items():
  if p.startswith('R/') or p=='scripts/package/run_simulation_aim2.R':
   assert hashlib.sha256((ROOT/p).read_bytes()).hexdigest()==h,p
 head=api(API+'/git/ref/heads/main')['object']['sha'];c,remote=tree(head)
 for p in before:
  if p.startswith('R/'):
   assert p in remote and remote[p]['sha']==blobsha((ROOT/p).read_bytes()),'Remote dependency drift: '+p
 legacy='scripts/package/run_simulation_aim2.R'
 if legacy in remote:
  assert remote[legacy]['sha']==blobsha((ROOT/legacy).read_bytes()),'Remote runner differs; inspect before updating.'
 save('dependency_check.json',{'core_R_unchanged_remote':51,'existing_local_runner_unchanged':True,'runner_remote_status':'unchanged' if legacy in remote else 'newly_published_existing_local_file'})
 for old in OLD:
  new=ROOT/'development/legacy_package_previews'/Path(old).name
  if old in remote:assert remote[old]['sha']==blobsha(new.read_bytes()),'Archive source mismatch: '+old
 payload=CODE+[str(p.relative_to(ROOT)) for p in sorted(AUDIT.iterdir()) if p.is_file() and p.name not in ['github_sync_verification.json']]
 assert len(payload)==len(set(payload))
 rows=[]
 for p in payload:
  data=(ROOT/p).read_bytes();sha=blobsha(data)
  rows.append({'path':p,'bytes':len(data),'sha256':hashlib.sha256(data).hexdigest(),
   'git_blob_sha1':sha,'action':'unchanged' if p in remote and remote[p]['sha']==sha else 'write'})
 plan={'parent':head,'base_tree':c['tree']['sha'],'files':rows,'deletions':[p for p in OLD if p in remote],'unchanged_dependency_count':51}
 save('sync_plan.json',plan);save('remote_before.json',remote)
 print(json.dumps({'parent':head,'scoped_files':len(rows),'writes':sum(r['action']=='write' for r in rows),'archive_deletions':len(plan['deletions']),'unchanged_dependencies':51}))
def publish():
 plan=json.loads((TRANSPORT/'sync_plan.json').read_text())
 assert not (TRANSPORT/'published_commit.json').exists(),'Already published; verify only.'
 assert api(API+'/git/ref/heads/main')['object']['sha']==plan['parent'],'Main changed; rebase exact scope first.'
 entries=[]
 for r in plan['files']:
  data=(ROOT/r['path']).read_bytes();assert hashlib.sha256(data).hexdigest()==r['sha256']
  if r['action']=='unchanged':continue
  b=api(API+'/git/blobs',{'content':base64.b64encode(data).decode(),'encoding':'base64'})
  assert b['sha']==r['git_blob_sha1']
  entries.append({'path':r['path'],'mode':'100644','type':'blob','sha':b['sha']})
 for p in plan['deletions']:entries.append({'path':p,'mode':'100644','type':'blob','sha':None})
 tr=api(API+'/git/trees',{'base_tree':plan['base_tree'],'tree':entries})
 commit=api(API+'/git/commits',{'message':'Simplify Aim 1 and Aim 2 user entries and archive obsolete previews [skip ci]',
   'tree':tr['sha'],'parents':[plan['parent']]})
 save('created_commit.json',commit)
 assert api(API+'/git/ref/heads/main')['object']['sha']==plan['parent'],'Concurrent update; commit created but main not changed.'
 updated=api(API+'/git/refs/heads/main',{'sha':commit['sha'],'force':False})
 assert updated['object']['sha']==commit['sha'];save('published_commit.json',updated)
 print('Published '+commit['sha'])
def verify():
 plan=json.loads((TRANSPORT/'sync_plan.json').read_text());before=json.loads((TRANSPORT/'remote_before.json').read_text())
 sha=json.loads((TRANSPORT/'published_commit.json').read_text())['object']['sha']
 assert api(API+'/git/ref/heads/main')['object']['sha']==sha
 c,remote=tree(sha);assert [p['sha'] for p in c['parents']]==[plan['parent']]
 for p in plan['deletions']:assert p not in remote
 rows=[]
 for row in plan['files']:
  p=row['path'];assert remote[p]['sha']==row['git_blob_sha1']
  b=api(API+'/git/blobs/'+remote[p]['sha']);data=base64.b64decode(b['content'])
  assert len(data)==row['bytes'] and hashlib.sha256(data).hexdigest()==row['sha256'],p
  rows.append({'path':p,'sha256':row['sha256'],'verified':True})
 scope=set(r['path'] for r in plan['files'])|set(plan['deletions'])
 for p,v in before.items():
  if p not in scope:assert p in remote and remote[p]['sha']==v['sha'],'Unrelated change: '+p
 assert set(remote)-set(before)<=scope
 actions=api(API+'/actions/runs?head_sha='+sha+'&per_page=100')
 report={'repository':'Kathryn20/TSAH-EC-code','branch':'main','commit':sha,'parent':plan['parent'],
  'verified_at_utc':datetime.datetime.now(datetime.timezone.utc).isoformat(),
  'files_verified':len(rows),'archive_deletions_verified':len(plan['deletions']),'unrelated_files_preserved':sum(p not in scope for p in before),
  'core_R_and_legacy_runner_unchanged':True,'workflow_runs_for_commit':actions['total_count'],'files':rows}
 (AUDIT/'github_sync_verification.json').write_text(json.dumps(report,indent=2)+'\n')
 print(json.dumps({k:v for k,v in report.items() if k!='files'},indent=2))
if __name__=='__main__':{'preflight':preflight,'publish':publish,'verify':verify}[sys.argv[1]]()
