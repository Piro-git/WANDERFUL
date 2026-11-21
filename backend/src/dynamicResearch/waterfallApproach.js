import {distanceMeters} from './places.js';

// A nearby mapped waypoint is useful as a planning hint. Beyond 600 m, a
// straight-line offset is too remote to describe as an approach to the falls.
export const WATERFALL_APPROACH_MAX_METERS = 600;
export const WATERFALL_APPROACH_KIND = 'waterfall_approach';

export function waterfallApproachOffset(waterfall, point) {
  const meters = distanceMeters(waterfall, point);
  return meters > 100 && meters <= WATERFALL_APPROACH_MAX_METERS ? meters : null;
}

export function waterfallApproachText(language, waterfallName, meters) {
  const name = waterfallName.length <= 110 ? waterfallName : `${waterfallName.slice(0, 109).trimEnd()}…`;
  return language === 'de'
    ? `Nächster erreichter kartierter Wegpunkt ca. ${meters} m Luftlinie von ${name} entfernt. Der Wasserfall selbst liegt nicht auf der Route.`
    : `Nearest reachable mapped point found is about ${meters} m in a straight line from ${name}. The waterfall itself is not on the route.`;
}
