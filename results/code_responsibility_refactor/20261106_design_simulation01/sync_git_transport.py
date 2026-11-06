"""One Git transfer plus independent bulk readback; no R/build/simulation calls."""
from pathlib import Path
import datetime,hashlib,json,os,subprocess,sys,tempfile
ROOT=Path(__file__).resolve().parents[3];AUDIT=Path(__file__).resolve().parent
TRANSPORT=AUDIT/'sync_transport';TRANSPORT.mkdir(exist_ok=True)
URL='https://github.com/Kathryn20/TSAH-EC-code.git'
ENV=dict(os.environ,GIT_TERMINAL_PROMPT='0')
def run(cmd,data=None,cwd=None):
 r=subprocess.run(cmd,input=data,stdout=subprocess.PIPE,stderr=subprocess.PIPE,cwd=cwd,env=ENV)
 if r.returncode:raise RuntimeError(r.stderr.decode(errors='replace'))
 return r.stdout
def git(repo,*args,data=None):
 return run(['git','-C',str(repo),'-c','credential.helper=','-c','credential.helper=!gh auth git-credential',*args],data)
def save(name,value):(TRANSPORT/name).write_text(json.dumps(value,indent=2)+'\n')
def blobsha(data):return hashlib.sha1(b'blob '+str(len(data)).encode()+b'\0'+data).hexdigest()
def init_bare(label):
 path=Path(tempfile.mkdtemp(prefix='tsahec-'+label+'-',dir='/private/tmp'))/'repo.git'
 run(['git','init','--bare',str(path)])
 git(path,'remote','add','origin',URL)
 git(path,'config','remote.origin.promisor','true')
 git(path,'config','remote.origin.partialclonefilter','blob:none')
 git(path,'fetch','--no-tags','--depth=1','--filter=blob:none','origin','main:refs/remotes/origin/main')
 return path
def inventory(repo,ref):
 result={}
 for row in git(repo,'ls-tree','-r','-z',ref).split(b'\0'):
  if not row:continue
  meta,path=row.split(b'\t',1);mode,kind,sha=meta.decode().split()
  result[path.decode()]={'mode':mode,'type':kind,'sha':sha}
 return result
def current_payload():
 changes=json.loads((AUDIT/'working_changes.json').read_text())
 paths=[r['path'] for r in changes if r['action']!='remove']
 paths += [p.relative_to(ROOT).as_posix() for p in AUDIT.rglob('*') if p.is_file()
  and TRANSPORT not in p.parents and '__pycache__' not in p.parts and p.name!='github_sync_verification.json']
 return sorted(set(paths)),[r['path'] for r in changes if r['action']=='remove']
def write_tree(repo,files):
 root={}
 for path,value in files.items():
  node=root
  bits=path.split('/')
  for bit in bits[:-1]:node=node.setdefault(bit,{})
  assert bits[-1] not in node
  node[bits[-1]]=('file',value)
 def visit(node):
  rows=[]
  for name,value in node.items():
   if isinstance(value,dict):mode,kind,sha='040000','tree',visit(value)
   else:mode,kind,sha=value[1]['mode'],value[1]['type'],value[1]['sha']
   rows.append((f'{mode} {kind} {sha}\t'.encode()+name.encode()+b'\0'))
  return git(repo,'mktree','-z','--missing',data=b''.join(rows)).decode().strip()
 return visit(root)
