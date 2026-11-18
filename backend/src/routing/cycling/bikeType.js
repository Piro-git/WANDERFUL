// The kind of bike a cycling request is for (docs/BIKE_ROUTE_ENGINE_V1.md, section 2).
// The type steers candidate gates and ranking. It is the user's wording, never a claim about
// the route. When the prompt names no type the engine treats the ride as touring.
export const BIKE_TYPES = Object.freeze(['touring', 'road', 'gravel', 'mtb']);
export const DEFAULT_BIKE_TYPE = 'touring';

const fold = (text) => String(text ?? '').normalize('NFKD').replace(/\p{M}+/gu, '').toLowerCase();

// Ordered: an explicit "Gravel-Rennrad" or "gravel road bike" is a gravel ride.
const PATTERNS = [
  ['gravel', /\bgravel\w*|\bschotterrad\w*/],
  ['mtb', /\bmtb\w*|\bmountain\s?bike\w*|\bmountainbike\w*|\bsingletrail\w*/],
  ['road', /\brennrad\w*|\broad\s?bike\w*|\broadbike\w*|\broad\s(?:ride|cycling|loop)\w*|\bracing\sbike\w*|\bvelo\s?de\s?route\b/],
  ['touring', /\btrekking\w*|\btourenrad\w*|\breiserad\w*|\bradreise\w*|\btouring\b/]
];
const ASSIST = /\be-?bike\w*|\bebike\w*|\bpedelec\w*|\be-?mtb\w*|\be-(?:\w*rad|gravel|trekking)\w*|\bmit\s(?:dem\s)?e-?rad\b|\belectric\sbike\w*/;
// Words that make a ride a bike ride although no generic bike word is present.
const CYCLING = /\b(?:bike|biking|cycling|cycle\s?ride|fahrrad\w*|rad(?:tour|route|runde|weg|fahren|el)\w*|mit\s(?:dem\s)?rad|velo\w*)\b/;

/** Bike type the prompt names, or null when it names none. */
export function bikeTypeFromPrompt(prompt) {
  const text = fold(prompt);
  for (const [type, pattern] of PATTERNS) if (pattern.test(text)) return type;
  return null;
}

/** True when the prompt names an e-bike or pedelec. */
export function bikeAssistFromPrompt(prompt) {
  return ASSIST.test(fold(prompt));
}

/**
 * True when the prompt names a road, gravel or mountain bike, an e-bike or a cycling word.
 * "Trekking" alone is not enough: a Trekkingtour is usually a hike.
 */
export function promptNamesCycling(prompt) {
  const text = fold(prompt);
  return PATTERNS.some(([type, pattern]) => type !== 'touring' && pattern.test(text)) || ASSIST.test(text) || CYCLING.test(text);
}

/**
 * The bike type of a sanitized intent. A type the prompt names wins over the model's value;
 * a model value is kept only for a biking intent and only from the closed list.
 */
export function resolvedBikeType(activityType, modelValue, prompt) {
  if (activityType !== 'biking') return null;
  return bikeTypeFromPrompt(prompt) ?? (BIKE_TYPES.includes(modelValue) ? modelValue : null);
}
