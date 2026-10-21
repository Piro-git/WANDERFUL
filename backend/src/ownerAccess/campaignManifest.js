import {createHash} from 'node:crypto';
import {canonicalOwnerOrigin} from './ownerAccessEndpoint.js';
const hex40=/^[a-f0-9]{40}$/,hex64=/^[a-f0-9]{64}$/;
const exact=(v,keys)=>v&&typeof v==='object'&&!Array.isArray(v)&&Object.keys(v).sort().join()===keys.sort().join();
export const CAMPAIGN_CONFIGURATION=Object.freeze({authentication:'existing_owner_P256_v1',model:'gemini-3.8-flash',researchProtocol:'generate_content',generations:9,routes:3,
  userAgent:'Wanderful reviewed workflow campaign/1.0',plannerMaximumMs:115000,HTTPMaximumMs:120000,photoVerificationMs:5000,target:'preview',capture:'private_sourced_geometry_v1',requestBinding:'native_plan_after_issued_intent_v2',activation:'operator_armed_immutable_ledger_epoch_v1'});
export const digest=v=>createHash('sha256').update(typeof v==='string'?v:canonicalJSON(v)).digest('hex');
export function canonicalJSON(v){return JSON.stringify(v,(_k,x)=>x&&typeof x==='object'&&!Array.isArray(x)?Object.fromEntries(Object.keys(x).sort().map(k=>[k,x[k]])):x);}
export function validateCampaignManifest(m){
  const fail=()=>{throw Error('campaign_manifest_invalid');};
  if(!exact(m,['schemaVersion','campaignId','source','configurationSHA256','deployment','native','origin','keyId','expiresAt','input','limits','baseline'])||m.schemaVersion!==2||m.configurationSHA256!==digest(CAMPAIGN_CONFIGURATION)||
    !/^workflow-[a-z0-9-]{8,100}$/.test(m.campaignId)||canonicalOwnerOrigin(m.origin)!==m.origin||
    !/^[A-Za-z0-9_-]{43}$/.test(m.keyId)||Buffer.from(m.keyId,'base64url').length!==32||
    !Number.isFinite(Date.parse(m.expiresAt))||new Date(m.expiresAt).toISOString()!==m.expiresAt)fail();
  if(!exact(m.source,['commit','backendTree','proofSHA256'])||!hex40.test(m.source.commit)||!hex40.test(m.source.backendTree)||!hex64.test(m.source.proofSHA256)||
    !exact(m.deployment,['projectId','deploymentId','url'])||!/^prj_[A-Za-z0-9]+$/.test(m.deployment.projectId)||!/^dpl_[A-Za-z0-9]+$/.test(m.deployment.deploymentId)||
    canonicalOwnerOrigin(m.deployment.url)!==m.origin||!exact(m.input,['intentSHA256','promptSHA256','constraintsSHA256','locale'])||!hex64.test(m.input.intentSHA256)||!hex64.test(m.input.promptSHA256)||!hex64.test(m.input.constraintsSHA256)||!['en','de'].includes(m.input.locale))fail();
  if(!exact(m.baseline,['rows','google','graphhopper'])||Object.values(m.baseline).some(n=>!Number.isInteger(n)||n<0))fail();
  if(!exact(m.native,['commit','bundleId','version','buildNumber'])||!hex40.test(m.native.commit)||
    !['com.trailmind.app.local','com.piroscheibe.wanderful.local'].includes(m.native.bundleId)||
    !/^[0-9.]{1,20}$/.test(m.native.version)||!/^\d{1,10}$/.test(m.native.buildNumber))fail();
  if(!exact(m.limits,['google','graphhopper','runMs','totalMs','http','phone'])||m.limits.google!==20||m.limits.graphhopper!==6||m.limits.runMs!==180000||m.limits.totalMs!==360000||
    !exact(m.limits.http,['google','graphhopper'])||!exact(m.limits.phone,['google','graphhopper'])||
    m.limits.http.google!==10||m.limits.phone.google!==10||m.limits.http.graphhopper!==3||m.limits.phone.graphhopper!==3)fail();
  return structuredClone(m);
}
export function assertCampaignBinding(m,identity){
  validateCampaignManifest(m);
  if(m.configurationSHA256!==identity.configurationSHA256||m.campaignId!==identity.campaignId||m.origin!==identity.origin||m.keyId!==identity.keyId||Date.parse(m.expiresAt)!==identity.expiresAt||
    m.deployment.projectId!==identity.projectId||m.deployment.url!==identity.deploymentURL||
    m.deployment.deploymentId!==identity.deploymentID||
    m.source.commit!==identity.source.commit||m.source.backendTree!==identity.source.backendTree||m.source.proofSHA256!==identity.source.proofSHA256)
    throw Error('campaign_binding_mismatch');
}
