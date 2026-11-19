import {mkdirSync,readFileSync,writeFileSync} from 'node:fs';
import {dirname,join,resolve} from 'node:path';
import {fileURLToPath} from 'node:url';
import {createProbeClient,markdownReceipt,runProbe} from '../evaluation/bikeProviderCapabilities/probe.js';

// Usage (from backend/):
//   node scripts/probe-bike-provider-capabilities.js [--key-file <path>] [--output <dir>]
// Without --key-file the key comes from GRAPHHOPPER_API_KEY. The key is never printed or written.
// About 35 provider calls; they count against the GraphHopper plan.
const backend=resolve(dirname(fileURLToPath(import.meta.url)),'..');
const args=process.argv.slice(2),options={};
for(let i=0;i<args.length;i++) {
  if(args[i]==='--key-file'&&args[i+1])options.keyFile=resolve(args[++i]);
  else if(args[i]==='--output'&&args[i+1])options.output=resolve(args[++i]);
  else {process.stderr.write(`unknown argument: ${args[i]}\n`);process.exit(2);}
}
let apiKey=process.env.GRAPHHOPPER_API_KEY;
if(options.keyFile){try{apiKey=readFileSync(options.keyFile,'utf8');}catch{process.stderr.write('key file unreadable\n');process.exit(2);}}
let client;
try{client=createProbeClient({apiKey,baseUrl:process.env.GRAPHHOPPER_BASE_URL});}
catch{process.stderr.write('GraphHopper key missing (values are never printed)\n');process.exit(2);}

const startedAt=new Date().toISOString();
const result=await runProbe(client,{onStep:line=>process.stdout.write(`  ${line}\n`)});
const directory=options.output??join(backend,'evaluation/bikeProviderCapabilities/results',startedAt.replace(/[:.]/g,'-'));
mkdirSync(directory,{recursive:true});
writeFileSync(join(directory,'result.json'),JSON.stringify({startedAt,...result},null,2)+'\n');
writeFileSync(join(directory,'receipt.md'),markdownReceipt(result,{startedAt}));
process.stdout.write(`${result.providerCalls} provider calls; written to ${directory}\n`);
