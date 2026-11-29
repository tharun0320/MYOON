// Separate SQL-role regression phase; never counted as JWT/HTTP acceptance.
import {spawnSync} from 'node:child_process';
import {randomBytes} from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import {docker,delay,root,evidence,secret,safe} from './orders-jwt-common.mjs';
const ev=path.join(evidence,'sql_regressions');fs.mkdirSync(ev,{recursive:true});
try{
 if(Object.keys(process.env).some(k=>/^(DOCKER|COMPOSE)_/.test(k))||docker(['context','inspect','desktop-linux','--format','{{.Endpoints.docker.Host}}'])!=='npipe:////./pipe/dockerDesktopLinuxEngine')throw Error('Not approved local Docker');
 const c=`myoon-jwt-regression-${Date.now()}`;if(docker(['ps','-a','--format','{{.Names}}']).split('\n').includes(c))throw Error('Name occupied');
 const pw=secret(randomBytes(32).toString('hex'));
 const id=docker(['run','-d','--pull=never','--name',c,'--network','none','--tmpfs','/var/lib/postgresql/data:rw,nosuid,nodev,size=2048m','-e','POSTGRES_PASSWORD','public.ecr.aws/supabase/postgres:17.11.0.006','postgres','-D','/etc/postgresql','-c','listen_addresses=','-c','unix_socket_directories=/var/run/postgresql'],{env:{...process.env,POSTGRES_PASSWORD:pw}});
 fs.writeFileSync(path.join(ev,'container.json'),JSON.stringify({name:c,id,network:'none',publishedPorts:0},null,2));
 for(let n=0;n<100;n++){if(docker(['logs',c]).includes('PostgreSQL init process complete'))break;await delay(300);if(n===99)throw Error('Startup timeout');}
 const inspect=JSON.parse(docker(['inspect',c]))[0];if(inspect.Id!==id||inspect.HostConfig.NetworkMode!=='none'||Object.keys(inspect.HostConfig.PortBindings||{}).length||inspect.Mounts.some(m=>m.Type!=='tmpfs'))throw Error('Isolation failed');
 const totals=[];
 function run(file,label=path.basename(file),transaction=false){
  const source=path.isAbsolute(file)?file:path.join(root,file);docker(['cp',source,`${c}:/tmp/${path.basename(file)}`]);
  const r=spawnSync('docker',['--context','desktop-linux','exec',c,'psql','-h','/var/run/postgresql','-U','postgres','-d','postgres','-v','ON_ERROR_STOP=1',...(transaction?['-1']:[]),'-f',`/tmp/${path.basename(file)}`],{encoding:'utf8',windowsHide:true,maxBuffer:20*1024*1024});
  const output=safe(r.stdout+'\n'+r.stderr);fs.writeFileSync(path.join(ev,`${label}.log`),output);
  const passed=(output.match(/NOTICE:\s+PASS:/g)||[]).length;totals.push({suite:label,passed,failed:r.status===0?0:1,exitCode:r.status});fs.writeFileSync(path.join(ev,'totals.json'),JSON.stringify(totals,null,2));
  if(r.status!==0)throw Error(`SQL regression stopped: ${label}`);console.log(`PASS ${label}: ${passed}`);
 }
 const runtime=JSON.parse(fs.readFileSync(path.join(evidence,'runtime.json'),'utf8'));for(const f of runtime.applied)run(f,`apply_${path.basename(f)}`,true);
 for(const name of ['order_cancellation','order_history','orders_foundation','cart','customer_addresses','checkout_quotes'])run(`supabase/tests/${name}_local_only.sql`,name);
 run('supabase/tests/orders_atomic_fixtures_local_only.sql','atomic_fixture');
 for(const name of ['orders_atomic','orders_atomic_edge','orders_atomic_tax'])run(`supabase/tests/${name}_local_only.sql`,name);
 // Preserve historical source tests. Known 020 contract updates mirror the prior
 // reviewed 7F compatibility adapter; generated copies are evidence, not proposals.
 for(const name of ['dispatch_foundation','seller_fulfillment','dispatch_fallback','handover_security']){
  let s=fs.readFileSync(path.join(root,`supabase/tests/${name}_local_only.sql`),'utf8');
  if(['dispatch_foundation','seller_fulfillment'].includes(name))s=s.replaceAll('40001','55000');
  if(name==='dispatch_fallback')s=s.replaceAll("v_outbox_rec.payload->>'destination_city' = 'Chennai'","not (v_outbox_rec.payload ? 'destination_city')").replaceAll("v_outbox_rec.payload->>'destination_postal_code' = '600017'","not (v_outbox_rec.payload ? 'destination_postal_code')");
  if(name==='handover_security')s=s.replaceAll("pg_temp.rejects('select public.rider_get_notifications(20)','42501')","(public.rider_get_notifications(20) ? 'notifications')").replaceAll("pg_temp.rejects('select public.rider_register_device_token(''synthetic-7d-token'',''android'')','42501')","(public.rider_register_device_token('synthetic-7d-token','android')->>'status'='REGISTERED')");
  fs.writeFileSync(path.join(ev,`${name}_local_only.sql`),s);
 }
 run(path.join(ev,'dispatch_foundation_local_only.sql'),'dispatch_foundation');run(path.join(ev,'seller_fulfillment_local_only.sql'),'seller_fulfillment');
 run('supabase/tests/rider_acceptance_fixtures_local_only.sql','rider_fixture');
 for(const name of ['rider_acceptance','rider_acceptance_edge','handover','handover_contract','handover_scheduler_guard','delivery_completion','delivery_completion_edge','delivery_completion_security','delivery_completion_contract','orders_hardening','orders_hardening_edge'])run(`supabase/tests/${name}_local_only.sql`,name);
 run(path.join(ev,'handover_security_local_only.sql'),'handover_security');
 docker(['cp',path.join(root,'supabase/tests/dispatch_fallback_fixtures_local_only.sql'),`${c}:/tmp/dispatch_fallback_fixtures_local_only.sql`]);
 docker(['cp',path.join(ev,'dispatch_fallback_local_only.sql'),`${c}:/tmp/dispatch_fallback_local_only.sql`]);
 const wrapper=path.join(ev,'fallback_wrapper.sql');fs.writeFileSync(wrapper,'\\set ON_ERROR_STOP on\nbegin;\n\\i /tmp/dispatch_fallback_local_only.sql\nrollback;\n');run(wrapper,'dispatch_fallback');
 console.log(`PASS SQL regressions: ${totals.reduce((n,x)=>n+x.passed,0)} assertions; retained ${c}`);
}catch(e){fs.writeFileSync(path.join(ev,'failure.txt'),safe(e.message));console.log(safe(e.message));process.exitCode=1;}
