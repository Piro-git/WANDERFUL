import {randomUUID} from 'node:crypto';
import {mkdirSync,readFileSync,writeFileSync} from 'node:fs';
import {dirname,join,resolve} from 'node:path';
import {fileURLToPath} from 'node:url';
import {engineReport,loadEngineCases,overpassRecording,runEngineBench,selectEngineCases,summarizeEngine} from '../evaluation/engineBench/engineBench.js';

// Usage (from backend/):
//   node scripts/run-engine-bench.js --graphhopper-key-file <file> [--case id]... [--overpass record|replay|live]
//   node scripts/run-engine-bench.js --remote <PersonalTest.xcconfig> [same options]
//        [--label "after change"] [--baseline path/to/summary.json] [--output dir]
// Runs THIS checkout's engine. --graphhopper-key-file reads a GraphHopper key from a local
// file (never printed); --remote sends only the route calls through the deployed backend's
// personal test lane (its /api/route), which counts against that lane's daily route cap.
// Overpass answers are stored per case in evaluation/engineBench/overpass/ (gitignored):
// "record" (default) reuses stored answers and stores new ones, "replay" stays offline.
const backend=resolve(dirname(fileURLToPath(import.meta.url)),'..');
const options={ids:[],overpass:'record'};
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
  else if(a==='--overpass'&&['record','replay','live'].includes(v)){options.overpass=v;i++;}
  else {process.stderr.write(`unknown argument: ${a}\n`);process.exit(2);}
}
if(Boolean(options.keyFile)===Boolean(options.remote)){process.stderr.write('choose exactly one of --graphhopper-key-file <file> or --remote <xcconfig>\n');process.exit(2);}
const cases=selectEngineCases(loadEngineCases(options.cases??join(backend,'evaluation/engineBench/cases.json')),options);
if(!cases.length){process.stderr.write('no cases selected\n');process.exit(2);}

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
const direct=provider;
provider={route:async(request,options)=>{
  for(let attempt=0;;attempt++) {
    try{return await direct.route(request,options);}
    catch(error){if(error?.code!=='routing_rate_limited'||attempt>=4||options?.signal?.aborted)throw error;
      process.stdout.write('  (rate limited, waiting 30 s)\n');await new Promise(r=>setTimeout(r,30000));}
  }
}};
const {withOverpassFailover}=await import('../src/dynamicResearch/composition.js');
const userAgent='Wanderful-engine-bench/0.1 (https://github.com/Piro-git/WANDERFUL)';
const live=withOverpassFailover(globalThis.fetch);
const directory=join(backend,'evaluation/engineBench/overpass');
const startedAt=new Date().toISOString();
process.stdout.write(`running ${cases.length} cases (Overpass ${options.overpass})\n`);
const results=await runEngineBench(cases,{provider,userAgent,
  recordingFor:c=>overpassRecording({directory,caseId:c.id,mode:options.overpass,fetchImpl:live}),
  onResult:r=>process.stdout.write(`  ${r.id}: ${r.state}${r.reasonCode?` (${r.reasonCode})`:''}${r.distanceKm?` ${r.distanceKm} km`:''}`+
    `${r.streetShare!==null?`, streets ${Math.round(r.streetShare*100)} %`:''}${r.backtrackingRatio!==null?`, retraced ${Math.round(r.backtrackingRatio*100)} %`:''}`+
    `${r.legRepaired?', leg repaired':''}${r.loopExtended?', extended':''}, ${r.routeCalls} calls, Overpass ${r.lookups.overpass}/${r.lookups.access}/${r.lookups.nearby}\n`)});
const summary=summarizeEngine(results,{label:options.label??null,startedAt});
const baseline=options.baseline?JSON.parse(readFileSync(options.baseline,'utf8')):null;
const output=options.output??join(backend,'evaluation/engineBench/results',startedAt.replace(/[:.]/g,'-'));
mkdirSync(output,{recursive:true});
writeFileSync(join(output,'summary.json'),JSON.stringify(summary,null,2)+'\n');
writeFileSync(join(output,'results.json'),JSON.stringify(results,null,2)+'\n');
writeFileSync(join(output,'report.md'),engineReport(summary,results,{baseline}));
process.stdout.write(`wrote ${output}\n`);
