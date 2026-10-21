import {readFileSync,readdirSync} from 'node:fs';
import {resolve,relative} from 'node:path';
import {digest} from './campaignManifest.js';
export function verifyCampaignSourceProof(root,proof){
  if(proof?.schemaVersion!==1||!Array.isArray(proof.files)||proof.files.length<1||proof.files.length>1000||
    !/^[a-f0-9]{40}$/.test(proof.commit)||!/^[a-f0-9]{40}$/.test(proof.backendTree))throw Error('campaign_source_unverified');
  const actual=[];
  const walk=dir=>{for(const e of readdirSync(resolve(root,dir),{withFileTypes:true})){
    if(e.isSymbolicLink())throw Error('campaign_source_unverified');
    if(e.isDirectory())walk(`${dir}/${e.name}`);else if(e.isFile())actual.push(`${dir}/${e.name}`);
  }};
  walk('src');walk('api');actual.push('package.json','package-lock.json');actual.sort();
  if(actual.join()!==proof.files.map(f=>f.path).sort().join())throw Error('campaign_source_unverified');
  for(const f of proof.files){
    if(!actual.includes(f.path)||! /^[a-f0-9]{64}$/.test(f.sha256)||relative(root,resolve(root,f.path)).startsWith('..')||
      digest(readFileSync(resolve(root,f.path)).toString('utf8'))!==f.sha256)throw Error('campaign_source_unverified');
  }
  return {commit:proof.commit,backendTree:proof.backendTree,proofSHA256:digest(proof)};
}
