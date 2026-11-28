import {createHash,randomUUID} from 'node:crypto';
import {existsSync,mkdirSync,readFileSync,renameSync,writeFileSync} from 'node:fs';
import {dirname,join,resolve} from 'node:path';
import {fileURLToPath} from 'node:url';
import {engineReport,engineRequest,loadEngineCases,overpassRecording,runEngineBench,selectEngineCases,summarizeEngine} from '../evaluation/engineBench/engineBench.js';

// Usage (from backend/):
//   node scripts/run-engine-bench.js --graphhopper-key-file <file> [--case id]... [--overpass record|replay|live|off]
//   node scripts/run-engine-bench.js --remote <PersonalTest.xcconfig> [same options]
//        [--label "after change"] [--baseline path/to/summary.json] [--output dir]
//        [--suite world] [--region <region>]... [--resume <results dir>]
// Runs THIS checkout's engine. --graphhopper-key-file reads a GraphHopper key from a local
// file (never printed); --remote sends only the route calls through the deployed backend's
// personal test lane (its /api/route), which counts against that lane's daily route cap.
// Overpass answers are stored per case in evaluation/engineBench/overpass/ (gitignored):
// "record" (default) reuses stored answers and stores new ones, "replay" stays offline.
// --suite world runs cases-world.json (seven regions). --dry-run validates the selected requests.
// Sustained routing limits pause the run. --resume uses the checkpoint and the original options.
const backend=resolve(dirname(fileURLToPath(import.meta.url)),'..');
const options={ids:[],regions:[],overpass:'record'};
const args=process.argv.slice(2);
for(let i=0;i<args.length;i++) {
  const a=args[i],v=args[i+1];
  if(a==='--graphhopper-key-file'&&v){options.keyFile=resolve(v);i++;}
  else if(a==='--remote'&&v){options.remote=resolve(v);i++;}
  else if(a==='--case'&&v){options.ids.push(v);i++;}
  else if(a==='--limit'&&v){options.limit=Number(v);i++;}
  else if(a==='--label'&&v){options.label=v;i++;}
  else if(a==='--baseline'&&v){options.baseline=resolve(v);i++;}
  else if(a==='--output'&&v){options.output=resolve(v);i++;}
  else if(a==='--cases'&&v){options.cases=resolve(v);i++;}
  else if(a==='--suite'&&v==='world'){options.suite=v;i++;}
  else if(a==='--region'&&v){options.regions.push(v);i++;}
  else if(a==='--resume'&&v){options.resume=resolve(v);i++;}
  else if(a==='--overpass'&&['record','replay','live','off'].includes(v)){options.overpass=v;i++;}
  else if(a==='--dry-run')options.dryRun=true;
  else {process.stderr.write(`unknown argument: ${a}\n`);process.exit(2);}
}
function fail(message) {
  process.stderr.write(`${message}\n`);
  process.exit(2);
}

if(options.cases&&options.suite)fail('choose either --cases or --suite');
const defaultCases=options.suite==='world'?'cases-world.json':'cases.json';
let all;
try {
  all=selectEngineCases(loadEngineCases(options.cases??join(backend,'evaluation/engineBench',defaultCases)),options);
  all.forEach(engineRequest);
} catch(error) {
  fail(`invalid benchmark selection or case: ${error.message}`);
}
if(!all.length)fail('no cases selected');

const runSettings={
  casesSha256:createHash('sha256').update(JSON.stringify(all)).digest('hex'),
  overpass:options.overpass,
  provider:options.remote?'personal-test':'graphhopper'
};
const sameSettings=settings=>settings?.casesSha256===runSettings.casesSha256&&
  settings.overpass===runSettings.overpass&&settings.provider===runSettings.provider;
const ids=new Set(all.map(c=>c.id));
let checkpoint;
if(options.resume) {
  try{checkpoint=JSON.parse(readFileSync(join(options.resume,'checkpoint.json'),'utf8'));}
  catch{fail('resume requires a readable checkpoint.json from an earlier engine bench run');}
  if(checkpoint?.schemaVersion!==1||typeof checkpoint.startedAt!=='string'||!Array.isArray(checkpoint.results))
    fail('invalid engine bench checkpoint');
  if(!sameSettings(checkpoint.runSettings))fail('resume requires the original case selection, Overpass mode and provider mode');
  const previousIds=new Set(checkpoint.results.map(r=>r?.id));
  if(previousIds.size!==checkpoint.results.length||checkpoint.results.some(r=>!ids.has(r?.id)||
    !['routed','rejected','error'].includes(r.state)||!Number.isSafeInteger(r.routeCalls)||r.routeCalls<0))
    fail('invalid results in engine bench checkpoint');
}
if(options.dryRun) {
  process.stdout.write(`dry run ok: cases=${all.length}, regions=${new Set(all.map(c=>c.region).filter(Boolean)).size}\n`);
  process.exit(0);
}
if(Boolean(options.keyFile)===Boolean(options.remote))fail('choose exactly one of --graphhopper-key-file <file> or --remote <xcconfig>');

const baseline=options.baseline?JSON.parse(readFileSync(options.baseline,'utf8')):null;
if(baseline) {
  const baselineIds=Object.keys(baseline.perCase??{});
  if(baseline.unfinishedCases||baselineIds.length!==ids.size||
    baselineIds.some(id=>!ids.has(id)||!['routed','rejected'].includes(baseline.perCase[id]?.state))||
    (baseline.runSettings&&!sameSettings(baseline.runSettings)))fail('baseline requires the same complete case set and recorded benchmark settings');
}
const startedAt=checkpoint?.startedAt??new Date().toISOString();
const label=options.label??checkpoint?.label??null;
const output=options.output??options.resume??join(backend,'evaluation/engineBench/results',startedAt.replace(/[:.]/g,'-'));
const checkpointPath=join(output,'checkpoint.json');
if(output!==options.resume&&(existsSync(checkpointPath)||existsSync(join(output,'results.json'))))
  fail('output already contains benchmark results; choose a new directory or use --resume');

