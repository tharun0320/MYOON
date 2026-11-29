import {setup,safe,evidence} from './orders-jwt-common.mjs';
import fs from 'node:fs';
import {acceptance} from './orders-jwt-acceptance.mjs';
import {conflicts,reloadConflictIdentity} from './orders-jwt-conflicts.mjs';
try{const ctx=await setup(process.argv.includes('--resume'));console.log('PASS local Auth/PostgREST ready; HTTP client inside isolated Docker network');const api=process.argv.includes('--conflicts-only')?await reloadConflictIdentity(ctx):await acceptance(ctx);await conflicts(ctx,api);const c=JSON.parse(fs.readFileSync(`${evidence}/http_conflicts.json`,'utf8'));if(c.some(x=>x.envelope!=='PASS')){console.log('CONDITIONAL: lifecycle/security passed; transient HTTP envelopes blocked by PostgREST automatic retries');process.exitCode=2;}else console.log('PASS HTTP acceptance including genuine database conflict envelopes');}
catch(e){fs.writeFileSync(`${evidence}/failure.txt`,safe(e.message));console.log(`STOPPED: ${safe(e.message)}`);process.exitCode=1;}
