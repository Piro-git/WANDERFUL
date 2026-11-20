const ERROR_DEFINITIONS = Object.freeze({
  invalid_request: [400, "The outdoor-adventure planning request is invalid."],
  feature_unavailable: [503, "Outdoor-adventure planning is unavailable."],
  authorization_failed: [401, "The outdoor-adventure planning session is not authorized."],
  authorization_unavailable: [503, "Outdoor-adventure planning authorization is unavailable."],
  rate_limited: [429, "Outdoor-adventure planning is temporarily busy. Please try again later."],
  unsupported: [422, "This outdoor-adventure planning request is not supported."],
  research_no_acceptable_route: [422, "The checked routes did not provide an acceptable match within this planning attempt. Try adjusting your request; your hard limits were preserved."],
  research_budget_exhausted: [422, "Planning reached its request limit before a complete route could be checked."],
  research_unavailable: [503, "Outdoor research is temporarily unavailable."],
  routing_unavailable: [503, "Outdoor routing is temporarily unavailable."],
  timed_out: [504, "Outdoor-adventure planning timed out. Please try again."],
  cancelled: [499, "The outdoor-adventure planning request was cancelled."],
  response_too_large: [503, "The outdoor-adventure planning result exceeded its safety limit."],
  internal_failure: [500, "Outdoor-adventure planning could not produce a valid result."]
});

const RESEARCH_FAILURE_MESSAGES=Object.freeze({
  highlight_sources_unavailable: 'Map sources could not check nearby highlights for this loop. Try again or name a mapped stop.',
  loop_highlights_missing: 'The map search found no usable highlights for a loop here. Try a named trailhead or a route with a destination.',
  required_place_unresolved: 'A requested stop could not be confirmed. Check its name or choose a nearby mapped stop.',
  route_connection_not_found: 'The routing provider found no connection between the requested points for this activity. Try a nearby mapped trailhead.',
  route_area_outside_coverage: 'The routing provider does not cover the requested area. Choose a different start or destination.',
  route_point_not_found: 'No routable path was found near one of the requested points for this activity. Try a nearby mapped trailhead.',
  route_anchor_not_reached: 'The route could not start or finish close enough to the requested point. Choose a nearby mapped trailhead.'
});

export const OUTDOOR_ADVENTURE_ORCHESTRATION_ERROR_CODES_V1 =
  Object.freeze(Object.keys(ERROR_DEFINITIONS));

export class OutdoorAdventureOrchestrationError extends Error {
  constructor(code, options = {}) {
    const safeCode = Object.hasOwn(ERROR_DEFINITIONS, code)
      ? code
      : "internal_failure";
    const message = ['research_no_acceptable_route','research_unavailable'].includes(safeCode)&&
      Object.hasOwn(RESEARCH_FAILURE_MESSAGES,options.researchReason)?RESEARCH_FAILURE_MESSAGES[options.researchReason]:ERROR_DEFINITIONS[safeCode][1];
    super(message, { cause: options.cause });
    this.name = "OutdoorAdventureOrchestrationError";
    this.code = safeCode;
    this.statusCode = options.statusCode ?? ERROR_DEFINITIONS[safeCode][0];
  }
}

export function outdoorAdventureOrchestrationError(code, options) {
  return new OutdoorAdventureOrchestrationError(code, options);
}

export function outdoorAdventureOrchestrationErrorResult(error) {
  const safeError = error instanceof OutdoorAdventureOrchestrationError
    ? error
    : outdoorAdventureOrchestrationError("internal_failure", { cause: error });
  return {
    statusCode: safeError.statusCode,
    payload: {
      error: {
        code: safeError.code,
        message: safeError.message
      }
    }
  };
}
