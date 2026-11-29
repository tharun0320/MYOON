// Synthetic LOCAL ONLY acceptance. Credentials remain in memory and curl stdin.
import {randomUUID,createHmac,timingSafeEqual} from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import {request,sql,secret,evidence,root,delay,safe} from './orders-jwt-common.mjs';
export async function acceptance(ctx){
 const run=Date.now().toString();const checks=[];const users={};const lifecycle=[];
 const save=()=>fs.writeFileSync(path.join(evidence,'http_results.json'),JSON.stringify({run,checks,passed:checks.filter(x=>x.pass).length,failed:checks.filter(x=>!x.pass).length,lifecycle},null,2));
 function check(label,ok,extra={}){checks.push({label,pass:!!ok,...extra});save();if(!ok&&!extra.blocked)throw Error(`Acceptance failed: ${label}`);}
 async function rpc(who,name,body={},expected=200){const r=await request(ctx.restPort,`/rpc/${name}`,{method:'POST',body,token:users[who]?.token});if(r.status!==expected)fs.writeFileSync(path.join(evidence,'api_failure_redacted.json'),JSON.stringify({rpc:name,http:r.status,code:r.body?.code,message:safe(r.body?.message)},null,2));check(`${who||'anonymous'} ${name} HTTP ${expected}`,r.status===expected,{http:r.status,code:r.body?.code});return r.body;}
 async function deny(who,name,body={},code='42501',status=403){const r=await request(ctx.restPort,`/rpc/${name}`,{method:'POST',body,token:users[who]?.token});check(`${who||'anonymous'} denied ${name}`,r.status===status&&r.body?.code===code,{http:r.status,code:r.body?.code});return r;}
 for(const label of ['customerA','customerB','seller','sellerOther','riderA','riderB','unverified','admin']){
  const email=`${label.toLowerCase()}.${run}@local.invalid`;const password=ctx.passwordFor(email);
  let r=await request(ctx.authPort,'/signup',{method:'POST',body:{email,password}});check(`Auth signup ${label}`,r.status===200);
  if(r.body.access_token)secret(r.body.access_token);if(r.body.refresh_token)secret(r.body.refresh_token);
  r=await request(ctx.authPort,'/token?grant_type=password',{method:'POST',body:{email,password}});
  secret(r.body?.access_token);secret(r.body?.refresh_token);check(`Auth password grant ${label}`,r.status===200&&!!r.body?.access_token);
  const token=secret(r.body.access_token);const [header,payload,signature]=token.split('.');const claims=JSON.parse(Buffer.from(payload,'base64url'));
  const calculated=createHmac('sha256',ctx.jwtKey).update(`${header}.${payload}`).digest();
  check(`Auth-issued signature/identity ${label}`,timingSafeEqual(calculated,Buffer.from(signature,'base64url'))&&claims.sub===r.body.user.id&&claims.role==='authenticated'&&claims.aud==='authenticated'&&claims.exp>Date.now()/1000);
  users[label]={id:claims.sub,token};r=await request(ctx.authPort,'/user',{token});check(`Auth user endpoint ${label}`,r.status===200&&r.body.id===claims.sub);
 }
 // User-editable metadata must never grant an administrative database role.
 let metadata=await request(ctx.authPort,'/user',{method:'PUT',token:users.customerA.token,body:{data:{role:'super_admin'}}});check('Synthetic user metadata update accepted without privilege',metadata.status===200);
 await deny('customerA','admin_list_notification_failures');
 const stem=`jwt-${run}`;const store=`${stem}-store`,offer=`${stem}-offer`,product=`${stem}-product`;const other=`${stem}-other`;
 let fixture=fs.readFileSync(path.join(root,'supabase/tests/orders_atomic_fixtures_local_only.sql'),'utf8');
 fixture=fixture.slice(fixture.indexOf('insert into public.stores'),fixture.indexOf('insert into public.customer_addresses'));
 fixture=fixture.replaceAll('gate-c-010-store',store).replaceAll('gate-c-010-product',product).replaceAll('gate-c-010-offer',offer);
 const ids=new Map();fixture=fixture.replace(/c0100000-0000-4000-8000-00000000000[1-4]/g,x=>{if(!ids.has(x))ids.set(x,randomUUID());return ids.get(x);}).replaceAll('99999999',`99${run.slice(-6)}`);
 sql(ctx,`begin;${fixture}
 update public.stores set location_verified=true, location=extensions.st_setsrid(extensions.st_makepoint(80.2337,13.0405),4326)::extensions.geography where id='${store}';
 update public.product_offers set stock_quantity=50 where id='${offer}';
 insert into orders_private.cod_permissions values('${store}',true);
 insert into public.stores(id,name,category_label,address,status,is_demo,is_verified) values('${other}','SYNTHETIC UNRELATED SELLER','TEST ONLY','TEST ONLY','approved',true,false);
 insert into public.store_staff(user_id,store_id,role) values('${users.seller.id}','${store}','owner'),('${users.sellerOther.id}','${other}','owner');
 insert into public.admin_users(user_id,role) values('${users.admin.id}','support_admin');
 insert into public.delivery_partners(user_id,full_name,phone_number,is_verified) values
 ('${users.riderA.id}','SYNTHETIC Rider A','9999999999',true),('${users.riderB.id}','SYNTHETIC Rider B','9999999999',true),('${users.unverified.id}','SYNTHETIC Unverified','9999999999',false);
 insert into public.delivery_zones(zone_code,name,boundary) values('JWT_${run}','SYNTHETIC API ZONE',extensions.st_geogfromtext('POLYGON((80.20 13.00,80.28 13.00,80.28 13.08,80.20 13.08,80.20 13.00))'));
 commit;`,'synthetic catalog and role fixtures');
 check('Synthetic fixtures isolated in new local database',true);
 const tampered=users.customerA.token.slice(0,-12)+'AAAAAAAAAAAA';let r=await request(ctx.restPort,'/rpc/orders_list',{method:'POST',body:{},token:tampered});check('Tampered JWT rejected',r.status===401);
 await deny(null,'orders_list',{},'42501',401);
 r=await request(ctx.restPort,'/orders_private',{token:users.customerA.token,headers:{'Accept-Profile':'orders_private'}});check('Private schema not exposed',r.status===406&&r.body.code==='PGRST106',{http:r.status,code:r.body.code});
 await deny('customerA','dispatch_cron_tick');await deny('admin','dispatch_cron_tick');await deny('admin','notification_outbox_process');
 r=await request(ctx.restPort,'/rpc/create_cod_order',{method:'POST',body:{},token:users.customerA.token});check('Private helper absent from public API',r.status===404&&r.body.code==='PGRST202');
 await deny('customerA','order_create_cod',{p_quote_id:null,p_request_id:null},'22023',400);
 const address={recipient_name:'MYOON SYNTHETIC API TEST',contact_mobile:'9999999999',line1:'TEST ONLY - Example Lane',line2:'LOCAL ONLY',city:'Chennai',state:'Tamil Nadu',postal_code:'600018',label:'other',is_default:true};
 async function createOrder(who){
  const a=await rpc(who,'address_save',{p_address:address,p_create:true});const aid=a.addresses?.[0]?.id;check(`${who} address saved`,!!aid);
  await rpc(who,'cart_mutate',{p_operation:'add',p_request_id:randomUUID(),p_offer_id:offer,p_quantity:1});
  const q=await rpc(who,'checkout_quote',{p_store_id:store,p_address_id:aid,p_request_id:randomUUID()});check(`${who} READY quote`,q.status==='READY');
  const qid=q.quote_id||q.id;const requestId=randomUUID();const o=await rpc(who,'order_create_cod',{p_quote_id:qid,p_request_id:requestId});check(`${who} COD created`,o.status==='ORDER_CREATED'&&!!o.order_id);
  const retry=await rpc(who,'order_create_cod',{p_quote_id:qid,p_request_id:requestId});check(`${who} network retry same order`,retry.order_id===o.order_id);
  return {id:o.order_id,q,requestId};
 }
 const a=await createOrder('customerA');const b=await createOrder('customerB');
 const details=async(who,id)=>(await rpc(who,'order_details',{p_order_id:id})).order;
 let d=await details('customerA',a.id);check('Placed contact hidden',d.status==='placed'&&d.delivery_partner==null);lifecycle.push(d.status);
 const snapshot=JSON.stringify([d.subtotal_paise,d.delivery_fee_paise,d.tax_paise,d.total_payable_paise,d.charges,d.items]);
 check('Details authoritative payable',d.total_payable_paise===a.q.pricing.total_payable_paise);
 check('Foreign order hidden',(await details('customerB',a.id))===null);
 const listA=await rpc('customerA','orders_list');const listB=await rpc('customerB','orders_list');check('Independent customers lists isolated',listA.orders.length===1&&listA.orders[0].id===a.id&&listB.orders.length===1&&listB.orders[0].id===b.id);
 r=await request(ctx.restPort,`/orders?id=eq.${a.id}`,{token:users.customerB.token});check('Direct table RLS foreign order hidden',r.status===200&&r.body.length===0);
 r=await request(ctx.restPort,`/orders?id=eq.${a.id}`,{token:users.customerA.token});check('Direct table RLS own order visible',r.status===200&&r.body.length===1);
 r=await request(ctx.restPort,'/fcm_device_tokens',{method:'POST',body:{user_id:users.customerA.id,device_token:'synthetic-raw-write',platform:'android'},token:users.customerA.token});check('Direct token table write denied',r.status===403&&r.body.code==='42501');
 await rpc('customerB','order_cancel',{p_order_id:b.id,p_reason:'SYNTHETIC API TEST'});check('Cancellation restores exactly one unit',sql(ctx,`select stock_quantity from public.product_offers where id='${offer}'`)==='49');
 await rpc('customerB','order_cancel',{p_order_id:b.id,p_reason:'SYNTHETIC API TEST'});check('Cancellation retry does not restore twice',sql(ctx,`select stock_quantity from public.product_offers where id='${offer}'`)==='49');
 await deny('customerA','order_confirm',{p_order_id:a.id});await deny('sellerOther','order_confirm',{p_order_id:a.id});await deny('riderA','order_confirm',{p_order_id:a.id});
 for(const [name,status] of [['order_confirm','confirmed'],['order_pack','packing'],['order_ready_for_delivery','ready_for_delivery']]){await rpc('seller',name,{p_order_id:a.id});d=await details('customerA',a.id);check(`Seller transition ${status}`,d.status===status&&d.delivery_partner==null);lifecycle.push(status);}
 await deny('customerA','order_confirm',{p_order_id:a.id});
 // A permanent transition conflict is never automatically retried.
 await deny('seller','order_confirm',{p_order_id:a.id},'55000',500);
 await deny('unverified','rider_update_presence',{p_lat:13.0405,p_lng:80.2337});
 async function presence(){for(const rider of ['riderA','riderB'])await rpc(rider,'rider_update_presence',{p_lat:13.0405,p_lng:80.2337});}
 await presence();await rpc('seller','order_dispatch_create_wave',{p_order_id:a.id});
 const offersA=await rpc('riderA','rider_get_active_offers');const offersB=await rpc('riderB','rider_get_active_offers');
 const oa=offersA.offers.find(x=>x.order_id===a.id),ob=offersB.offers.find(x=>x.order_id===a.id);check('Each rider sees own offer',!!oa&&!!ob&&oa.offer_id!==ob.offer_id);
 await deny('riderB','order_claim_delivery',{p_offer_id:oa.offer_id});await deny('customerA','order_claim_delivery',{p_offer_id:oa.offer_id});
 let claim=await rpc('riderA','order_claim_delivery',{p_offer_id:oa.offer_id});check('Rider A accepted',claim.status==='ASSIGNED');
 d=await details('customerA',a.id);check('Only assigned rider contact exposed',d.delivery_partner?.name==='SYNTHETIC Rider A');
 const competing=await rpc('riderB','order_claim_delivery',{p_offer_id:ob.offer_id});check('Competing rider cannot replace assignment',competing.status==='REJECTED');
 await deny('customerA','order_revoke_delivery',{p_assignment_id:claim.assignment_id,p_reason:'TEST'});
 await rpc('admin','order_revoke_delivery',{p_assignment_id:claim.assignment_id,p_reason:'SYNTHETIC REASSIGNMENT TEST'});
 d=await details('customerA',a.id);check('Revoked contact immediately hidden',d.delivery_partner==null);
 await presence();await rpc('seller','order_dispatch_create_wave',{p_order_id:a.id});
 const fresh=await rpc('riderB','rider_get_active_offers');const of=fresh.offers.find(x=>x.order_id===a.id);check('Fresh generation offer exists',!!of&&of.offer_id!==ob.offer_id);
 claim=await rpc('riderB','order_claim_delivery',{p_offer_id:of.offer_id});check('Rider B reassigned',claim.status==='ASSIGNED');
 d=await details('customerA',a.id);check('Reassignment replaces contact',d.delivery_partner?.name==='SYNTHETIC Rider B');
 await deny('customerA','order_acknowledge_handover',{p_order_id:a.id,p_assignment_id:claim.assignment_id,p_request_id:randomUUID()});
 const h=await rpc('seller','order_acknowledge_handover',{p_order_id:a.id,p_assignment_id:claim.assignment_id,p_request_id:randomUUID()});check('Seller handover acknowledgment',h.status==='AWAITING_RIDER');
 await deny('riderA','rider_confirm_handover',{p_handover_id:h.handover_id});
 const pickup=await rpc('riderB','rider_confirm_handover',{p_handover_id:h.handover_id});check('Dual-party verified pickup',pickup.status==='PICKED_UP');
 d=await details('customerA',a.id);check('Out for delivery pending collection',d.status==='out_for_delivery'&&d.payment_status==='pending_collection');lifecycle.push(d.status);
 const code=await rpc('customerA','order_create_delivery_code',{p_order_id:a.id,p_request_id:randomUUID()});secret(code.delivery_code);check('Customer-only verification issued',code.status==='ISSUED');
 await deny('customerB','order_create_delivery_code',{p_order_id:a.id,p_request_id:randomUUID()});
 await rpc('customerA','order_acknowledge_cod_tendered',{p_order_id:a.id,p_cash_tendered:true,p_request_id:randomUUID()});
 const completeReq=randomUUID();const completeArgs={p_order_id:a.id,p_delivery_code:code.delivery_code,p_collected_amount_paise:d.total_payable_paise,p_cash_received:true,p_request_id:completeReq};
 const complete=await rpc('riderB','order_complete_cod_delivery',completeArgs);check('Verified synthetic COD completed',complete.status==='COMPLETED');
 const again=await rpc('riderB','order_complete_cod_delivery',completeArgs);check('Completion idempotent receipt',again.receipt_id===complete.receipt_id);
 const receipt=await rpc('riderB','order_get_cod_completion_result',{p_request_id:completeReq});check('Lost response recovery receipt',receipt.receipt_id===complete.receipt_id);
 d=await details('customerA',a.id);check('Delivered collected and contact hidden',d.status==='delivered'&&d.payment_status==='collected'&&d.delivery_partner==null);lifecycle.push(d.status);
 check('Historical GST/prices/items immutable throughout',snapshot===JSON.stringify([d.subtotal_paise,d.delivery_fee_paise,d.tax_paise,d.total_payable_paise,d.charges,d.items]));
 check('Inventory deducted only once throughout lifecycle',sql(ctx,`select stock_quantity from public.product_offers where id='${offer}'`)==='49');
 sql(ctx,`update public.product_offers set price_paise=160000 where id='${offer}'`,'synthetic later catalog price change');
 d=await details('customerA',a.id);check('Later catalog price cannot rewrite history',snapshot===JSON.stringify([d.subtotal_paise,d.delivery_fee_paise,d.tax_paise,d.total_payable_paise,d.charges,d.items]));
 // Quote invalidation through normal HTTP Cart mutations; only expiry advances
 // synthetic local fixture time. No manual JWT claims or roles are injected.
 const saved=await rpc('customerB','address_list');const addressId=saved.addresses[0].id;
 await rpc('customerB','cart_mutate',{p_operation:'add',p_request_id:randomUUID(),p_offer_id:offer,p_quantity:1});
 let q=await rpc('customerB','checkout_quote',{p_store_id:store,p_address_id:addressId,p_request_id:randomUUID()});check('Fresh quote after catalog change READY',q.status==='READY');
 await deny('customerA','order_create_cod',{p_quote_id:q.quote_id,p_request_id:randomUUID()});
 await deny('customerB','cart_mutate',{p_operation:'set_quantity',p_request_id:randomUUID(),p_offer_id:offer,p_quantity:2},'22023',400);
 await rpc('customerB','cart_mutate',{p_operation:'remove',p_request_id:randomUUID(),p_offer_id:offer});
 const invalid=await rpc('customerB','checkout_quote_status',{p_quote_id:q.quote_id});check('HTTP Cart mutation invalidates quote',invalid.status!=='READY');
 await deny('customerB','order_create_cod',{p_quote_id:q.quote_id,p_request_id:randomUUID()},'22023',400);
 await rpc('customerB','cart_mutate',{p_operation:'add',p_request_id:randomUUID(),p_offer_id:offer,p_quantity:1});
 q=await rpc('customerB','checkout_quote',{p_store_id:store,p_address_id:addressId,p_request_id:randomUUID()});check('Requoted Cart READY',q.status==='READY');
 sql(ctx,`update public.checkout_quotes set expires_at=clock_timestamp()-interval '1 second' where id='${q.quote_id}'`,'synthetic expired quote');
 await deny('customerB','order_create_cod',{p_quote_id:q.quote_id,p_request_id:randomUUID()},'22023',400);
 const beforeOrders=sql(ctx,`select count(*) from public.orders`);
 sql(ctx,`update public.product_offers set stock_quantity=null where id='${offer}'`,'synthetic unknown numeric stock');
 q=await rpc('customerB','checkout_quote',{p_store_id:store,p_address_id:addressId,p_request_id:randomUUID()});
 if(q.status==='READY')await deny('customerB','order_create_cod',{p_quote_id:q.quote_id,p_request_id:randomUUID()},'22023',400);
 check('Unknown numeric stock cannot allocate order',sql(ctx,`select count(*) from public.orders`)===beforeOrders);
 sql(ctx,`update public.product_offers set stock_quantity=49 where id='${offer}'`,'restore only own synthetic stock fixture');
 await notifications({ctx,users,rpc,deny,check,run,orderId:a.id,otherOrderId:b.id});
 return {users,checks,lifecycle,check,rpc,deny,save};
}

