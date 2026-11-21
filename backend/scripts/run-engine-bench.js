import {randomUUID} from 'node:crypto';
import {existsSync,mkdirSync,readFileSync,writeFileSync} from 'node:fs';
import {dirname,join,resolve} from 'node:path';
import {fileURLToPath} from 'node:url';
import {engineReport,loadEngineCases,overpassRecording,runEngineBench,selectEngineCases,summarizeEngine} from '../evaluation/engineBench/engineBench.js';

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
// --suite world runs cases-world.json (seven regions). When GraphHopper's daily credits run out,
// the run stops and keeps what it measured; --resume <results dir> continues it the next day.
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
  else if(a==='--suite'&&v==='world'){options.cases=join(backend,'evaluation/engineBench/cases-world.json');i++;}
  else if(a==='--region'&&v){options.regions.push(v);i++;}
  else if(a==='--resume'&&v){options.resume=resolve(v);i++;}
  else if(a==='--overpass'&&['record','replay','live','off'].includes(v)){options.overpass=v;i++;}
  else {process.stderr.write(`unknown argument: ${a}\n`);process.exit(2);}
}
if(Boolean(options.keyFile)===Boolean(options.remote)){process.stderr.write('choose exactly one of --graphhopper-key-file <file> or --remote <xcconfig>\n');process.exit(2);}
const all=selectEngineCases(loadEngineCases(options.cases??join(backend,'evaluation/engineBench/cases.json')),options)
  .filter(c=>!options.regions.length||options.regions.includes(c.region));
// A resumed run keeps its measured cases and routes only the rest (cases that ended in an error again).
const previous=options.resume&&existsSync(join(options.resume,'results.json'))?JSON.parse(readFileSync(join(options.resume,'results.json'),'utf8')):[];
const done=new Map(previous.filter(r=>r.state!=='error').map(r=>[r.id,r]));
const cases=all.filter(c=>!done.has(c.id));
if(!all.length){process.stderr.write('no cases selected\n');process.exit(2);}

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

// GraphHopper's free plan also limits credits per minute: wait and retry a rate-limited call
// (bench only; production reports the limit).
// A call still limited after the retries means the daily credits are spent: the run stops
// after that case, and the case (possibly measured without its repair probes) is left for --resume.
const direct=provider;let exhausted=false;
provider={route:async(request,options)=>{
  for(let attempt=0;;attempt++) {
    try{return await direct.route(request,options);}
    catch(error){if(error?.code==='routing_rate_limited'&&attempt>=4)exhausted=true;
      if(error?.code!=='routing_rate_limited'||attempt>=4||options?.signal?.aborted)throw error;
      process.stdout.write('  (rate limited, waiting 30 s)\n');await new Promise(r=>setTimeout(r,30000));}
  }
}};
const {withOverpassFailover}=await import('../src/dynamicResearch/composition.js');
const userAgent='Wanderful-engine-bench/0.1 (https://github.com/Piro-git/WANDERFUL)';
const live=withOverpassFailover(globalThis.fetch);
const directory=join(backend,'evaluation/engineBench/overpass');
const previousSummary=options.resume&&existsSync(join(options.resume,'summary.json'))?JSON.parse(readFileSync(join(options.resume,'summary.json'),'utf8')):null;
const startedAt=previousSummary?.startedAt??new Date().toISOString();
process.stdout.write(`running ${cases.length} cases${done.size?` (${done.size} kept from the resumed run)`:''} (Overpass ${options.overpass})\n`);
const measured=await runEngineBench(cases,{provider,userAgent,
  recordingFor:c=>overpassRecording({directory,caseId:c.id,mode:options.overpass,fetchImpl:live}),
  onResult:r=>process.stdout.write(`  ${r.id}: ${r.state}${r.reasonCode?` (${r.reasonCode})`:''}${r.distanceKm?` ${r.distanceKm} km`:''}`+
    `${r.streetShare!==null?`, streets ${Math.round(r.streetShare*100)} %`:''}${r.backtrackingRatio!==null?`, retraced ${Math.round(r.backtrackingRatio*100)} %`:''}`+
    `${r.legRepaired?', leg repaired':''}${r.loopExtended?', extended':''}, ${r.routeCalls} calls, Overpass ${r.lookups.overpass}/${r.lookups.access}/${r.lookups.nearby}\n`),
  stopAfter:()=>exhausted});
const fresh=new Map((exhausted?measured.slice(0,-1):measured).map(r=>[r.id,r]));
// Results in suite order; a case cut off by the daily limit is left for --resume.
const results=all.map(c=>fresh.get(c.id)??done.get(c.id)).filter(Boolean);
const missing=all.length-results.length;
if(exhausted)process.stdout.write(`stopped: GraphHopper's daily credits ran out, ${missing} cases left. Continue with --resume <this results dir>\n`);
const summary={...summarizeEngine(results,{label:options.label??previousSummary?.label??null,startedAt}),...(missing?{unfinishedCases:missing}:{})};
const baseline=options.baseline?JSON.parse(readFileSync(options.baseline,'utf8')):null;
const output=options.output??options.resume??join(backend,'evaluation/engineBench/results',startedAt.replace(/[:.]/g,'-'));
mkdirSync(output,{recursive:true});
writeFileSync(join(output,'summary.json'),JSON.stringify(summary,null,2)+'\n');
writeFileSync(join(output,'results.json'),JSON.stringify(results,null,2)+'\n');
writeFileSync(join(output,'report.md'),engineReport(summary,results,{baseline}));
process.stdout.write(`wrote ${output}\n`);
