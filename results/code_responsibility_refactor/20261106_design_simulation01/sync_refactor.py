"""Scoped GitHub transport; no R, build, install or simulation subprocesses."""
from pathlib import Path
import base64,concurrent.futures,datetime,hashlib,json,subprocess,sys
ROOT=Path(__file__).resolve().parents[3]
AUDIT=Path(__file__).resolve().parent
TRANSPORT=AUDIT/'sync_transport';TRANSPORT.mkdir(exist_ok=True)
API='repos/Kathryn20/TSAH-EC-code'
def api(endpoint,data=None):
 assert endpoint.startswith(API+'/')
 cmd=['gh','api',endpoint]
 if data is not None:cmd+=['--method','PATCH' if '/git/refs/' in endpoint else 'POST','--input','-']
 r=subprocess.run(cmd,input=None if data is None else json.dumps(data).encode(),stdout=subprocess.PIPE,stderr=subprocess.PIPE)
 if r.returncode:raise RuntimeError(r.stderr.decode(errors='replace'))
 return json.loads(r.stdout)
def blobsha(data):return hashlib.sha1(b'blob '+str(len(data)).encode()+b'\0'+data).hexdigest()
def save(name,value):(TRANSPORT/name).write_text(json.dumps(value,indent=2)+'\n')
def tree(sha):
 c=api(API+'/git/commits/'+sha);t=api(API+'/git/trees/'+c['tree']['sha']+'?recursive=1')
 assert not t.get('truncated');return c,{e['path']:e for e in t['tree'] if e['type']=='blob'}
def preflight():
 changes=json.loads((AUDIT/'working_changes.json').read_text())
 before=json.loads((AUDIT/'before_manifest.json').read_text())
 for p,v in before.items():
  b=(AUDIT/'source_before'/p).read_bytes();assert hashlib.sha256(b).hexdigest()==v['sha256'],p
 head=api(API+'/git/ref/heads/main')['object']['sha'];commit,remote=tree(head)
 writes=[r['path'] for r in changes if r['action']!='remove'];deletions=[]
 for row in changes:
  p=row['path']
  if p not in remote:continue
  old=blobsha((AUDIT/'source_before'/p).read_bytes()) if p in before else None
  reviewed=json.loads((AUDIT/'reviewed_remote_bases.json').read_text()) if (AUDIT/'reviewed_remote_bases.json').exists() else {}
  reviewed_old=reviewed.get(p,{}).get('git_blob_sha1')
  new=blobsha((ROOT/p).read_bytes()) if row['action']!='remove' else None
  assert remote[p]['sha'] in [old,new,reviewed_old],'Concurrent scoped file drift: '+p
  if row['action']=='remove':deletions.append(p)
 dependencies=[p.relative_to(ROOT).as_posix() for p in (ROOT/'R').rglob('*.R')]
 dependencies+=['scripts/package/run_simulation_aim2.R']
 dependency_additions=[]
 for p in dependencies:
  if p in writes:continue
  if p not in remote:
   writes.append(p);dependency_additions.append(p)
  else:assert remote[p]['sha']==blobsha((ROOT/p).read_bytes()),'Unpublished dependency drift: '+p
 audit_paths=[p.relative_to(ROOT).as_posix() for p in AUDIT.rglob('*') if p.is_file()
  and TRANSPORT not in p.parents and '__pycache__' not in p.parts and p.name!='github_sync_verification.json']
 writes=sorted(set(writes+audit_paths));rows=[]
 for p in writes:
  data=(ROOT/p).read_bytes();sha=blobsha(data)
  rows.append({'path':p,'bytes':len(data),'sha256':hashlib.sha256(data).hexdigest(),
   'git_blob_sha1':sha,'action':'unchanged' if p in remote and remote[p]['sha']==sha else 'write'})
 plan={'parent':head,'base_tree':commit['tree']['sha'],'files':rows,'deletions':deletions,
  'dependency_additions':dependency_additions,'dependencies_checked':len(dependencies)}
 save('sync_plan.json',plan);save('remote_before.json',remote)
 print(json.dumps({'parent':head,'files':len(rows),'writes':sum(r['action']=='write' for r in rows),
  'deletions':len(deletions),'dependencies_checked':len(dependencies),'dependency_additions':dependency_additions}),flush=True)
