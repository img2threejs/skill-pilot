import json, os, pathlib, subprocess, sys, tempfile
D=pathlib.Path(sys.argv[1]).resolve(); root=pathlib.Path(os.environ['TMPDIR'])
fail=[]
def check(ok, name):
 print(('PASS ' if ok else 'FAIL ')+name)
 if not ok: fail.append(name)
with tempfile.TemporaryDirectory(dir=root) as t:
 p=pathlib.Path(t)
 for name in ('home','codexhome','bin','audit','repo'): (p/name).mkdir()
 subprocess.run(['git','init','-q',str(p/'repo')],check=True)
 (p/'brief').write_text('test')
 for name,body in [('codex','printf "%s\\n" "$@" >> "$TRACE"\nif [ "$1" = mcp ]; then echo "[]"; else echo "model: gpt-6.1-terra" >&2; fi'),('herdr','echo herdr >> "$TRACE"; exit 1'),('pi','echo pi >> "$TRACE"; exit 1')]:
  f=p/'bin'/name; f.write_text('#!/bin/sh\n'+body+'\n'); f.chmod(0o755)
 f=p/'audit'/'log-run.sh'; f.write_text('#!/bin/sh\nexit 0\n'); f.chmod(0o755)
 env=os.environ.copy(); env.update(HOME=str(p/'home'),CODEX_HOME=str(p/'codexhome'),TMPDIR=str(p),DISPATCH_AUDIT_DIR=str(p/'audit'),TRACE=str(p/'trace'),PATH=str(p/'bin')+':'+os.environ['PATH'])
 common=['--round',str(p/'round'),'--agent','codex','--access','write','--via','exec','--cwd',str(p/'repo'),'--brief',str(p/'brief'),'--phase','test']
 for i,model in enumerate((None,'gpt-6.1-terra','','gpt-6.2-sol','gpt-6.2-astra','other')):
  (p/'trace').unlink(missing_ok=True)
  r=subprocess.run(['zsh',str(D),*common,'--label','run'+str(i),*([] if model is None else ['--model',model])],env=env,capture_output=True,text=True,timeout=30)
  trace=(p/'trace').read_text().splitlines() if (p/'trace').exists() else []
  if i<2: check('exec' in trace and '-m' in trace and trace[trace.index('-m')+1]=='gpt-6.1-terra',f'exec argv {model!r}: {trace!r}')
  else: check(r.returncode==2 and 'unsupported Codex model' in r.stderr and not trace,f'reject {model!r} before launch')
 src=D.read_text(); fn=src[src.index('codex_turn_model() {'):src.index('\nvalidate_resume_agent()',src.index('codex_turn_model() {'))]
 start=src.index('  jq -Rne --arg id "$session_id" --arg model "$requested_model"',src.index('validate_resume_agent()'))
 end=src.index(' || refuse_resume model_mismatch',start)
 predicate=src[start:end].replace('"$session_id"','"$1"').replace('"$requested_model"','gpt-6.1-terra').replace('"$rollout"','"$2"')
 sid='aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'; meta={'type':'session_meta','payload':{'id':sid}}; terra={'type':'turn_context','payload':{'model':'gpt-6.1-terra'}}; sol={'type':'turn_context','payload':{'model':'gpt-6.2-sol'}}
 cases={'valid':([meta,terra,terra],True),'mixed':([meta,sol,terra],False),'malformed':([meta,'broken sensitive content',terra],False),'nonobject':([meta,42,terra],False),'empty':([],False),'missing-model':([meta,{'type':'turn_context','payload':{}},terra],False)}
 for name,(events,expected) in cases.items():
  path=p/'rollout'; path.write_text('\n'.join(x if isinstance(x,str) else json.dumps(x) for x in events)+'\n' if events else '')
  script=fn+'\nlive_model=$(codex_turn_model "$1" < "$2")\n[[ $live_model == gpt-6.1-terra ]] || exit 10\n'+predicate+'\n'
  r=subprocess.run(['zsh','-c',script,'replay',sid,str(path)],env=env,capture_output=True,text=True)
  check((r.returncode==0)==expected and 'broken sensitive content' not in r.stderr,'rollout '+name)
 runs=p/'round'/'runs'; runs.mkdir(parents=True,exist_ok=True)
 (runs/'historic.kv').write_text('model=gpt-6.2-sol\noutcome=done\nherdr_tab=old\nherdr_closed=1\n')
 (p/'trace').unlink(missing_ok=True)
 r=subprocess.run(['zsh',str(D),'--round',str(p/'round'),'--close','historic'],env=env,capture_output=True,text=True,timeout=20)
 check(r.returncode==0 and not (p/'trace').exists(),'historical close nonlaunch')
 (runs/'old.kv').write_text('launcher=herdr\naccess=write\nagent=codex\noutcome=done\nmodel=gpt-6.2-sol\nmodel=gpt-6.1-terra\nnote=ok\n')
 r=subprocess.run(['zsh',str(D),'--round',str(p/'round'),'--label','resumed','--agent','codex','--model','gpt-6.1-terra','--access','write','--via','herdr','--il',str(p/'repo'),'--cwd',str(p/'repo'),'--brief',str(p/'brief'),'--phase','test','--resume','old'],env=env,capture_output=True,text=True,timeout=20)
 check('RESUME_REFUSED:model_mismatch' in r.stdout+r.stderr,'overwritten historical record')
if fail: sys.exit(1)
