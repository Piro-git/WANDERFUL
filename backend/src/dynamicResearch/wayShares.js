import {distanceMeters} from './places.js';

// Measured way composition of one GraphHopper path, from its road_class and
// surface details. Shared by circuit selection and point-to-point alternatives.
export const STREET_CLASSES=new Set(['motorway','trunk','primary','secondary','tertiary','unclassified','residential','living_street','service','pedestrian','road']);

const NON_STREET_CLASSES = new Set(['path','track','footway','bridleway','steps','cycleway','platform','corridor']);
const PAVED = new Set(['paved','asphalt','concrete','paving_stones','cobblestone']);
const UNPAVED = new Set(['unpaved','compacted','fine_gravel','gravel','ground','dirt','grass','sand','wood']);

// Surface and road class can change at different vertices. Keep gaps unknown.
function surfacesByEdge(intervals, edgeCount) {
  const surfaces = new Array(edgeCount);
  let previousEnd = 0;
  for (const row of Array.isArray(intervals) ? intervals : []) {
    if (!Array.isArray(row)) return [];
    const [from,to,surface] = row;
    if (!Number.isInteger(from) || !Number.isInteger(to) || from < previousEnd || to <= from || to > edgeCount) return [];
    surfaces.fill(String(surface).toLowerCase(), from, to);
    previousEnd = to;
  }
  return surfaces;
}

// Surface coverage is independent of road classification. A provider may
// supply just one. Never count an unclassified stretch as unpaved.
export function measuredPavedShare(path) {
  const bounds=pavedBounds(path);
  return bounds&&bounds.min===bounds.max?bounds.min:null;
}

export function pavedBounds(path) {
  const points=path?.points?.coordinates;
  if(!Array.isArray(points)||points.length<2)return null;
  const surfaces=surfacesByEdge(path.details?.surface,points.length-1);
  let total=0,paved=0,unknown=0;
  for(let i=0;i<points.length-1;i++) {
    const [lon,lat]=points[i],[nextLon,nextLat]=points[i+1];
    const meters=distanceMeters({latitude:lat,longitude:lon},{latitude:nextLat,longitude:nextLon});
    if(!meters)continue;
    if(PAVED.has(surfaces[i]))paved+=meters;
    else if(!UNPAVED.has(surfaces[i]))unknown+=meters;
    total+=meters;
  }
  return total>unknown?{min:paved/total,max:Math.min(1,(paved+unknown)/total)}:null;
}

// The benchmark reports actual street length. Walking-circuit selection also
// weighs paved footways, which may be sidewalks or independent paved paths.
export function measuredWayShares(path, includePavedFootways) {
  const coordinates = path?.points?.coordinates, details = path?.details?.road_class;
  if (!Array.isArray(coordinates) || coordinates.length < 2 || !Array.isArray(details)) return null;
  const edgeCount = coordinates.length - 1;
  let surfaces, covered = 0, total = 0, streetMeters = 0, pavedFootwayMeters = 0;
  let surfaceKnown = true;
  for (const row of details) {
    if (!Array.isArray(row)) return null;
    const [from,to,value] = row;
    if (from !== covered || !Number.isInteger(to) || to <= from || to > edgeCount) return null;
    const road = String(value).toLowerCase(), street = STREET_CLASSES.has(road);
    if (!street && !NON_STREET_CLASSES.has(road)) return null;
    const checkSurface = includePavedFootways && road === 'footway';
    if (checkSurface) surfaces ??= surfacesByEdge(path.details.surface, edgeCount);
    for (let i = from; i < to; i++) {
      const [lon,lat] = coordinates[i], [nextLon,nextLat] = coordinates[i+1];
      const meters = distanceMeters({latitude:lat,longitude:lon},{latitude:nextLat,longitude:nextLon});
      if (meters === 0) continue;
      if (street) streetMeters += meters;
      if (checkSurface) {
        if (PAVED.has(surfaces[i])) pavedFootwayMeters += meters;
        else if (!UNPAVED.has(surfaces[i])) surfaceKnown = false;
      }
      total += meters;
    }
    covered = to;
  }
  if (covered !== edgeCount || total <= 0) return null;
  return {street:streetMeters / total,
    builtWays:includePavedFootways && surfaceKnown ? (streetMeters + pavedFootwayMeters) / total : null};
}

// Partial classifications are useful for comparing hikes, but never imply an
// exact share. Keep the full geometry in the denominator, including gaps and
// unfamiliar classes. A footway may be a sidewalk, so it earns no trail bonus.
const TRAIL_CLASSES = new Set(['path','track','bridleway']);
export function hikingWayBounds(path) {
  const points=path?.points?.coordinates, rows=path?.details?.road_class;
  if(!Array.isArray(points)||points.length<2||!Array.isArray(rows)||!rows.length)return null;
  let previous=0;
  const classes=new Array(points.length-1);
  for(const row of rows) {
    if(!Array.isArray(row))return null;
    const [from,to,value]=row;
    if(!Number.isInteger(from)||!Number.isInteger(to)||from<previous||to<=from||to>=points.length)return null;
    if(typeof value==='string')classes.fill(value.toLowerCase(),from,to);
    previous=to;
  }
  let total=0,street=0,trail=0,unknown=0;
  let run=0,longest=0,midpoint=null,possible=0,maximumRun=0;
  for(let i=0;i<classes.length;i++) {
    const [lon,lat]=points[i], [nextLon,nextLat]=points[i+1];
    const meters=distanceMeters({latitude:lat,longitude:lon},{latitude:nextLat,longitude:nextLon});
    total+=meters;
    // A missing edge breaks a proven street run but could join two
    // streets on a proposed replacement. Track both extremes.
    const road=STREET_CLASSES.has(classes[i]);
    run=road?run+meters:0;
    possible=NON_STREET_CLASSES.has(classes[i])?0:possible+meters;
    maximumRun=Math.max(maximumRun,possible);
    if(run>longest){longest=run;midpoint=total-run/2;}
    if(road)street+=meters;
    else if(TRAIL_CLASSES.has(classes[i]))trail+=meters;
    else if(!NON_STREET_CLASSES.has(classes[i]))unknown+=meters;
  }
  if(!(total>unknown))return null;
  const bounds=length=>({min:length/total,max:Math.min(1,(length+unknown)/total)});
  return {street:bounds(street),trail:bounds(trail),longest,midpoint,maximumRun};
}