def publish():
 plan=json.loads((TRANSPORT/'sync_plan.json').read_text())
 assert not(TRANSPORT/'published_commit.json').exists(),'Already published; verify only.'
 assert api(API+'/git/ref/heads/main')['object']['sha']==plan['parent'],'Main changed; preflight again.'
 def put(row):
  data=(ROOT/row['path']).read_bytes();assert hashlib.sha256(data).hexdigest()==row['sha256']
  if row['action']=='unchanged':return None
  b=api(API+'/git/blobs',{'content':base64.b64encode(data).decode(),'encoding':'base64'})
  assert b['sha']==row['git_blob_sha1']
  return {'path':row['path'],'mode':'100644','type':'blob','sha':b['sha']}
 entries=[]
 with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
  for index,result in enumerate(pool.map(put,plan['files']),1):
   if result:entries.append(result)
   if index%50==0:print('Uploaded',index,'of',len(plan['files']),'scoped files',flush=True)
 entries += [{'path':p,'mode':'100644','type':'blob','sha':None} for p in plan['deletions']]
 tr=api(API+'/git/trees',{'base_tree':plan['base_tree'],'tree':entries})
 commit=api(API+'/git/commits',{'message':'Separate design rules from simulation adapters and simplify user entries [skip ci]',
  'tree':tr['sha'],'parents':[plan['parent']]})
 save('created_commit.json',commit)
 assert api(API+'/git/ref/heads/main')['object']['sha']==plan['parent'],'Concurrent update; main not changed.'
 ref=api(API+'/git/refs/heads/main',{'sha':commit['sha'],'force':False});assert ref['object']['sha']==commit['sha']
 save('published_commit.json',ref);print('Published '+commit['sha'],flush=True)
def verify():
 plan=json.loads((TRANSPORT/'sync_plan.json').read_text());before=json.loads((TRANSPORT/'remote_before.json').read_text())
 sha=json.loads((TRANSPORT/'published_commit.json').read_text())['object']['sha']
 assert api(API+'/git/ref/heads/main')['object']['sha']==sha
 commit,remote=tree(sha);assert [r['sha'] for r in commit['parents']]==[plan['parent']]
 for p in plan['deletions']:assert p not in remote,p
 def check(row):
  p=row['path'];assert remote[p]['sha']==row['git_blob_sha1']
  content=api(API+'/git/blobs/'+remote[p]['sha']);b=base64.b64decode(content['content'])
  assert len(b)==row['bytes'] and hashlib.sha256(b).hexdigest()==row['sha256'],p
  return {'path':p,'sha256':row['sha256'],'verified':True}
 rows=[]
 with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
  for index,row in enumerate(pool.map(check,plan['files']),1):
   rows.append(row)
   if index%50==0:print('Read-back verified',index,'of',len(plan['files']),'files',flush=True)
 scope={r['path'] for r in plan['files']}|set(plan['deletions'])
 for p,v in before.items():
  if p not in scope:assert p in remote and remote[p]['sha']==v['sha'],'Unrelated file changed: '+p
 assert set(remote)-set(before)<=scope
 actions=api(API+'/actions/runs?head_sha='+sha+'&per_page=100')
 report={'repository':'Kathryn20/TSAH-EC-code','branch':'main','commit':sha,'parent':plan['parent'],
  'verified_at_utc':datetime.datetime.now(datetime.timezone.utc).isoformat(),
  'files_verified':len(rows),'obsolete_paths_removed':len(plan['deletions']),
  'unrelated_remote_files_preserved':sum(p not in scope for p in before),
  'workflow_runs_for_commit':actions['total_count'],'files':rows}
 (AUDIT/'github_sync_verification.json').write_text(json.dumps(report,indent=2)+'\n')
 print(json.dumps({k:v for k,v in report.items() if k!='files'},indent=2),flush=True)
if __name__=='__main__':{'preflight':preflight,'publish':publish,'verify':verify}[sys.argv[1]]()
