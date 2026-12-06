/*
 * The placement params the app sends with `personal_route_preview`, read
 * defensively. Every one is optional, and the host controls the type as well
 * as the value: numbers can arrive as strings, enum values in either the
 * Swift raw-value form ("Point to point", "Trail running") or camelCase
 * ("pointToPoint", "trailRunning"). Anything unreadable is treated as absent.
 *
 * route_shape is "x,y x,y …": up to 64 integer points in a normalised
 * 0–1000 square, y pointing down. It carries no real coordinates.
 */

export type RouteKind = "loop" | "pointToPoint" | "multiDay";
export type Activity = "hiking" | "trailRunning" | "biking";
export type Point = readonly [number, number];

export type RouteParams = {
  kind?: RouteKind;
  activity?: Activity;
  distanceKm?: number;
  ascentM?: number;
  durationMin?: number;
  shape?: Point[];
};

const MAX_POINTS = 64;

function key(value: unknown): string | undefined {
  return typeof value === "string" ? value.toLowerCase().replace(/[^a-z]/g, "") : undefined;
}

function kindOf(value: unknown): RouteKind | undefined {
  switch (key(value)) {
    case "loop":
    case "roundtrip":
      return "loop";
    case "pointtopoint":
    case "oneway":
      return "pointToPoint";
    case "multiday":
      return "multiDay";
    default:
      return undefined;
  }
}

function activityOf(value: unknown): Activity | undefined {
  switch (key(value)) {
    case "hiking":
    case "hike":
      return "hiking";
    case "trailrunning":
    case "trailrun":
    case "running":
      return "trailRunning";
    case "biking":
    case "bike":
    case "cycling":
      return "biking";
    default:
      return undefined;
  }
}

function numberOf(value: unknown, min: number, max: number): number | undefined {
  if (typeof value !== "number" && typeof value !== "string") return undefined;
  if (typeof value === "string" && value.trim() === "") return undefined;
  const n = Number(value);
  return Number.isFinite(n) && n >= min && n <= max ? n : undefined;
}

/** Parses "x,y x,y …" into points, or undefined when it can't draw a line. */
export function parseShape(value: unknown): Point[] | undefined {
  if (typeof value !== "string") return undefined;
  const points: Point[] = [];
  for (const pair of value.trim().split(/\s+/)) {
    const [xs, ys, extra] = pair.split(",");
    if (xs === undefined || ys === undefined || extra !== undefined) continue;
    const x = numberOf(xs, 0, 1000);
    const y = numberOf(ys, 0, 1000);
    if (x === undefined || y === undefined) continue;
    points.push([x, y]);
  }
  // More than promised: keep the shape by sampling evenly, ends included.
  const sampled =
    points.length > MAX_POINTS
      ? Array.from({ length: MAX_POINTS }, (_, i) => points[Math.round((i * (points.length - 1)) / (MAX_POINTS - 1))])
      : points;
  if (sampled.length < 2) return undefined;
  const xs = sampled.map((p) => p[0]);
  const ys = sampled.map((p) => p[1]);
  const span = Math.max(Math.max(...xs) - Math.min(...xs), Math.max(...ys) - Math.min(...ys));
  return span >= 4 ? sampled : undefined; // a dot is not a route
}

export function readRouteParams(params: Record<string, unknown> | undefined): RouteParams {
  const p = params ?? {};
  return {
    kind: kindOf(p.route_type),
    activity: activityOf(p.activity),
    distanceKm: numberOf(p.distance_km, 0.05, 100000),
    ascentM: numberOf(p.ascent_m, 0, 100000),
    durationMin: numberOf(p.duration_min, 1, 100000),
    shape: parseShape(p.route_shape),
  };
}

/** True when the route closes on itself: the type says loop, or the ends meet. */
export function isLoop(route: RouteParams): boolean {
  if (route.kind === "loop") return true;
  if (route.kind || !route.shape) return false;
  const [a, b] = [route.shape[0], route.shape[route.shape.length - 1]];
  return Math.hypot(a[0] - b[0], a[1] - b[1]) <= 12;
}