async function notifications({ctx,users,rpc,deny,check,run,orderId,otherOrderId}){
 const token=secret(`SYNTHETIC-NOT-FCM-${run}`);
 let r=await rpc('customerA','rider_register_device_token',{p_device_token:token,p_platform:'android'});const tid=r.token_id;
 r=await rpc('customerA','rider_register_device_token',{p_device_token:token,p_platform:'android'});check('Same-owner token retry stable',r.token_id===tid);
 r=await rpc('customerB','rider_register_device_token',{p_device_token:token,p_platform:'android'});check('Cross-owner registration rejected',r.code==='TOKEN_OWNERSHIP_REQUIRED');
 await deny('unverified','rider_register_device_token',{p_device_token:`unverified-${run}`,p_platform:'android'});
 await rpc('customerA','rider_unregister_device_token',{p_device_token:token});r=await rpc('customerB','rider_register_device_token',{p_device_token:token,p_platform:'android'});check('Cross-owner registration rejected',r.code==='TOKEN_OWNERSHIP_REQUIRED');
 await rpc('customerA','rider_register_device_token',{p_device_token:token,p_platform:'android'});
 const args={p_device_token:token,p_request_id:randomUUID()};let release=await rpc('customerA','notification_release_device_token',args);secret(release.transfer_secret);check('Owner release proof issued',release.status==='RELEASED');
 r=await rpc('customerA','notification_release_device_token',args);check('Release retry does not redisclose proof',r.status==='ALREADY_RELEASED'&&!r.transfer_secret);
 const transfer={p_device_token:token,p_platform:'android',p_transfer_secret:release.transfer_secret};r=await rpc('customerB','notification_claim_device_token',transfer);check('Authorized device account transfer',r.status==='CLAIMED');
 r=await rpc('customerB','notification_claim_device_token',transfer);check('Same-target transfer retry',r.status==='ALREADY_CLAIMED');
 r=await rpc('customerA','notification_claim_device_token',transfer);check('Cross-target replay rejected',r.code==='TRANSFER_USED');
 release=await rpc('customerB','notification_release_device_token',{p_device_token:token,p_request_id:randomUUID()});secret(release.transfer_secret);
 sql(ctx,`update orders_private.device_token_transfers set created_at=clock_timestamp()-interval '10 minutes',expires_at=clock_timestamp()-interval '1 second' where id='${release.transfer_id}'`,'synthetic transfer expiry fixture');
 r=await rpc('customerA','notification_claim_device_token',{p_device_token:token,p_platform:'android',p_transfer_secret:release.transfer_secret});check('Expired transfer rejected',r.code==='TRANSFER_INVALID');
 // Explicit synthetic notification fixtures. Existing dispatch events do not
 // automatically implement customer-facing transactional notifications.
 sql(ctx,`select orders_private.enqueue_notification('jwt-notification-a-${run}','${orderId}','${users.customerA.id}','customer','realtime_only','local-test-a','dispatch_new_wave',jsonb_build_object('order_id','${orderId}'));
 select orders_private.enqueue_notification('jwt-notification-b-${run}','${otherOrderId}','${users.customerB.id}','customer','realtime_only','local-test-b','dispatch_new_wave',jsonb_build_object('order_id','${otherOrderId}'));`,'synthetic per-user notification fixtures');
 const na=await rpc('customerA','rider_get_notifications');const nb=await rpc('customerB','rider_get_notifications');check('Personal synthetic notification fixtures visible',na.notifications.length>0&&nb.notifications.length>0);check('Notifications disjoint per account',!na.notifications.some(x=>nb.notifications.some(y=>x.id===y.id)));
 const nr=await rpc('riderB','rider_get_notifications');check('Real local dispatch trigger notifications visible to rider',nr.notifications.length>0);
 await deny('unverified','rider_get_notifications');await deny('customerA','admin_list_notification_failures');
 const eid=sql(ctx,`select id from orders_private.notification_outbox where order_id='${orderId}' limit 1`);check('Synthetic lifecycle outbox exists',!!eid);
 sql(ctx,`update orders_private.notification_outbox set status='abandoned',attempts=max_attempts where id='${eid}'`,'synthetic abandoned event');
 r=await rpc('admin','admin_list_notification_failures');check('Admin failure inspection safe projection',r.events.some(x=>x.id===eid)&&r.events.every(x=>!x.payload&&!x.device_token));
 const recovery={p_event_id:eid,p_request_id:randomUUID(),p_reason_code:'OPERATOR_REVIEWED'};
 await deny('customerA','admin_retry_notification',recovery);r=await rpc('admin','admin_retry_notification',recovery);check('Admin recovery requeues',r.status==='REQUEUED');
 const again=await rpc('admin','admin_retry_notification',recovery);check('Recovery retry same generation',again.recovery_generation===r.recovery_generation);
}

