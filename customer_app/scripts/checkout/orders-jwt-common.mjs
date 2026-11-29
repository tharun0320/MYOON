// LOCAL TEST TOOLING ONLY. No hosted endpoints or production credentials.
import {spawnSync,spawn} from 'node:child_process';
import {randomBytes,createHmac} from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import http from 'node:http';
export const root=path.resolve(import.meta.dirname,'../..');
export const evidence=path.join(root,'artifacts/orders_jwt_acceptance');
fs.mkdirSync(evidence,{recursive:true});
export const secrets=new Set();
let transportContext=null;
export function secret(s){if(s)secrets.add(s);return s;}
export function safe(s){s=String(s);for(const x of secrets) s=s.split(x).join('[REDACTED]');return s.replace(/eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+/g,'[JWT REDACTED]').replace(/postgres(?:ql)?:\/\/[^\s]+/g,'[LOCAL DSN REDACTED]');}
export function docker(args,opts={}){
 const r=spawnSync('docker',['--context','desktop-linux',...args],{encoding:'utf8',maxBuffer:10*1024*1024,windowsHide:true,...opts});
 if(r.status!==0)throw Error(`Local Docker operation failed (${args[0]}); ${safe(r.stderr).slice(0,300)}`);
 return r.stdout.trim();
}
export const delay=ms=>new Promise(r=>setTimeout(r,ms));
export function sql(ctx,query,label='control query',db='postgres'){
 const r=spawnSync('docker',['--context','desktop-linux','exec','-i',ctx.db,'psql','-h','/var/run/postgresql','-U','supabase_admin','-d',db,'-At','-v','ON_ERROR_STOP=1'],{input:query,encoding:'utf8',maxBuffer:10*1024*1024,windowsHide:true});
 if(r.status!==0){fs.appendFileSync(path.join(evidence,'sql_failures_redacted.log'),`${label}: ${safe(r.stderr).slice(0,2000)}\n`);throw Error(`Local SQL failed: ${label}`);}
 return r.stdout.trim();
}
export function apply(ctx,file){
 docker(['cp',path.join(root,file),`${ctx.db}:/tmp/apply.sql`]);
 const r=spawnSync('docker',['--context','desktop-linux','exec',ctx.db,'psql','-h','/var/run/postgresql','-U','postgres','-d','postgres','-v','ON_ERROR_STOP=1','-1','-f','/tmp/apply.sql'],{encoding:'utf8',maxBuffer:10*1024*1024,windowsHide:true});
 if(r.status!==0){fs.appendFileSync(path.join(evidence,'sql_failures_redacted.log'),`${file}: ${safe(r.stderr).slice(0,2000)}\n`);throw Error(`Local SQL file failed: ${file}`);}
 fs.writeFileSync(path.join(evidence,`apply_${path.basename(file)}.log`),safe(r.stdout+'\n'+r.stderr));
}
export function request(port,endpoint,{method='GET',body,token,headers={}}={}){
 if(transportContext){
  const ctx=transportContext;const host=port===ctx.authPort?ctx.auth:port===ctx.restPort?ctx.rest:null;
  if(!host||!endpoint.startsWith('/')||/[\r\n]/.test(endpoint))throw Error('Unexpected local HTTP target');
  const targetPort=port===ctx.authPort?9999:3000;
  const config=[`url = ${JSON.stringify(`http://${host}:${targetPort}${endpoint}`)}`,'silent','show-error','max-time = 20',`request = ${JSON.stringify(method)}`,'write-out = "\\n__HTTP_STATUS__%{http_code}"',
   ...(token?[`header = ${JSON.stringify(`Authorization: Bearer ${token}`)}`]:[]),...Object.entries(headers).map(([k,v])=>`header = ${JSON.stringify(`${k}: ${v}`)}`),
   ...(body===undefined?[]:[`header = "Content-Type: application/json"`,`data = ${JSON.stringify(JSON.stringify(body))}`])].join('\n');
  return new Promise((resolve,reject)=>{
   const p=spawn('docker',['--context','desktop-linux','exec','-i',ctx.db,'curl','--config','-'],{windowsHide:true});let out='';
   p.stdout.on('data',c=>{out+=c;if(out.length>2_000_000)p.kill();});p.stderr.on('data',()=>{});p.on('error',()=>reject(Error('Local HTTP process failed')));
   p.on('close',code=>{const n=out.lastIndexOf('\n__HTTP_STATUS__');if(code!==0||n<0){reject(Error('Internal local HTTP transport failed'));return;}let parsed;try{parsed=JSON.parse(out.slice(0,n));}catch{parsed=out.slice(0,n);}resolve({status:Number(out.slice(n+16)),body:parsed,headers:{}});});
   p.stdin.end(config);
  });
 }
 return new Promise((resolve,reject)=>{
  const bytes=body===undefined?null:Buffer.from(JSON.stringify(body));
  const req=http.request({hostname:'127.0.0.1',port,path:endpoint,method,headers:{...(bytes?{'Content-Type':'application/json','Content-Length':bytes.length}:{}),...(token?{Authorization:`Bearer ${token}`}:{}) ,...headers}},res=>{
   let data='';res.on('data',c=>{data+=c;if(data.length>2_000_000)req.destroy();});res.on('end',()=>{let json;try{json=JSON.parse(data);}catch{json=data;}resolve({status:res.statusCode,body:json,headers:res.headers});});
  });
  req.setTimeout(20000,()=>req.destroy(Error('Local HTTP timeout')));req.on('error',()=>reject(Error('Local HTTP transport failed')));if(bytes)req.write(bytes);req.end();
 });
}
function runEnv(args,env){const inherited={...process.env,...env};return docker(args,{env:inherited});}
export async function setup(resume=false){
 if(Object.keys(process.env).some(k=>/^(DOCKER|COMPOSE)_/.test(k)))throw Error('Unexpected Docker overrides');
 if(docker(['context','inspect','desktop-linux','--format','{{.Endpoints.docker.Host}}'])!=='npipe:////./pipe/dockerDesktopLinuxEngine')throw Error('Docker is not local');
 const meta=path.join(evidence,'runtime.json');let ctx;
 if(resume){ctx=JSON.parse(fs.readFileSync(meta,'utf8'));}
 else{
  const tag=new Date().toISOString().replace(/\D/g,'').slice(0,17);
  ctx={tag,db:`myoon-jwt-db-${tag}`,auth:`myoon-jwt-auth-${tag}`,rest:`myoon-jwt-rest-${tag}`,network:`myoon-jwt-net-${tag}`,authPort:58300,restPort:58301,applied:[]};
  const names=docker(['ps','-a','--format','{{.Names}}']).split('\n');if([ctx.db,ctx.auth,ctx.rest].some(n=>names.includes(n)))throw Error('Container name occupied');
  // Failed/previous task containers are preserved; never steal their loopback bindings.
  for(const p of [ctx.authPort,ctx.restPort]){const r=await request(p,'/').catch(()=>null);if(r)throw Error(`Loopback port ${p} occupied`);}
  docker(['network','create','--internal',ctx.network]);
  const pw=secret(randomBytes(32).toString('hex'));
  ctx.dbId=runEnv(['run','-d','--pull=never','--name',ctx.db,'--network',ctx.network,'--tmpfs','/var/lib/postgresql/data:rw,nosuid,nodev,size=2048m','-e','POSTGRES_PASSWORD','public.ecr.aws/supabase/postgres:17.11.0.006','postgres','-D','/etc/postgresql','-c','listen_addresses=*','-c','unix_socket_directories=/var/run/postgresql'],{POSTGRES_PASSWORD:pw});
  fs.writeFileSync(meta,JSON.stringify(ctx,null,2));
 }
 if(!/^myoon-jwt-db-\d+$/.test(ctx.db))throw Error('Unexpected database container');
 const info=JSON.parse(docker(['inspect',ctx.db]))[0];
 if(info.Id!==ctx.dbId||Object.keys(info.NetworkSettings.Networks).join()!==ctx.network||info.HostConfig.PortBindings&&Object.keys(info.HostConfig.PortBindings).length)throw Error('Database isolation changed');
 if(!JSON.parse(docker(['network','inspect',ctx.network]))[0].Internal)throw Error('Network is not internal');
 const pw=secret(info.Config.Env.find(x=>x.startsWith('POSTGRES_PASSWORD=')).slice(18));
 for(let n=0;n<80;n++){if(docker(['logs',ctx.db]).includes('PostgreSQL init process complete'))break;await delay(250);if(n===79)throw Error('Database startup timeout');}
 const files=['20261029172036_create_profiles','20261104060738_home_catalog','20261105085901_store_hours_exception_fix','20261105183422_search_catalog','20261106053715_search_stores','20261106175528_product_details','20261107071409_cart','20261107135333_customer_addresses','20261109122703_checkout_quotes'].map(n=>`supabase/migrations/${n}.sql`).concat(['011_orders_foundation','011_atomic_order_creation','012_order_history_and_details','013_order_cancellation','014_seller_fulfillment','015_dispatch_foundation','016_rider_acceptance','017_dispatch_fallback_and_notifications','018_verified_boutique_handover','019_verified_delivery_cod','020_orders_security_reliability'].map(n=>`supabase/proposals/${n}.sql`));
 for(const file of files){if(!ctx.applied.includes(file)){apply(ctx,file);ctx.applied.push(file);fs.writeFileSync(meta,JSON.stringify(ctx,null,2));}}
 // These are fresh local bootstrap roles only. No credentials appear in argv/files/logs.
 sql(ctx,`set log_statement='none';set pgaudit.log='none';alter role supabase_auth_admin with login password '${pw}';alter role authenticator with login password '${pw}';grant anon,authenticated to authenticator;`,'local service roles');
 let jwtKey;
 if(!ctx.authId){
  jwtKey=secret(randomBytes(48).toString('hex'));
  const env={GOTRUE_API_HOST:'0.0.0.0',GOTRUE_API_PORT:'9999',API_EXTERNAL_URL:`http://127.0.0.1:${ctx.authPort}`,GOTRUE_DB_DRIVER:'postgres',GOTRUE_DB_DATABASE_URL:`postgres://supabase_auth_admin:${pw}@${ctx.db}:5432/postgres`,GOTRUE_SITE_URL:`http://127.0.0.1:${ctx.authPort}`,GOTRUE_DISABLE_SIGNUP:'false',GOTRUE_JWT_SECRET:jwtKey,GOTRUE_JWT_AUD:'authenticated',GOTRUE_JWT_DEFAULT_GROUP_NAME:'authenticated',GOTRUE_JWT_EXP:'3600',GOTRUE_EXTERNAL_EMAIL_ENABLED:'true',GOTRUE_MAILER_AUTOCONFIRM:'true',GOTRUE_EXTERNAL_PHONE_ENABLED:'false',GOTRUE_LOG_LEVEL:'error',GOTRUE_RATE_LIMIT_EMAIL_SENT:'1000',GOTRUE_RATE_LIMIT_SIGN_IN_SIGN_UP:'1000'};
  ctx.authId=runEnv(['run','-d','--pull=never','--name',ctx.auth,'--network',ctx.network,'-p',`127.0.0.1:${ctx.authPort}:9999`,...Object.keys(env).flatMap(k=>['-e',k]),'public.ecr.aws/supabase/gotrue:v2.197.0'],env);
  fs.writeFileSync(meta,JSON.stringify(ctx,null,2));
 }else{
  const auth=JSON.parse(docker(['inspect',ctx.auth]))[0];if(auth.Id!==ctx.authId)throw Error('Auth container identity changed');jwtKey=secret(auth.Config.Env.find(x=>x.startsWith('GOTRUE_JWT_SECRET=')).slice(18));
 }
 if(!ctx.restId){
  const env={PGRST_DB_URI:`postgres://authenticator:${pw}@${ctx.db}:5432/postgres`,PGRST_DB_SCHEMAS:'public',PGRST_DB_ANON_ROLE:'anon',PGRST_DB_EXTRA_SEARCH_PATH:'public,extensions',PGRST_JWT_SECRET:jwtKey,PGRST_JWT_AUD:'authenticated',PGRST_SERVER_PORT:'3000',PGRST_LOG_LEVEL:'error',PGRST_DB_TX_END:'commit',PGRST_DB_MAX_ROWS:'1000'};
  ctx.restId=runEnv(['run','-d','--pull=never','--name',ctx.rest,'--network',ctx.network,'-p',`127.0.0.1:${ctx.restPort}:3000`,...Object.keys(env).flatMap(k=>['-e',k]),'postgrest/postgrest:v14.18'],env);fs.writeFileSync(meta,JSON.stringify(ctx,null,2));
 }
 transportContext=ctx;
 for(const [name,port,endpoint] of [[ctx.auth,ctx.authPort,'/health'],[ctx.rest,ctx.restPort,'/']]){
  let ready=false;for(let n=0;n<50;n++){const r=await request(port,endpoint).catch(()=>null);if(r&&r.status===200){ready=true;break;}await delay(300);}
  if(!ready){fs.writeFileSync(path.join(evidence,`startup_${name}.log`),safe(docker(['logs',name])).slice(-6000));throw Error(`Local HTTP service not ready: ${name}`);}
 }
 const projections=[ctx.db,ctx.auth,ctx.rest].map((n,i)=>{const d=JSON.parse(docker(['inspect',n]))[0];
  if(d.Id!==[ctx.dbId,ctx.authId,ctx.restId][i]||Object.keys(d.NetworkSettings.Networks).join()!==ctx.network||!d.State.Running)throw Error('Local service identity or isolation changed');
  if(Object.values(d.HostConfig.PortBindings||{}).flat().some(p=>p.HostIp!=='127.0.0.1'))throw Error('Non-loopback port request prohibited');
  return {name:n,id:d.Id,image:d.Config.Image,network:Object.keys(d.NetworkSettings.Networks),requestedLoopbackPorts:d.HostConfig.PortBindings,actualPublishedPorts:d.NetworkSettings.Ports,mounts:d.Mounts.map(m=>({type:m.Type,destination:m.Destination}))};});
 fs.writeFileSync(path.join(evidence,'isolation.json'),JSON.stringify({internal:true,containers:projections},null,2));
 ctx.pw=pw;ctx.jwtKey=jwtKey;ctx.passwordFor=label=>secret(createHmac('sha256',pw).update(`synthetic-local-only:${label}`).digest('hex'));
 return ctx;
}
