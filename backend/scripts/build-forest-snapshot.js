import {readFile,writeFile} from 'node:fs/promises';
import {indexForest} from '../src/dynamicResearch/forestSnapshot.js';

const [input,output,snapshot,...bounds]=process.argv.slice(2);
if(!input||!output||bounds.length!==4||bounds.some(s=>!s.trim()))
  throw Error('Expected polygon GeoJSON, output, source timestamp and west south east north');
const {type,features}=JSON.parse(await readFile(input,'utf8'));
const data={type,snapshot,coverage:bounds.map(Number),features:features
  .filter(({properties:p})=>p?.area!=='no'&&(p?.landuse==='forest'||p?.natural==='wood'))
  .map(({geometry,properties:p})=>({geometry,properties:p.landuse==='forest'?{landuse:'forest'}:{natural:'wood'}}))};
indexForest(data);
const bytes=Buffer.from(JSON.stringify(data));
if(bytes.length>12*1024*1024)throw Error('Use a smaller forest region');
await writeFile(output,bytes,{flag:'wx'});
console.log('Mapped woodland features',data.features.length);
