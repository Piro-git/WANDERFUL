import {mkdirSync,readFileSync,writeFileSync} from 'node:fs';
import {dirname,join,resolve} from 'node:path';
import {fileURLToPath} from 'node:url';
import {compareSummaries,loadCases,markdownReport,researchRequest,runBench,selectCases,summarize} from '../evaluation/routeQualityBench/bench.js';

// Usage (from backend/):
//   node scripts/run-route-quality-bench.js --dry-run
//   node --env-file=.env scripts/run-route-quality-bench.js --live [--case id]... [--tag harz]... [--limit 5]
//   node scripts/run-route-quality-bench.js --remote <path to PersonalTest.xcconfig> [same selection options]
//        [--label "nach Toleranz"] [--baseline path/to/summary.json] [--research-mode web_and_map|mapped_places]
//        [--client-feature bike_stop_approach] (a response shape the app must opt in to)
// --live calls the real intent model, place sources and GraphHopper for every case: it costs
// provider quota. Keys are read from the environment and never printed or written.
// --remote sends the same requests to the deployed backend's personal test lane instead. That
// measures the DEPLOYED code, not this checkout, and counts against the lane's daily caps.
const backend=resolve(dirname(fileURLToPath(import.meta.url)),'..');
const options={ids:[],tags:[],live:false,dryRun:false,researchMode:'web_and_map',clientFeatures:[]};
const args=process.argv.slice(2);
for(let i=0;i<args.length;i++) {
  const a=args[i],v=args[i+1];
  if(a==='--live')options.live=true;
  else if(a==='--remote'&&v){options.remote=resolve(v);i++;}
  else if(a==='--dry-run')options.dryRun=true;
  else if(a==='--case'&&v){options.ids.push(v);i++;}
  else if(a==='--tag'&&v){options.tags.push(v);i++;}
  else if(a==='--limit'&&v){options.limit=Number(v);i++;}
  else if(a==='--label'&&v){options.label=v;i++;}
  else if(a==='--baseline'&&v){options.baseline=resolve(v);i++;}
  else if(a==='--output'&&v){options.output=resolve(v);i++;}
  else if(a==='--cases'&&v){options.cases=resolve(v);i++;}
  else if(a==='--client-feature'&&v){options.clientFeatures.push(v);i++;}
  else if(a==='--research-mode'&&['web_and_map','mapped_places'].includes(v)){options.researchMode=v;i++;}
  else {process.stderr.write(`unknown argument: ${a}\n`);process.exit(2);}
}
if([options.live,options.dryRun,Boolean(options.remote)].filter(Boolean).length!==1){process.stderr.write('choose exactly one of --live, --remote <xcconfig> or --dry-run\n');process.exit(2);}

const cases=selectCases(loadCases(options.cases??join(backend,'evaluation/routeQualityBench/cases.json')),options);
if(!cases.length){process.stderr.write('no cases selected\n');process.exit(2);}

if(options.dryRun) {
  // Offline: the case file and the request shape, with each case's own expectations as the intent.
  for(const c of cases) {
    const e=c.expect;
    researchRequest(c,{routeType:e.routeType??null,activityType:e.activityType??'hiking',startLocationQuery:c.id,targetDistanceKm:e.targetDistanceKm??null,
      targetDurationMinutes:e.targetDurationMinutes??null,difficulty:e.difficulty??null,desiredFeatures:[],avoidFeatures:[],
      understanding:{mustVisitPlaces:e.mustVisitPlaces??[],companions:e.companions??[],wishes:[],wishKinds:e.wishKinds??[],
        requiredWishKinds:e.requiredWishKinds??[],maximumDistanceKm:e.maximumDistanceKm??null,maximumElevationGainMeters:e.maximumElevationGainMeters??null}},
      {researchMode:options.researchMode,clientFeatures:options.clientFeatures});
  }
  process.stdout.write(`dry run ok: ${cases.length} cases build valid research requests\n`);
  process.exit(0);
}

let clients;
if(options.remote) {
  const {personalTestAccess,remoteBenchClients}=await import('../evaluation/routeQualityBench/remote.js');
  let access;
  try{access=personalTestAccess(options.remote);}catch(error){process.stderr.write(`${error.message} (values are never printed)\n`);process.exit(2);}
  clients=remoteBenchClients(access);
  process.stdout.write(`target: deployed backend ${new URL(access.origin).hostname} (personal test lane)\n`);
} else {
  const missing=['GOOGLE_API_KEY','GRAPHHOPPER_API_KEY','DYNAMIC_RESEARCH_USER_AGENT'].filter(k=>!process.env[k]?.trim());
  if(missing.length){process.stderr.write(`missing environment: ${missing.join(', ')} (values are never printed)\n`);process.exit(2);}
  const env={...process.env,AI_PROVIDER:process.env.AI_PROVIDER??'google'};
  const [{parseIntentEndpoint},{planDynamicResearch},{createDynamicDependencies},{createGraphHopperProvider},{dynamicResearchExecutionLimits}]=await Promise.all([
    import('../src/parseIntent.js'),import('../src/dynamicResearch/planner.js'),import('../src/dynamicResearch/composition.js'),
    import('../src/routing/graphHopperProvider.js'),import('../src/operations/dynamicResearchBudget.js')]);
  const provider=createGraphHopperProvider({env});
  clients={parseIntent:input=>parseIntentEndpoint(input,{env}),
    // A fresh dependency set per case keeps request-local circuits and budgets independent.
    plan:(request,{signal})=>planDynamicResearch(request,createDynamicDependencies({env,provider,fetchImpl:globalThis.fetch,
      webResearchEnabled:request.researchMode==='web_and_map'}),{signal,limits:dynamicResearchExecutionLimits(env)})};
}
const startedAt=new Date().toISOString();
process.stdout.write(`running ${cases.length} cases sequentially (${options.researchMode})\n`);
const results=await runBench(cases,{researchMode:options.researchMode,clientFeatures:options.clientFeatures,...clients,
  onResult:r=>process.stdout.write(`  ${r.id}: ${r.state}${r.failureCode?` (${r.failureCode})`:''}${r.route?` ${r.route.distanceKm} km`:''} ${Math.round((r.elapsedMs??0)/1000)} s\n`)});

const summary=summarize(results,{label:options.label??(options.remote?'deployed backend':null),startedAt});
const baseline=options.baseline?JSON.parse(readFileSync(options.baseline,'utf8')):null;
const delta=baseline?compareSummaries(baseline,summary):null;
const directory=options.output??join(backend,'evaluation/routeQualityBench/results',startedAt.replace(/[:.]/g,'-'));
mkdirSync(directory,{recursive:true});
writeFileSync(join(directory,'summary.json'),JSON.stringify(summary,null,2)+'\n');
writeFileSync(join(directory,'results.json'),JSON.stringify(results,null,2)+'\n');
writeFileSync(join(directory,'report.md'),markdownReport(summary,results,{delta}));
process.stdout.write(`wrote ${directory}\n`);
