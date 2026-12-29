import {watersideArchive,woodlandArchive} from './junctionArchive.js';

const SIDE=500,ROW=63,PLANE=SIDE*ROW,COLUMNS=7200;

// Sampled woodland or waterside from published map tiles. A tile holds one bit per 0.0001
// degree, the precision route samples are rounded to, and a second plane for
// points the source could not answer. A missing tile, an uncovered point or an
// incomplete area returns null. It is never reported as "no woodland".
export const woodlandTiles=options=>sampled(woodlandArchive(options));
export const watersideTiles=options=>sampled(watersideArchive(options));
function sampled(read) {
  if(!read)return undefined;
  return async(groups,_now,signal)=>{
    const points=groups.map(group=>group.map(key=>{
      const [latitude,longitude]=key.split(',').map(Number);
      return {latitude,longitude};
    }));
    const tiles=new Map();
    for(const {id,raw} of await read({anchors:points.flat(),radius:1,signal})) {
      if(raw.length!==PLANE&&raw.length!==2*PLANE)return null;
      // Neighbouring regions can both hold a border tile.
      tiles.set(id,[...tiles.get(id)??[],raw]);
    }
    const shares=[];
    for(const group of points) {
      let hits=0;
      for(const {latitude,longitude} of group) {
        const row=Math.round((latitude+90)*10000),column=Math.round((longitude+180)*10000)%(COLUMNS*SIDE);
        const at=(row%SIDE)*ROW+(column%SIDE>>3),bit=1<<(column%SIDE&7);
        const known=tiles.get(Math.floor(row/SIDE)*COLUMNS+Math.floor(column/SIDE))
          ?.filter(raw=>raw.length===PLANE||raw[PLANE+at]&bit);
        if(!known?.length)return null;
        if(known.some(raw=>raw[at]&bit))hits++;
      }
      shares.push(hits/group.length);
    }
    return shares;
  };
}