def publish():
 assert not(TRANSPORT/'git_published_commit.json').exists(),'Already published; verify only.'
 repo=init_bare('publish');head=git(repo,'rev-parse','refs/remotes/origin/main').decode().strip()
 remote=inventory(repo,head);before=json.loads((AUDIT/'before_manifest.json').read_text())
 reviewed=json.loads((AUDIT/'reviewed_remote_bases.json').read_text())
 paths,removed=current_payload();rows=[]
 for path in paths:
  data=(ROOT/path).read_bytes();sha=blobsha(data)
  if path in remote and not path.startswith(AUDIT.relative_to(ROOT).as_posix()+'/'):
   old=blobsha((AUDIT/'source_before'/path).read_bytes()) if path in before else None
   assert remote[path]['sha'] in [old,sha,reviewed.get(path,{}).get('git_blob_sha1')],'Concurrent scoped drift: '+path
  rows.append({'path':path,'bytes':len(data),'sha256':hashlib.sha256(data).hexdigest(),'git_blob_sha1':sha})
 for path in removed:
  if path in remote:assert remote[path]['sha']==blobsha((AUDIT/'source_before'/path).read_bytes()),path
 changed_paths={r['path'] for r in rows}|set(removed)
 deps=[p.relative_to(ROOT).as_posix() for p in (ROOT/'R').rglob('*.R')]+['scripts/package/run_simulation_aim2.R']
 for path in deps:
  if path not in changed_paths:assert path in remote and remote[path]['sha']==blobsha((ROOT/path).read_bytes()),path
 updated=dict(remote)
 for index,row in enumerate(rows,1):
  sha=git(repo,'hash-object','-w','--stdin',data=(ROOT/row['path']).read_bytes()).decode().strip()
  assert sha==row['git_blob_sha1'];updated[row['path']]={'mode':'100644','type':'blob','sha':sha}
 for path in removed:updated.pop(path,None)
 tree=write_tree(repo,updated)
 identity=git(repo,'show','-s','--format=%an%n%ae',head).decode().splitlines()
 git(repo,'config','user.name',identity[0]);git(repo,'config','user.email',identity[1])
 message='Separate design rules from simulation adapters and simplify user entries [skip ci]'
 commit=git(repo,'commit-tree',tree,'-p',head,'-m',message).decode().strip()
 plan={'parent':head,'commit':commit,'files':rows,'deletions':removed,'remote_before':remote,'repository':str(repo)}
 save('git_sync_plan.json',plan)
 latest=git(repo,'ls-remote','origin','refs/heads/main').decode().split()[0]
 assert latest==head,'Concurrent main update; non-force push withheld.'
 git(repo,'push','origin',commit+':refs/heads/main')
 actual=git(repo,'ls-remote','origin','refs/heads/main').decode().split()[0];assert actual==commit
 save('git_published_commit.json',{'sha':commit,'parent':head,'files':len(rows),'deletions':len(removed),'transport':'single native non-force Git push'})
 print(json.dumps({'commit':commit,'parent':head,'files':len(rows),'deletions':len(removed),'transport':'single Git push'},indent=2),flush=True)
def verify():
 plan=json.loads((TRANSPORT/'git_sync_plan.json').read_text());sha=plan['commit']
 repo=init_bare('verify');actual=git(repo,'rev-parse','refs/remotes/origin/main').decode().strip();assert actual==sha
 remote=inventory(repo,sha);expected=plan['remote_before'];scope={r['path'] for r in plan['files']}|set(plan['deletions'])
 for path in plan['deletions']:assert path not in remote,path
 for path,row in expected.items():
  if path not in scope:assert remote.get(path)==row,path
 assert set(remote)-set(expected)<=scope
 for row in plan['files']:assert remote[row['path']]['sha']==row['git_blob_sha1'],row['path']
 # Use the promisor-remote noop negotiation for explicit blob OIDs.
 # Bulk fetch all wanted blobs once into the fresh verifier, never from the local
 # publisher object database. The promisor protocol supports multiple OIDs/stdin.
 wanted=sorted({r['git_blob_sha1'] for r in plan['files']})
 git(repo,'-c','fetch.negotiationAlgorithm=noop','fetch','origin','--no-tags','--no-write-fetch-head','--recurse-submodules=no',
  '--filter=blob:none','--stdin',data=''.join(x+'\n' for x in wanted).encode())
 stream=git(repo,'cat-file','--batch',data=''.join(x+'\n' for x in wanted).encode())
 data_by_sha={};offset=0
 for sha1 in wanted:
  end=stream.index(b'\n',offset);header=stream[offset:end].decode().split();offset=end+1
  assert header[0]==sha1 and header[1]=='blob',header
  size=int(header[2]);data=stream[offset:offset+size];offset+=size
  assert stream[offset:offset+1]==b'\n';offset+=1;assert blobsha(data)==sha1
  data_by_sha[sha1]=data
 rows=[]
 for row in plan['files']:
  b=data_by_sha[row['git_blob_sha1']]
  assert len(b)==row['bytes'] and hashlib.sha256(b).hexdigest()==row['sha256'],row['path']
  rows.append({'path':row['path'],'sha256':row['sha256'],'verified':True})
 report={'repository':'Kathryn20/TSAH-EC-code','branch':'main','commit':plan['commit'],'parent':plan['parent'],
  'verified_at_utc':datetime.datetime.now(datetime.timezone.utc).isoformat(),'files_verified':len(rows),
  'obsolete_paths_removed':len(plan['deletions']),'unrelated_remote_files_preserved':sum(p not in scope for p in expected),
  'transport':'single non-force Git push; independent fresh-repository bulk blob readback',
  'unique_remote_blobs_read_back':len(wanted),'files':rows}
 (AUDIT/'github_sync_verification.json').write_text(json.dumps(report,indent=2)+'\n')
 print(json.dumps({k:v for k,v in report.items() if k!='files'},indent=2),flush=True)
if __name__=='__main__':{'publish':publish,'verify':verify}[sys.argv[1]]()
