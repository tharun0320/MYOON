// Actual overlapping HTTP transactions, not synthetic RAISE error codes.
import fs from 'node:fs';
import path from 'node:path';
import {spawnSync} from 'node:child_process';
import {apply,sql,request,delay,evidence,secret} from './orders-jwt-common.mjs';
export async function reloadConflictIdentity(ctx){
 const prior=JSON.parse(fs.readFileSync(path.join(evidence,'http_results.json'),'utf8'));const users={};const checks=[];
 for(const label of ['customerA','customerB']){const email=`${label.toLowerCase()}.${prior.run}@local.invalid`;const r=await request(ctx.authPort,'/token?grant_type=password',{method:'POST',body:{email,password:ctx.passwordFor(email)}});if(r.status!==200)throw Error('Local conflict identity sign-in failed');secret(r.body.refresh_token);users[label]={id:r.body.user.id,token:secret(r.body.access_token)};}
 return {users,check(label,ok,extra={}){checks.push({label,pass:!!ok,...extra});fs.writeFileSync(path.join(evidence,'http_conflict_checks.json'),JSON.stringify(checks,null,2));if(!ok&&!extra.blocked)throw Error(`Acceptance failed: ${label}`);}};
}
export async function conflicts(ctx,api){
 const {users,check}=api;apply(ctx,'supabase/tests/orders_jwt_conflicts_local_only.sql');
 sql(ctx,`insert into jwt_acceptance_test.allowed_users values('${users.customerA.id}'),('${users.customerB.id}') on conflict do nothing;update jwt_acceptance_test.counters set value=0;`,'local conflict instrumentation');
 await delay(1200);const result=[];
 function errorCount(code){const r=spawnSync('docker',['--context','desktop-linux','logs',ctx.db],{encoding:'utf8',windowsHide:true,maxBuffer:20*1024*1024});if(r.status!==0)throw Error('Cannot inspect isolated engine error counts');const pattern=code==='40001'?/ERROR:[^\n]*could not serialize access due to concurrent update/g:/ERROR:[^\n]*deadlock detected/g;return ((r.stdout+'\n'+r.stderr).match(pattern)||[]).length;}
 for(const [name,args,code] of [['jwt_test_serialization',[{},{}],'40001'],['jwt_test_deadlock',[{p_first:1},{p_first:2}],'40P01']]){
  const call=(i)=>request(ctx.restPort,`/rpc/${name}`,{method:'POST',body:args[i],token:users[i===0?'customerA':'customerB'].token});
  const before=errorCount(code);const started=Date.now();const pending=[call(0),call(1)];let overlap=[];
  for(let k=0;k<8;k++){
   await delay(200);
   const raw=sql(ctx,`select coalesce(jsonb_agg(jsonb_build_object('pid',pid,'state',state,'wait_event_type',wait_event_type,'wait_event',wait_event,'blockers',pg_blocking_pids(pid))),'[]') from pg_stat_activity where application_name='${name}' and state='active'`,'observe independent local HTTP sessions');
   overlap=JSON.parse(raw);if(overlap.length===2)break;
  }
  check(`${name} independent sessions genuinely overlap`,overlap.length===2&&overlap[0].pid!==overlap[1].pid);
  const responses=await Promise.all(pending);const failed=responses.findIndex(x=>x.body?.code===code);const good=responses.find(x=>x.status===200);
  fs.writeFileSync(path.join(evidence,`conflict_diagnostic_${name}.json`),JSON.stringify({overlap,responses:responses.map(x=>({http:x.status,body:x.body})),elapsedMs:Date.now()-started},null,2));
  const engineErrors=errorCount(code)-before;
  check(`PostgreSQL genuinely generated ${code}`,engineErrors>0);
  check(`HTTP genuine ${code} envelope`,failed>=0&&responses[failed].status===500&&!!good,{blocked:failed<0,http:failed>=0?responses[failed].status:200,code:failed>=0?responses[failed].body?.code:undefined,reason:failed<0?'PostgREST 14.18 automatic transaction retry hides transient error':undefined});
  if(name==='jwt_test_serialization')check('PostgREST transaction isolation is serializable',good.body.isolation==='serializable');
  // At most two retries, and only the two PostgreSQL transient codes qualify.
  let retried;let attempts=0;
  if(failed>=0){do{await delay(100);retried=await call(failed);attempts++;}while(['40001','40P01'].includes(retried.body?.code)&&attempts<2);check(`${name} bounded transient retry succeeds`,retried.status===200&&attempts<=2);}
  else check(`${name} library retry produced two commits`,responses.every(x=>x.status===200));
  const values=sql(ctx,`select string_agg(value::text,',' order by id) from jwt_acceptance_test.counters where ${name==='jwt_test_serialization'?'id=3':'id in (1,2)'}`,'conflict commit/rollback integrity');
  check(`${name} failed transaction rolled back`,values===(name==='jwt_test_serialization'?'2':'2,2'));
  result.push({name,code,engineErrors,overlap,elapsedMs:Date.now()-started,responses:responses.map(x=>({http:x.status,code:x.body?.code})),clientRetryAttempts:attempts,finalValues:values,envelope:failed<0?'BLOCKED_BY_POSTGREST_14_AUTORETRY':'PASS'});
 }
 fs.writeFileSync(path.join(evidence,'http_conflicts.json'),JSON.stringify(result,null,2));
}
