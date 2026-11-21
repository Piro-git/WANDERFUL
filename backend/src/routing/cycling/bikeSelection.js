import {bikeCharacter} from './bikeCharacter.js';
import {DEFAULT_BIKE_TYPE,bikeTypeFromPrompt} from './bikeType.js';

// Selection among accepted cycling candidates (docs/BIKE_ROUTE_ENGINE_V1.md, sections 6 and 7).
// The free GraphHopper plan routes every bike type with the same `bike` profile, so the bike
// type acts here: a measured weakness earns one more distinct candidate, and a materially
// better candidate replaces the kept one. An accepted route is never discarded. Thresholds are
// selection heuristics over OpenStreetMap measurements, never claims about a route.
export const BIKE_SELECTION=Object.freeze({
  // Road bikes: any unpaved or cobbled metres beyond this share make the ride a weak match.
  roadSurfaceLoss:0.03,
  // Gravel: at least this share on firm unpaved ways, and loose ground below the second value.
  gravelFirmMinimum:0.25,gravelLooseMaximum:0.15,
  // Touring: loose ground (dirt, grass, sand, mud) above this share is a weak match.
  touringLooseMaximum:0.1,
  trafficMaximum:0.25,pushMaximum:0.05,repeatMaximum:0.25,
  // "Easy", "flat" or a family ride: steeper average climb than this is a weak match.
  gentleClimbPerKm:15,
  steps:{surface:0.02,traffic:0.05,push:0.02,repeat:0.05,climb:5,deviation:0.05}
});

const known=value=>Number.isFinite(value)?value:null;
const sum=(...values)=>values.every(v=>v!==null)?values.reduce((a,b)=>a+b,0):null;

// Clients that do not forward intent.bikeType yet still send the prompt, so its words decide.
export function bikeTypeOf(request) {
  return request?.intent?.bikeType??bikeTypeFromPrompt(request?.prompt)??DEFAULT_BIKE_TYPE;
}

const wantsGentle=request=>request.intent?.difficulty==='easy'||
  [...(request.preferences?.avoidFeatures??[]),...(request.constraints?.hardAvoidances??[])].some(f=>/^steep\s?climbs$/i.test(String(f).trim()))||
  (request.understanding?.companions??[]).some(c=>['children','seniors','stroller','wheelchair'].includes(c));

/**
 * How far the measured surface is from what the bike type wants: 0 is a perfect match,
 * larger is worse. Unknown surface never counts as a match or as a miss.
 */
export function surfaceLoss(character,bikeType) {
  if(!character)return null;
  const firm=known(character.firmUnpavedShare),loose=known(character.looseUnpavedShare),cobble=known(character.cobblestoneShare);
  if(bikeType==='road')return sum(firm,loose,cobble);
  if(bikeType==='gravel')return loose===null||firm===null?null:loose+Math.max(0,0.4-firm);
  if(bikeType==='mtb')return null;
  return loose===null?null:loose+(cobble??0)*0.5;
}

export function bikeRouteCharacter(measured,request) {
  const bikeType=bikeTypeOf(request);
  const character=bikeCharacter(measured?.path);
  const meters=known(measured?.statistics?.distanceMeters),target=known(request.intent?.targetDistanceKm);
  return {kind:'bike',bikeType,
    surface:surfaceLoss(character,bikeType),
    firmUnpaved:known(character?.firmUnpavedShare),loose:known(character?.looseUnpavedShare),
    traffic:known(character?.trafficShare),push:known(character?.pushShare),
    repeat:known(measured?.metrics?.backtrackingRatio),
    climb:wantsGentle(request)?known(character?.climbPerKm):null,
    deviation:target>0&&meters!==null?Math.abs(meters-target*1000)/(target*1000):null};
}

export function bikeWeaknesses(c) {
  const s=BIKE_SELECTION,out=[];
  if(c.bikeType==='road'&&c.surface!==null&&c.surface>s.roadSurfaceLoss)out.push('surface');
  if(c.bikeType==='gravel'&&((c.firmUnpaved!==null&&c.firmUnpaved<s.gravelFirmMinimum)||(c.loose!==null&&c.loose>s.gravelLooseMaximum)))out.push('surface');
  if(c.bikeType==='touring'&&c.loose!==null&&c.loose>s.touringLooseMaximum)out.push('surface');
  if(c.traffic!==null&&c.traffic>s.trafficMaximum)out.push('traffic');
  if(c.push!==null&&c.push>s.pushMaximum)out.push('push');
  if(c.climb!==null&&c.climb>s.gentleClimbPerKm)out.push('steep');
  if(c.repeat!==null&&c.repeat>s.repeatMaximum)out.push('repeat');
  return out;
}

// The order in which riders of each type feel the difference.
const ORDER=Object.freeze({
  road:['surface','traffic','climb','repeat','deviation'],
  gravel:['surface','traffic','push','repeat','deviation'],
  touring:['climb','traffic','push','surface','repeat','deviation'],
  mtb:['push','repeat','traffic','deviation']
});

/** True when a is materially better than b, compared in fixed steps; unknown is never a difference. */
export function betterBikeCharacter(a,b) {
  for(const key of ORDER[a.bikeType]??ORDER.touring) {
    if(a[key]===null||b[key]===null)continue;
    const step=BIKE_SELECTION.steps[key];
    const x=Math.floor(a[key]/step+1e-9),y=Math.floor(b[key]/step+1e-9);
    if(x!==y)return x<y;
  }
  return false;
}

// A circuit measured only because the kept ride retraces itself replaces it for a clear drop in
// retraced share, and only when nothing else a rider feels gets worse by more than one step.
export const REPEAT_REPAIR=Object.freeze({minimumGain:0.1});
export function lessRepeatedBikeCharacter(a,b) {
  if(a.kind!=='bike'||b.kind!=='bike'||a.repeat===null||b.repeat===null)return false;
  if(b.repeat-a.repeat<REPEAT_REPAIR.minimumGain-1e-9)return false;
  for(const key of ['surface','traffic','push','climb']) {
    if(a[key]===null||b[key]===null)continue;
    if(a[key]>b[key]+BIKE_SELECTION.steps[key]+1e-9)return false;
  }
  return true;
}
