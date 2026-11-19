// Measured character of one cycling route, from GraphHopper path details and the
// returned 3D geometry. Every value is a length share, a gradient over the digital
// elevation model or a count of provider instructions. None of them is a claim about
// traffic volume, safety or scenery: OpenStreetMap road classes and surfaces describe
// the mapped way, not the conditions on the day.
//
// A share is reported only when the detail intervals cover the whole geometry without
// gaps; otherwise it is null. Unknown values are never counted as good.

export const BIKE_TYPES = Object.freeze(['touring', 'road', 'gravel']);

const TRAFFIC_CLASSES = new Set(['motorway', 'trunk', 'primary', 'secondary']);
const TERTIARY_CLASSES = new Set(['tertiary']);
const QUIET_CLASSES = new Set(['cycleway', 'track', 'path', 'footway', 'pedestrian', 'bridleway',
  'living_street', 'residential', 'service']);
const STEPS_CLASSES = new Set(['steps']);

const SMOOTH_PAVED = new Set(['asphalt', 'concrete', 'cement', 'paved', 'paving_stones', 'chipseal']);
const COBBLESTONE = new Set(['cobblestone', 'sett', 'unhewn_cobblestone']);
const FIRM_UNPAVED = new Set(['compacted', 'fine_gravel', 'gravel', 'unpaved', 'pebblestone']);
const LOOSE_UNPAVED = new Set(['ground', 'dirt', 'earth', 'grass', 'sand', 'mud']);
const ROUGH_SMOOTHNESS = new Set(['bad', 'very_bad', 'horrible', 'very_horrible', 'impassable']);
const UNKNOWN = new Set(['missing', 'unknown', 'other', '']);

// GraphHopper instruction signs that are not a change of direction:
// 0 continue, 4 finish, 5 via point.
const NON_TURN_SIGNS = new Set([0, 4, 5]);
export const GRADIENT_WINDOW_METERS = 200;

const finite = (value) => typeof value === 'number' && Number.isFinite(value);
const normalize = (value) => String(value ?? '').trim().toLowerCase();

function haversine(a, b) {
  const rad = Math.PI / 180;
  const dLat = (b[1] - a[1]) * rad;
  const dLon = (b[0] - a[0]) * rad;
  const h = Math.sin(dLat / 2) ** 2 + Math.cos(a[1] * rad) * Math.cos(b[1] * rad) * Math.sin(dLon / 2) ** 2;
  return 2 * 6371000 * Math.asin(Math.min(1, Math.sqrt(h)));
}

function segmentLengths(coordinates) {
  const lengths = [];
  for (let i = 0; i + 1 < coordinates.length; i++) lengths.push(haversine(coordinates[i], coordinates[i + 1]));
  return lengths;
}

/**
 * Length per value of one path detail. Returns null unless the intervals cover the
 * geometry from the first to the last point without gaps or overlaps.
 */
export function detailLengths(path, name, lengths = null) {
  const coordinates = path?.points?.coordinates;
  const details = path?.details?.[name];
  if (!Array.isArray(coordinates) || coordinates.length < 2 || !Array.isArray(details) || !details.length) return null;
  const segments = lengths ?? segmentLengths(coordinates);
  const byValue = new Map();
  let covered = 0;
  let total = 0;
  for (const entry of details) {
    if (!Array.isArray(entry) || entry.length < 3) return null;
    const [from, to, value] = entry;
    if (from !== covered || !Number.isInteger(to) || to <= from || to > coordinates.length - 1) return null;
    let meters = 0;
    for (let i = from; i < to; i++) meters += segments[i];
    const key = typeof value === 'boolean' || typeof value === 'number' ? value : normalize(value);
    byValue.set(key, (byValue.get(key) ?? 0) + meters);
    total += meters;
    covered = to;
  }
  if (covered !== coordinates.length - 1 || total <= 0) return null;
  return { total, byValue };
}

function share(lengths, predicate) {
  if (!lengths) return null;
  let meters = 0;
  for (const [value, length] of lengths.byValue) if (predicate(value)) meters += length;
  return meters / lengths.total;
}

const knownShare = (lengths) => share(lengths, (value) => typeof value !== 'string' || !UNKNOWN.has(value));
// Unknown is excluded from both sides: a share of "smooth asphalt" never grows
// because the rest of the route is unmapped.
const inSet = (set) => (value) => typeof value === 'string' && set.has(value);

