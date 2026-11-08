import {PLACE_COVERAGE_REGIONS} from './placeCoverageRegions.js';
import {validCoordinate} from './places.js';

// The self-hosted Supabase copy only holds the Geofabrik extracts listed in
// placeCoverageRegions.js. A search circle is checked against them by sampling
// its centre and two rings, grown by a margin so that rounding and the sample
// spacing never declare a border circle fully covered.
export const PLACE_COVERAGE_LIMITS=Object.freeze({marginMeters:1000,outerBearings:72,innerBearings:36});

const rings=PLACE_COVERAGE_REGIONS.flatMap(region=>region.rings.map(points=>({points,
  west:Math.min(...points.map(p=>p[0])),east:Math.max(...points.map(p=>p[0])),
  south:Math.min(...points.map(p=>p[1])),north:Math.max(...points.map(p=>p[1]))})));
export const PLACE_COVERAGE_REGION_NAMES=Object.freeze(PLACE_COVERAGE_REGIONS.map(region=>region.region));

function inRing({longitude:x,latitude:y},ring) {
  if(x<ring.west||x>ring.east||y<ring.south||y>ring.north)return false;
  let inside=false;
  for(let i=0,j=ring.points.length-1;i<ring.points.length;j=i++) {
    const [xi,yi]=ring.points[i],[xj,yj]=ring.points[j];
    if((yi>y)!==(yj>y)&&x<(xj-xi)*(y-yi)/(yj-yi)+xi)inside=!inside;
  }
  return inside;
}
export const coveredPoint=point=>rings.some(ring=>inRing(point,ring));

function destination(anchor,bearingDegrees,meters) {
  const rad=Math.PI/180,delta=meters/6371000,theta=bearingDegrees*rad,phi=anchor.latitude*rad,lambda=anchor.longitude*rad;
  const lat=Math.asin(Math.sin(phi)*Math.cos(delta)+Math.cos(phi)*Math.sin(delta)*Math.cos(theta));
  const lon=lambda+Math.atan2(Math.sin(theta)*Math.sin(delta)*Math.cos(phi),Math.cos(delta)-Math.sin(phi)*Math.sin(lat));
  return {latitude:lat/rad,longitude:((lon/rad+540)%360)-180};
}

// 'inside': the whole circle lies in the copy. 'outside': no sample does.
// 'partial': the circle crosses the copy's boundary.
export function placeCoverage({anchor,radiusMeters}) {
  if(!validCoordinate(anchor)||!Number.isFinite(radiusMeters)||radiusMeters<=0)throw new TypeError('invalid_place_evidence');
  const outer=radiusMeters+PLACE_COVERAGE_LIMITS.marginMeters;
  const samples=[anchor,
    ...Array.from({length:PLACE_COVERAGE_LIMITS.outerBearings},(_,i)=>destination(anchor,i*360/PLACE_COVERAGE_LIMITS.outerBearings,outer)),
    ...Array.from({length:PLACE_COVERAGE_LIMITS.innerBearings},(_,i)=>destination(anchor,i*360/PLACE_COVERAGE_LIMITS.innerBearings,outer/2))];
  const covered=samples.filter(coveredPoint).length;
  return covered===samples.length?'inside':covered===0?'outside':'partial';
}
