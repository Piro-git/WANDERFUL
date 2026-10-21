import {randomBytes,randomUUID} from 'node:crypto';
import {spawn} from 'node:child_process';
import {readFileSync,writeFileSync} from 'node:fs';
import {pathToFileURL} from 'node:url';
import {validateCampaignManifest,digest} from '../src/ownerAccess/campaignManifest.js';
import {canonicalOwnerSessionClientData,OWNER_CHALLENGE_PATH,OWNER_SESSION_PATH} from '../src/ownerAccess/ownerAccessEndpoint.js';
import {routeAcceptanceEvidence} from '../src/ownerAccess/routeAcceptanceEvidence.js';
import {assertCampaignPlanRequest,campaignIntentProjection} from '../src/ownerAccess/campaignRequestBinding.js';

async function responseJSON(response,signal){
  if(!/^application\/json(?:\s*;|$)/i.test(response.headers.get('content-type')??'')||!response.body)throw Error('campaign_response_invalid');
  const reader=response.body.getReader(),chunks=[];let size=0;
  const abort=()=>{void reader.cancel().catch(()=>{});};signal.addEventListener('abort',abort,{once:true});
  try{
    while(true){if(signal.aborted)throw Error('campaign_response_cancelled');const {done,value}=await reader.read();if(done)break;
      size+=value.byteLength;if(size>2_000_000)throw Error('campaign_response_limit');chunks.push(value);}
    if(signal.aborted)throw Error('campaign_response_cancelled');
    return JSON.parse(new TextDecoder('utf-8',{fatal:true}).decode(Buffer.concat(chunks,size)));
  }finally{signal.removeEventListener('abort',abort);await reader.cancel().catch(()=>{});reader.releaseLock();}
}

export async function runCampaignHTTP({manifest,intent,plan,signWithExistingDevice,fetchImpl=globalThis.fetch,now=Date.now}){
  validateCampaignManifest(manifest);
  if(digest(intent)!==manifest.input.intentSHA256||digest(plan.prompt)!==manifest.input.promptSHA256||digest(plan.constraints)!==manifest.input.constraintsSHA256||Date.parse(manifest.expiresAt)<=now())throw Error('campaign_binding_mismatch');
  const controller=new AbortController(),started=now(),timer=setTimeout(()=>controller.abort(),manifest.limits.runMs);
  const request=async(path,body,token)=>{
    const r=await fetchImpl(new URL(path,manifest.origin),{method:'POST',redirect:'error',signal:controller.signal,headers:{'content-type':'application/json',...(token?{authorization:`TrailMindRouteSession ${token}`,'x-trailmind-request-id':randomUUID()}:{})},body:JSON.stringify(body)});
    if(r.headers.get('x-wanderful-campaign-binding')!==digest(manifest)||r.headers.get('x-wanderful-source-commit')!==manifest.source.commit||r.headers.get('x-wanderful-backend-tree')!==manifest.source.backendTree)throw Error('campaign_http_identity_mismatch');
    if(!r.ok)throw Error('campaign_http_rejected');
    return responseJSON(r,controller.signal);
  };
  const session=async()=>{
    const challenge=await request(OWNER_CHALLENGE_PATH,{keyId:manifest.keyId}),nonce=randomBytes(32);
    if(Date.parse(challenge.expiresAt)<=now()||Date.parse(challenge.expiresAt)>now()+65000)throw Error('campaign_challenge_expired');
    const data=canonicalOwnerSessionClientData({origin:manifest.origin,keyId:manifest.keyId,challengeId:challenge.challengeId,challenge:Buffer.from(challenge.challenge,'base64url'),sessionNonce:nonce});
    // Only the approved existing iPhone signer may supply this public proof.
    // The driver never reads/exports a private key or logs a returned session.
    const signature=await signWithExistingDevice({origin:manifest.origin,keyId:manifest.keyId,challengeId:challenge.challengeId,challenge:challenge.challenge,sessionNonce:nonce.toString('base64url'),clientData:data.toString('base64url'),expiresAt:challenge.expiresAt},{signal:controller.signal});
    if(typeof signature!=='string'||Buffer.from(signature,'base64url').length!==64||Date.parse(challenge.expiresAt)<=now())throw Error('device_signature_unavailable');
    const s=await request(OWNER_SESSION_PATH,{keyId:manifest.keyId,challengeId:challenge.challengeId,sessionNonce:nonce.toString('base64url'),signature});
    if(!/^[A-Za-z0-9_-]{43}$/.test(s.routeSessionToken??'')||Date.parse(s.expiresAt)<=now()+10000)throw Error('normal_device_session_unavailable');return s.routeSessionToken;
  };
  try{
    const parsed=await request('/api/private-owner/parse-intent',intent,await session());
    assertCampaignPlanRequest(plan,manifest.input,campaignIntentProjection(parsed));
    const planToken=await session(),planStart=now(),payload=await request('/api/private-owner/llm-plan-route',plan,planToken);
    const receipt=payload.campaignReceipt;
    const check=routeAcceptanceEvidence(payload,{intent:parsed,planElapsedMs:now()-planStart,photoChecks:receipt?.photoChecks??[]});
    if(!check.pass||receipt?.stage!=='http'||receipt.pass!==true||receipt.planSHA256!==digest(plan))throw Error('campaign_acceptance_failed');
    return {schemaVersion:1,kind:'authenticated_http_probe_not_phone_acceptance',manifestSHA256:digest(manifest),source:manifest.source,
      pass:true,acceptance:check.acceptance,elapsedMs:now()-started,statistics:payload.route.statistics};
  }finally{clearTimeout(timer);controller.abort();}
}
if(process.argv[1]&&import.meta.url===pathToFileURL(process.argv[1]).href){
  const [m,i,p,signer,out]=process.argv.slice(2);
  try{
    if(process.argv.length!==7||!signer?.startsWith('/'))throw Error('device_signer_required');
    const signWithExistingDevice=(data,{signal})=>new Promise((resolve,reject)=>{
      const child=spawn(signer,[],{stdio:['pipe','pipe','ignore'],signal,env:{PATH:process.env.PATH,TMPDIR:process.env.TMPDIR}});let text='';
      child.stdout.on('data',b=>{text+=b;if(text.length>256){child.kill();reject(Error('device_signature_unavailable'));}});
      child.on('error',()=>reject(Error('device_signature_unavailable')));child.on('exit',code=>code===0?resolve(text.trim()):reject(Error('device_signature_unavailable')));
      child.stdin.end(JSON.stringify(data));
    });
    const result=await runCampaignHTTP({manifest:JSON.parse(readFileSync(m)),intent:JSON.parse(readFileSync(i)),plan:JSON.parse(readFileSync(p)),signWithExistingDevice});
    writeFileSync(out,JSON.stringify(result,null,2)+'\n',{flag:'wx',mode:0o600});process.stdout.write('campaign_http_probe_passed_phone_still_gated\n');
  }catch{process.stderr.write('campaign_http_stopped_no_retry_read_durable_ledger\n');process.exitCode=1;}
}