/** Steepest climb, as rise over horizontal distance across at least `window` metres. */
export function maximumSustainedGradient(coordinates, { window = GRADIENT_WINDOW_METERS, lengths = null } = {}) {
  if (!Array.isArray(coordinates) || coordinates.length < 2 || coordinates.some((c) => c.length < 3 || !finite(c[2]))) return null;
  const segments = lengths ?? segmentLengths(coordinates);
  const cumulative = [0];
  for (const meters of segments) cumulative.push(cumulative.at(-1) + meters);
  if (cumulative.at(-1) < window) return null;
  let best = null;
  let start = 0;
  for (let end = 1; end < coordinates.length; end++) {
    // Shortest window ending here that still spans `window` metres.
    while (start + 1 < end && cumulative[end] - cumulative[start + 1] >= window) start++;
    const run = cumulative[end] - cumulative[start];
    if (run < window) continue;
    const gradient = (coordinates[end][2] - coordinates[start][2]) / run;
    if (best === null || gradient > best) best = gradient;
  }
  return best === null ? null : Math.max(0, best);
}

export function turnsPerKilometer(path) {
  const instructions = path?.instructions;
  if (!Array.isArray(instructions) || !finite(path?.distance) || path.distance <= 0) return null;
  const turns = instructions.filter((i) => Number.isInteger(i?.sign) && !NON_TURN_SIGNS.has(i.sign)).length;
  return turns / (path.distance / 1000);
}

/**
 * Character of a GraphHopper path for cycling. Fields are null when the provider
 * did not return the detail or its coverage is incomplete.
 */
export function bikeCharacter(path) {
  const coordinates = path?.points?.coordinates;
  if (!Array.isArray(coordinates) || coordinates.length < 2) return null;
  const lengths = segmentLengths(coordinates);
  const road = detailLengths(path, 'road_class', lengths);
  const surface = detailLengths(path, 'surface', lengths);
  const smoothness = detailLengths(path, 'smoothness', lengths);
  const network = detailLengths(path, 'bike_network', lengths);
  const getOff = detailLengths(path, 'get_off_bike', lengths);
  const mtb = detailLengths(path, 'mtb_rating', lengths);
  const meters = finite(path.distance) && path.distance > 0 ? path.distance : null;

  const stepsShare = share(road, inSet(STEPS_CLASSES));
  const getOffShare = share(getOff, (value) => value === true);
  let pushShare = null;
  if (getOff) pushShare = getOffShare;
  else if (road) pushShare = stepsShare;

  let technicalMaximum = null;
  if (mtb) {
    for (const value of mtb.byValue.keys()) {
      // GraphHopper's mtb_rating: 0 is unrated, 1 is mtb:scale=0, 2 is mtb:scale=1, ...
      if (Number.isInteger(value) && value > 0) technicalMaximum = Math.max(technicalMaximum ?? 0, value - 1);
    }
  }

  return {
    trafficShare: share(road, inSet(TRAFFIC_CLASSES)),
    tertiaryShare: share(road, inSet(TERTIARY_CLASSES)),
    quietShare: share(road, inSet(QUIET_CLASSES)),
    stepsShare,
    networkShare: share(network, (value) => typeof value === 'string' && !UNKNOWN.has(value) && value !== 'deprecated'),
    smoothPavedShare: share(surface, inSet(SMOOTH_PAVED)),
    cobblestoneShare: share(surface, inSet(COBBLESTONE)),
    firmUnpavedShare: share(surface, inSet(FIRM_UNPAVED)),
    looseUnpavedShare: share(surface, inSet(LOOSE_UNPAVED)),
    roughShare: share(smoothness, inSet(ROUGH_SMOOTHNESS)),
    pushShare,
    technicalMaximum,
    maxSustainedGradient: maximumSustainedGradient(coordinates, { lengths }),
    climbPerKm: meters && finite(path.ascend) ? path.ascend / (meters / 1000) : null,
    turnsPerKm: turnsPerKilometer(path),
    coverage: {
      roadClass: knownShare(road),
      surface: knownShare(surface),
      smoothness: knownShare(smoothness),
      bikeNetwork: network ? 1 : null,
      getOffBike: getOff ? 1 : null,
      mtbRating: mtb ? 1 : null
    }
  };
}