const byId=new Map((checkpoint?.results??[]).map(r=>[r.id,r]));
const cases=all.filter(c=>!byId.has(c.id)||byId.get(c.id).state==='error');
const resultsInOrder=()=>all.map(c=>byId.get(c.id)).filter(Boolean);
function writeResult(name,contents) {
  const path=join(output,name),temporary=`${path}.${randomUUID()}.tmp`;
  writeFileSync(temporary,contents);
  renameSync(temporary,path);
}
function saveCheckpoint() {
  writeResult('checkpoint.json',JSON.stringify({
    schemaVersion:1,startedAt,label,runSettings,results:resultsInOrder()
  },null,2)+'\n');
}

let provider;
if(options.keyFile) {
  const key=readFileSync(options.keyFile,'utf8').trim();
  if(!/^[A-Za-z0-9_-]{16,128}$/.test(key)){process.stderr.write('graphhopper key file does not hold a key (value is never printed)\n');process.exit(2);}
  const {createGraphHopperProvider}=await import('../src/routing/graphHopperProvider.js');
  provider=createGraphHopperProvider({env:{GRAPHHOPPER_API_KEY:key}});
  process.stdout.write('routing: GraphHopper with the local key\n');
} else {
  const {personalTestAccess}=await import('../evaluation/routeQualityBench/remote.js');
  let access;
  try{access=personalTestAccess(options.remote);}catch(error){process.stderr.write(`${error.message} (values are never printed)\n`);process.exit(2);}
  // The deployed /api/route forwards to GraphHopper with the server's key. It returns the
  // provider's simplified geometry; the engine asks GraphHopper for the unsimplified one,
  // so retraced shares can differ slightly from production.
  provider={route:async(request,{signal}={})=>{
    const response=await fetch(new URL('/api/route',access.origin),{method:'POST',redirect:'error',signal,
      headers:{'content-type':'application/json',accept:'application/json',authorization:`TrailMindRouteSession ${access.token}`,'x-trailmind-request-id':randomUUID()},
      body:JSON.stringify(request)});
    const payload=await response.json().catch(()=>null);
    if(!response.ok)throw Object.assign(new Error(payload?.error?.code??`http_${response.status}`),{code:payload?.error?.code??`http_${response.status}`});
    return payload;
  }};
  process.stdout.write(`routing: deployed ${new URL(access.origin).hostname} /api/route (personal test lane)\n`);
}

// Retry transient limits. A persistent 429/limit code does not tell us the quota window.
const direct=provider;
let providerLimited=false;
provider={route:async(request,options)=>{
  for(let attempt=0;;attempt++) {
    try{return await direct.route(request,options);}
    catch(error) {
      if(error?.code!=='routing_rate_limited'||options?.signal?.aborted)throw error;
      if(attempt>=4){providerLimited=true;throw error;}
      process.stdout.write('  (rate limited, waiting 30 s)\n');
      await new Promise(resolve=>setTimeout(resolve,30000));
    }
  }
}};
const {withOverpassFailover}=await import('../src/dynamicResearch/composition.js');
const userAgent='Wanderful-engine-bench/0.1 (https://github.com/Piro-git/WANDERFUL)';
const live=withOverpassFailover(globalThis.fetch);
const directory=join(backend,'evaluation/engineBench/overpass');
mkdirSync(output,{recursive:true});
saveCheckpoint();
process.stdout.write(`running ${cases.length} cases${checkpoint?` (${all.length-cases.length} kept from the resumed run)`:''} (Overpass ${options.overpass})\n`);
await runEngineBench(cases,{provider,userAgent,
  recordingFor:c=>overpassRecording({directory,caseId:c.id,mode:options.overpass,fetchImpl:live}),
  onResult:r=>{
    process.stdout.write(`  ${r.id}: ${r.state}${r.reasonCode?` (${r.reasonCode})`:''}${r.distanceKm?` ${r.distanceKm} km`:''}`+
      `${r.streetShare!==null?`, streets ${Math.round(r.streetShare*100)} %`:''}${r.backtrackingRatio!==null?`, retraced ${Math.round(r.backtrackingRatio*100)} %`:''}`+
      `${r.legRepaired?', leg repaired':''}${r.loopExtended?', extended':''}, ${r.routeCalls} calls, Overpass ${r.lookups.overpass}/${r.lookups.access}/${r.lookups.nearby}\n`);
    if(providerLimited)return;
    byId.set(r.id,r);
    saveCheckpoint();
  },
  stopAfter:()=>providerLimited});
const results=resultsInOrder();
const summary={...summarizeEngine(results,{label,startedAt,plannedCases:all.length}),runSettings};
if(providerLimited)process.stdout.write(`paused: routing provider is still rate limiting, ${summary.unfinishedCases} cases left. Resume with the original options and --resume <this results dir>.\n`);
writeResult('summary.json',JSON.stringify(summary,null,2)+'\n');
writeResult('results.json',JSON.stringify(results,null,2)+'\n');
writeResult('report.md',engineReport(summary,results,{baseline}));
process.stdout.write(`wrote ${output}\n`);
