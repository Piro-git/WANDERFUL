import {readFileSync,writeFileSync} from 'node:fs';
import {replayCampaignCapture} from '../src/ownerAccess/campaignReplay.js';
try{
  const [input,output]=process.argv.slice(2);if(!input||!output||process.argv.length!==4)throw Error();
  const saved=JSON.parse(readFileSync(input));if(!Array.isArray(saved.capture))throw Error();
  const result={...await replayCampaignCapture(saved.capture),originalState:['pending','running','passed','failed','unknown'].includes(saved.state)?saved.state:'unclassified',originalPass:saved.result?.pass===true};
  writeFileSync(output,JSON.stringify(result,null,2)+'\n',{flag:'wx',mode:0o600});process.stdout.write('offline_replay_complete_no_provider_calls\n');
}catch{process.stderr.write('campaign_replay_unavailable\n');process.exitCode=1;}
