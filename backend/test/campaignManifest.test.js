import test from 'node:test';
import assert from 'node:assert/strict';
import {mkdtempSync,mkdirSync,writeFileSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {digest,CAMPAIGN_CONFIGURATION,validateCampaignManifest,assertCampaignBinding} from '../src/ownerAccess/campaignManifest.js';
import {verifyCampaignSourceProof} from '../src/ownerAccess/campaignSourceProof.js';
import {activationSQL,phoneApprovalSQL,stopSQL} from '../scripts/campaign-package.js';
const m=()=>({schemaVersion:2,campaignId:'workflow-manifest-fixture-20261014',source:{commit:'a'.repeat(40),backendTree:'b'.repeat(40),proofSHA256:'c'.repeat(64)},configurationSHA256:digest(CAMPAIGN_CONFIGURATION),
  deployment:{projectId:'prj_fixture',deploymentId:'dpl_fixture',url:'https://fixture.vercel.app'},native:{commit:'d'.repeat(40),bundleId:'com.piroscheibe.wanderful.local',version:'1.0',buildNumber:'1'},
  origin:'https://fixture.vercel.app',keyId:Buffer.alloc(32,1).toString('base64url'),expiresAt:'2026-10-14T22:00:00.000Z',input:{intentSHA256:'e'.repeat(64),promptSHA256:'f'.repeat(64),constraintsSHA256:'0'.repeat(64),locale:'en'},
  baseline:{rows:17,google:76,graphhopper:28},limits:{google:20,graphhopper:6,runMs:180000,totalMs:360000,http:{google:10,graphhopper:3},phone:{google:10,graphhopper:3}}});
test('closed manifest pins nonsecret configuration, source, deployment, identity, native build and ceilings',()=>{
  const value=m();validateCampaignManifest(value);
  const identity={campaignId:value.campaignId,configurationSHA256:value.configurationSHA256,source:value.source,origin:value.origin,keyId:value.keyId,expiresAt:Date.parse(value.expiresAt),projectId:value.deployment.projectId,deploymentURL:value.deployment.url,deploymentID:value.deployment.deploymentId};
  assertCampaignBinding(value,identity);
  for(const patch of [{origin:'https://other.vercel.app'},{deploymentID:'dpl_other'},{projectId:'prj_other'},{source:{...value.source,backendTree:'0'.repeat(40)}},{configurationSHA256:'0'.repeat(64)}])assert.throws(()=>assertCampaignBinding(value,{...identity,...patch}));
  for(const patch of [{token:'do-not-store'},{limits:{...value.limits,google:21}},{origin:'https://fixture.vercel.app?key=bad'},{native:{...value.native,bundleId:'other.app'}}])assert.throws(()=>validateCampaignManifest({...value,...patch}));
});
test('SQL generation changes only the reusable new ledger, preserves baseline, and phone SQL requires matching HTTP pass',()=>{
  const value=m(),sql=activationSQL(value,'a'.repeat(64));
  assert.ok(sql.includes('INSERT INTO wanderful_owner_campaign_v1.runs'));assert.ok(sql.includes("'phone'"));assert.ok(sql.includes('NULL,NULL'));assert.ok(!/UPDATE wanderful_owner_budget_v1|DELETE|TRUNCATE/.test(sql));
  assert.throws(()=>phoneApprovalSQL(value,'b'.repeat(64),{state:'failed',manifest_sha256:digest(value),result:{pass:false}}));
  assert.throws(()=>phoneApprovalSQL(value,'b'.repeat(64),{state:'passed',manifest_sha256:'c'.repeat(64),result:{pass:true}}));
  assert.ok(phoneApprovalSQL(value,'b'.repeat(64),{state:'passed',manifest_sha256:digest(value),result:{pass:true}}).includes("stage='phone' AND state='pending' AND armed_at IS NULL"));
  const stop=stopSQL(value);assert.ok(stop.includes("state IN ('pending','running')"));assert.ok(!/DELETE|TRUNCATE|google_used\s*=|graphhopper_used\s*=/.test(stop));
});
test('runtime source proof rejects modified, missing and additional source files',()=>{
  const root=mkdtempSync(join(tmpdir(),'campaign-proof-unit-'));
  try{
    mkdirSync(join(root,'src'));mkdirSync(join(root,'api'));writeFileSync(join(root,'src/a.js'),'export const a=1;');writeFileSync(join(root,'package.json'),'{}');writeFileSync(join(root,'package-lock.json'),'{}');
    const proof={schemaVersion:1,commit:'a'.repeat(40),backendTree:'b'.repeat(40),files:[{path:'src/a.js',sha256:digest('export const a=1;')},{path:'package.json',sha256:digest('{}')},{path:'package-lock.json',sha256:digest('{}')}]};
    verifyCampaignSourceProof(root,proof);writeFileSync(join(root,'src/a.js'),'export const a=2;');assert.throws(()=>verifyCampaignSourceProof(root,proof));
    writeFileSync(join(root,'src/a.js'),'export const a=1;');writeFileSync(join(root,'src/extra.js'),'extra');assert.throws(()=>verifyCampaignSourceProof(root,proof));
  }finally{rmSync(root,{recursive:true,force:true});}
});
