import type { Point } from "./route-params";

/*
 * The hero: the user's own route as a clean line on a quiet topographic
 * background. The contours are decoration only, a nested family of rings
 * that never cross, so they read as terrain without claiming any. Without a
 * route shape the hero shows a dotted, abstract trail instead: no numbers,
 * nothing that could be mistaken for a real route.
 */

const W = 400;
const H = 180;
const PAD_X = 34;
const PAD_Y = 26;

/** A closed Catmull-Rom curve through the points, as cubic Béziers. */
function closedCurve(points: Point[]): string {
  const n = points.length;
  const at = (i: number) => points[(i + n) % n];
  let d = `M${at(0)[0].toFixed(1)} ${at(0)[1].toFixed(1)}`;
  for (let i = 0; i < n; i++) {
    const [p0, p1, p2, p3] = [at(i - 1), at(i), at(i + 1), at(i + 2)];
    const c1 = [p1[0] + (p2[0] - p0[0]) / 6, p1[1] + (p2[1] - p0[1]) / 6];
    const c2 = [p2[0] - (p3[0] - p1[0]) / 6, p2[1] - (p3[1] - p1[1]) / 6];
    d += `C${c1[0].toFixed(1)} ${c1[1].toFixed(1)} ${c2[0].toFixed(1)} ${c2[1].toFixed(1)} ${p2[0].toFixed(1)} ${p2[1].toFixed(1)}`;
  }
  return `${d}Z`;
}

/** Nested rings around one summit with the same wobble at every level, so no two lines ever cross. */
const CONTOURS: { d: string; index: boolean }[] = (() => {
  const cx = 292;
  const cy = 64;
  const steps = 36;
  const rings: { d: string; index: boolean }[] = [];
  for (let k = 0; k < 15; k++) {
    const radius = 14 + k * 19;
    const points: Point[] = [];
    for (let s = 0; s < steps; s++) {
      const a = (s / steps) * Math.PI * 2;
      const wobble = 1 + 0.13 * Math.sin(3 * a + 0.6) + 0.07 * Math.sin(5 * a + 2.1) + 0.04 * Math.sin(7 * a + 4.2);
      points.push([cx + Math.cos(a) * radius * 1.35 * wobble, cy + Math.sin(a) * radius * wobble]);
    }
    rings.push({ d: closedCurve(points), index: k % 5 === 4 });
  }
  return rings;
})();

type Box = { left: number; right: number; top: number; bottom: number };

/** The close button sits over the hero's top-right corner; the route keeps out of it. */
const CLOSE_ZONE = { x: W - 84, y: 58 };
const BOXES: Box[] = [
  { left: PAD_X, right: PAD_X, top: PAD_Y, bottom: PAD_Y },
  { left: PAD_X, right: 84, top: PAD_Y, bottom: PAD_Y },
  { left: PAD_X, right: PAD_X, top: 58, bottom: PAD_Y },
  { left: PAD_X, right: 84, top: 58, bottom: PAD_Y },
];

/** Fits the normalised points into a box, centred in it, keeping their proportions. */
function fitInto(shape: Point[], box: Box): { points: Point[]; scale: number } {
  const xs = shape.map((p) => p[0]);
  const ys = shape.map((p) => p[1]);
  const minX = Math.min(...xs);
  const minY = Math.min(...ys);
  const bw = Math.max(...xs) - minX;
  const bh = Math.max(...ys) - minY;
  const innerW = W - box.left - box.right;
  const innerH = H - box.top - box.bottom;
  const scale = Math.min(bw > 0 ? innerW / bw : Infinity, bh > 0 ? innerH / bh : Infinity);
  const ox = box.left + (innerW - bw * scale) / 2;
  const oy = box.top + (innerH - bh * scale) / 2;
  return { points: shape.map(([x, y]) => [ox + (x - minX) * scale, oy + (y - minY) * scale] as const), scale };
}

/** The largest fit whose line stays clear of the close button. */
function fit(shape: Point[]): Point[] {
  const outside = ([x, y]: Point) => x < CLOSE_ZONE.x || y > CLOSE_ZONE.y;
  // Vertices and segment midpoints, so a long straight leg can't cut through the corner either.
  const clear = (points: Point[]) =>
    points.every((p, i) => outside(p) && (i === 0 || outside([(p[0] + points[i - 1][0]) / 2, (p[1] + points[i - 1][1]) / 2])));
  const fits = BOXES.map((box) => fitInto(shape, box));
  const best = fits.filter((f) => clear(f.points)).sort((a, b) => b.scale - a.scale)[0];
  return (best ?? fits[fits.length - 1]).points;
}

function polyline(points: Point[]): string {
  return points.map(([x, y], i) => `${i === 0 ? "M" : "L"}${x.toFixed(1)} ${y.toFixed(1)}`).join("");
}

const ABSTRACT_TRAIL = "M44 150C96 140 104 98 160 92S238 124 280 106 326 74 352 70";

type Props = {
  shape?: Point[];
  loop: boolean;
  label: string;
};

export function RouteHero({ shape, loop, label }: Props) {
  const route = shape ? fit(shape) : undefined;
  const start = route?.[0];
  const end = route?.[route.length - 1];

  return (
    <svg
      className="hero-map"
      viewBox={`0 0 ${W} ${H}`}
      preserveAspectRatio="xMidYMid slice"
      {...(route ? { role: "img", "aria-label": label } : { "aria-hidden": true })}
    >
      <rect width={W} height={H} className="map-ground" />
      <g className="map-contours" fill="none">
        {CONTOURS.map((ring, i) => (
          <path key={i} d={ring.d} strokeWidth={ring.index ? 1.4 : 0.8} />
        ))}
      </g>
      {route && start && end ? (
        <g fill="none" strokeLinecap="round" strokeLinejoin="round">
          <path d={polyline(route)} className="route-casing" strokeWidth={8} />
          <path d={polyline(route)} className="route-line" strokeWidth={3.6} />
          {loop ? null : <circle cx={end[0]} cy={end[1]} r={5.5} className="route-end" strokeWidth={3} />}
          <circle cx={start[0]} cy={start[1]} r={6.5} className="route-start" strokeWidth={2.5} />
        </g>
      ) : (
        <path d={ABSTRACT_TRAIL} className="trail-abstract" fill="none" strokeWidth={3} strokeLinecap="round" strokeDasharray="0.1 9" />
      )}
    </svg>
  );
}
