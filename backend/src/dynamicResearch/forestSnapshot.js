import {open} from 'node:fs/promises';
import {isAbsolute} from 'node:path';
import {ACCESS_LIMITS} from './access.js';

const valid=([x,y])=>Number.isFinite(x)&&Math.abs(x)<=180&&Number.isFinite(y)&&Math.abs(y)<=90;
const inside=([x,y],[west,south,east,north])=>x>=west&&x<=east&&y>=south&&y<=north;
function inRing([x,y],ring) {
  let hit=false;
  for(let i=0,j=ring.length-1;i<ring.length;j=i++) {
    const [a,b]=ring[i],[c,d]=ring[j];
    if((b>y)!==(d>y)&&x<(c-a)*(y-b)/(d-b)+a)hit=!hit;
  }
  return hit;
}

// Coverage is an explicitly supplied interior rectangle, never inferred
// from the outermost wood. Missing coverage invalidates the whole batch.
export function indexForest({type,features,coverage,snapshot}) {
  if(type!=='FeatureCollection'||!Array.isArray(features)||!Array.isArray(coverage)||coverage.length!==4||
    !valid(coverage)||!valid(coverage.slice(2))||coverage[0]>=coverage[2]||coverage[1]>=coverage[3]||
    typeof snapshot!=='string'||!Number.isFinite(Date.parse(snapshot)))throw Error('invalid_forest_snapshot');
  const polygons=[];
  for(const {properties:p,geometry:g} of features) {
    if(p?.area==='no'||(p?.landuse!=='forest'&&p?.natural!=='wood'))continue;
    if(!['Polygon','MultiPolygon'].includes(g?.type))throw Error('invalid_forest_geometry');
    for(const rings of g.type==='Polygon'?[g.coordinates]:g.coordinates) {
      if(!Array.isArray(rings)||!rings.length)throw Error('invalid_forest_polygon');
      let west=180,east=-180,south=90,north=-90;
      for(const ring of rings) {
        if(!Array.isArray(ring)||ring.length<4||ring[0][0]!==ring.at(-1)[0]||ring[0][1]!==ring.at(-1)[1])
          throw Error('invalid_forest_ring');
        for(const point of ring) {
          if(!Array.isArray(point)||!valid(point))throw Error('invalid_forest_point');
          west=Math.min(west,point[0]);east=Math.max(east,point[0]);
          south=Math.min(south,point[1]);north=Math.max(north,point[1]);
        }
      }
      if(east-west>=180||east===west||north===south)throw Error('invalid_forest_extent');
      polygons.push({bounds:[west,south,east,north],rings});
    }
  }
  if(!polygons.length)throw Error('empty_forest_snapshot');
  return {coverage,at:Date.parse(snapshot),contains:point=>polygons.some(({bounds,rings})=>
    inside(point,bounds)&&inRing(point,rings[0])&&!rings.slice(1).some(hole=>inRing(point,hole)))};
}

// One bounded operator-mounted extract. Cache only the checked public data.
let cached;
export function forestSnapshot(file) {
  if(!file||!isAbsolute(file))return;
  return async(groups,now,signal)=>{
    signal?.throwIfAborted();
    const handle=await open(file,'r');
    try {
      const stat=await handle.stat();
      if(!stat.isFile()||stat.size<1||stat.size>12*1024*1024)return null;
      const key=[file,stat.ino,stat.size,stat.mtimeMs].join(':');
      if(cached?.key!==key) {
        const bytes=Buffer.alloc(stat.size);
        if((await handle.read(bytes,0,bytes.length,0)).bytesRead!==bytes.length)return null;
        signal?.throwIfAborted();
        cached={key,...indexForest(JSON.parse(bytes))};
      }
      const age=now()-cached.at;
      if(age< -300000||age>ACCESS_LIMITS.snapshotAgeMs)return null;
      const points=groups.map(group=>group.map(key=>key.split(',').map(Number).reverse()));
      if(!points.every(group=>group.every(point=>inside(point,cached.coverage))))return null;
      return points.map(group=>group.filter(cached.contains).length/group.length);
    } finally {await handle.close();}
  };
}
