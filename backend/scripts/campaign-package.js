import {execFileSync} from 'node:child_process';
import {readFileSync,writeFileSync,readdirSync,mkdirSync} from 'node:fs';
import {resolve} from 'node:path';
import {fileURLToPath,pathToFileURL} from 'node:url';
import {digest,canonicalJSON,validateCampaignManifest,CAMPAIGN_CONFIGURATION} from '../src/ownerAccess/campaignManifest.js';
import {verifyCampaignSourceProof} from '../src/ownerAccess/campaignSourceProof.js';
import {validateDynamicRequest} from '../src/dynamicResearch/contract.js';
const root=fileURLToPath(new URL('../',import.meta.url));
const quote=s=>"'"+s.replaceAll("'","''")+"'";
export function buildSourceProof(backendRoot=root){
  const git=(...args)=>execFileSync('git',args,{cwd:backendRoot,encoding:'utf8'}).trim();
  if(git('status','--porcelain'))throw Error('campaign_source_not_committed');
  const paths=[],walk=dir=>{for(const e of readdirSync(resolve(backendRoot,dir),{withFileTypes:true})){
    if(e.isSymbolicLink())throw Error('campaign_source_unverified');
    if(e.isDirectory())walk(`${dir}/${e.name}`);else if(e.isFile())paths.push(`${dir}/${e.name}`);
  }};walk('src');walk('api');paths.push('package.json','package-lock.json');
  const proof={schemaVersion:1,commit:git('rev-parse','HEAD'),backendTree:git('rev-parse','HEAD:backend'),files:paths.sort().map(path=>({path,sha256:digest(readFileSync(resolve(backendRoot,path),'utf8'))}))};
  verifyCampaignSourceProof(backendRoot,proof);return proof;
}
export function activationSQL(manifest,approvalSHA256){
  const m=validateCampaignManifest(manifest);if(!/^[a-f0-9]{64}$/.test(approvalSHA256))throw Error('fresh_approval_reference_required');
  return `BEGIN;\nSELECT pg_advisory_xact_lock(78261642489301);\nDO $$ BEGIN\nIF (SELECT count(*) FROM wanderful_owner_budget_v1.route_acceptance)<>${m.baseline.rows} OR (SELECT coalesce(sum(google_used),0) FROM wanderful_owner_budget_v1.route_acceptance)<>${m.baseline.google} OR (SELECT coalesce(sum(graphhopper_used),0) FROM wanderful_owner_budget_v1.route_acceptance)<>${m.baseline.graphhopper} THEN RAISE EXCEPTION 'Spent baseline changed'; END IF;\nIF ${quote(m.expiresAt)}::timestamptz<=clock_timestamp()+interval '6 minutes' OR ${quote(m.expiresAt)}::timestamptz>clock_timestamp()+interval '30 minutes' THEN RAISE EXCEPTION 'Fresh reviewed window required'; END IF;\nEND $$;\nINSERT INTO wanderful_owner_campaign_v1.runs(campaign_id,stage,manifest_sha256,manifest,key_id,expires_at,approval_sha256,armed_at) VALUES\n(${quote(m.campaignId)},'http',${quote(digest(m))},${quote(canonicalJSON(m))}::jsonb,${quote(m.keyId)},${quote(m.expiresAt)},${quote(approvalSHA256)},clock_timestamp()),\n(${quote(m.campaignId)},'phone',${quote(digest(m))},${quote(canonicalJSON(m))}::jsonb,${quote(m.keyId)},${quote(m.expiresAt)},NULL,NULL);\nCOMMIT;\n`;
}
export function phoneApprovalSQL(manifest,reviewSHA256,httpResult){
  const m=validateCampaignManifest(manifest);if(!/^[a-f0-9]{64}$/.test(reviewSHA256)||httpResult?.state!=='passed'||httpResult.manifest_sha256!==digest(m)||httpResult.result?.pass!==true)throw Error('reviewed_http_pass_required');
  return `BEGIN;\nSELECT pg_advisory_xact_lock(78261642489301);\nDO $$ BEGIN\nIF NOT EXISTS(SELECT 1 FROM wanderful_owner_campaign_v1.runs WHERE campaign_id=${quote(m.campaignId)} AND stage='http' AND manifest_sha256=${quote(digest(m))} AND state='passed' AND result=${quote(canonicalJSON(httpResult.result))}::jsonb) THEN RAISE EXCEPTION 'HTTP receipt changed'; END IF;\nIF NOT EXISTS(SELECT 1 FROM wanderful_owner_campaign_v1.runs WHERE campaign_id=${quote(m.campaignId)} AND stage='phone' AND state='pending' AND armed_at IS NULL AND expires_at>clock_timestamp()+interval '180 seconds') THEN RAISE EXCEPTION 'Phone already claimed or window unavailable'; END IF;\nEND $$;\nUPDATE wanderful_owner_campaign_v1.runs SET armed_at=clock_timestamp(),approval_sha256=${quote(reviewSHA256)} WHERE campaign_id=${quote(m.campaignId)} AND stage='phone' AND state='pending' AND armed_at IS NULL AND expires_at>clock_timestamp()+interval '180 seconds';\nCOMMIT;\n`;
}
export function readbackSQL(manifest){const m=validateCampaignManifest(manifest);return `SELECT json_agg(r ORDER BY stage) FROM wanderful_owner_campaign_v1.runs r WHERE campaign_id=${quote(m.campaignId)};\n`;}
export function stopSQL(manifest){const m=validateCampaignManifest(manifest);return `BEGIN;\nSELECT pg_advisory_xact_lock(78261642489301);\nUPDATE wanderful_owner_campaign_v1.runs SET state=CASE WHEN state='running' THEN 'unknown' ELSE 'failed' END,finished_at=clock_timestamp(),result='{"pass":false,"reason":"operator_stopped"}'::jsonb WHERE campaign_id=${quote(m.campaignId)} AND manifest_sha256=${quote(digest(m))} AND state IN ('pending','running');\nCOMMIT;\n`;}
export function sealPackage(seed,proof,intent,plan){
  validateDynamicRequest(plan);
  if(typeof intent.prompt!=='string'||intent.prompt!==plan.prompt||intent.locale!==plan.locale||Object.keys(intent).some(k=>!['prompt','locale','userLocationHint'].includes(k)))throw Error('campaign_input_mismatch');
  const identity=verifyCampaignSourceProof(root,proof);
  // PLAN is a native-encoder dry-run boundary, not a predicted live request.
  // Actual live intent/geocoding produces the one plan hash inside admission.
  return validateCampaignManifest({...seed,schemaVersion:2,source:identity,configurationSHA256:digest(CAMPAIGN_CONFIGURATION),input:{intentSHA256:digest(intent),promptSHA256:digest(intent.prompt),locale:intent.locale,constraintsSHA256:digest(plan.constraints)}});
}
if(process.argv[1]&&import.meta.url===pathToFileURL(process.argv[1]).href){
  try{
    const [command,...args]=process.argv.slice(2),json=p=>JSON.parse(readFileSync(p,'utf8'));
    if(command==='proof'&&args.length===0){const proof=buildSourceProof();writeFileSync(resolve(root,'.campaign-source-proof.json'),JSON.stringify(proof,null,2)+'\n',{mode:0o600});process.stdout.write(JSON.stringify({source:verifyCampaignSourceProof(root,proof)})+'\n');}
    else if(command==='seal'&&args.length===6){
      const [seedFile,intentFile,planFile,proofFile,approvalSHA,out]=args;
      const m=sealPackage(json(seedFile),json(proofFile),json(intentFile),json(planFile));
      if(Date.parse(m.expiresAt)<=Date.now()||Date.parse(m.expiresAt)>Date.now()+1800000)throw Error('fresh_window_required');
      mkdirSync(out,{recursive:false,mode:0o700});
      for(const [file,value] of [['manifest.json',canonicalJSON(m)+'\n'],['activate-http.sql',activationSQL(m,approvalSHA)],['readback.sql',readbackSQL(m)],['stop.sql',stopSQL(m)]])writeFileSync(resolve(out,file),value,{flag:'wx',mode:0o600});
      process.stdout.write(JSON.stringify({manifestSHA256:digest(m),activationSHA256:digest(readFileSync(resolve(out,'activate-http.sql'),'utf8')),schemaSHA256:digest(readFileSync(resolve(root,'src/ownerAccess/campaignLedger.sql'),'utf8'))})+'\n');
    }else if(command==='phone-sql'&&args.length===4){const [manifestFile,reviewSHA,httpFile,out]=args;writeFileSync(out,phoneApprovalSQL(json(manifestFile),reviewSHA,json(httpFile)),{flag:'wx',mode:0o600});process.stdout.write(JSON.stringify({phoneSQLSHA256:digest(readFileSync(out,'utf8'))})+'\n');}
    else throw Error('usage: campaign-package proof | seal SEED INTENT PLAN PROOF FRESH_APPROVAL_SHA OUTDIR | phone-sql MANIFEST ROOT_REVIEW_SHA HTTP_RECEIPT OUTPUT');
  }catch{process.stderr.write('campaign_package_not_prepared\n');process.exitCode=1;}
}
