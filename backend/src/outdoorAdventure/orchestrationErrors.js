const ERROR_DEFINITIONS = Object.freeze({
  invalid_request: [400, "The outdoor-adventure planning request is invalid."],
  feature_unavailable: [503, "Outdoor-adventure planning is unavailable."],
  authorization_failed: [401, "The outdoor-adventure planning session is not authorized."],
  authorization_unavailable: [503, "Outdoor-adventure planning authorization is unavailable."],
  rate_limited: [429, "Outdoor-adventure planning is temporarily busy. Please try again later."],
  unsupported: [422, "This outdoor-adventure planning request is not supported."],
  expedition_mountaineering: [422, "An Everest summit attempt is a high-altitude mountaineering expedition. Wanderful cannot assess its hazards or plan a summit route. Seek qualified expedition guidance."],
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
  required_place_unreachable: 'The checked routes could not reach a required stop for this activity. Try a different start or an alternative stop.',
  route_connection_not_found: 'The routing provider found no connection between the requested points for this activity. Try a nearby mapped trailhead.',
  route_area_outside_coverage: 'The routing provider does not cover the requested area. Choose a different start or destination.',
  route_point_not_found: 'No routable path was found near one of the requested points for this activity. Try a nearby mapped trailhead.',
  route_anchor_not_reached: 'The route could not start or finish close enough to the requested point. Choose a nearby mapped trailhead.',
  route_stops_unreachable: 'The checked loop routes could not reach the requested stops on this activity’s routing network. Try other stops or a nearby trailhead.',
  loop_backtracking: 'The checked routes repeated too much of the same path to count as a loop. Try a different trailhead or distance, or request an out-and-back.',
  loop_no_acceptable_route: 'No loop was confirmed from this start within your request. Try a nearby trailhead, a different distance, or an out-and-back.',
  invalid_tool_arguments: 'The planning assistant could not complete its map or route lookup. Try a shorter request with a specific start and distance.',
  web_and_map_no_route: 'Web sources could not be verified, and no matching route could be confirmed from map sources. Try a named mapped stop or a nearby trailhead.'
});

const RESEARCH_FAILURE_MESSAGES_DE=Object.freeze({
  expedition_mountaineering: 'Eine Besteigung des Everest ist eine Höhenbergsteiger-Expedition. Wanderful kann die Gefahren nicht beurteilen oder eine Gipfelroute planen. Wende dich an eine qualifizierte Expeditionsleitung.',
  highlight_sources_unavailable: 'Die Kartenquellen konnten keine Ziele in der Nähe für diese Rundroute prüfen. Versuche es erneut oder nenne einen kartierten Stopp.',
  loop_highlights_missing: 'Die Kartensuche hat hier keine geeigneten Ziele für eine Rundroute gefunden. Versuche einen kartierten Startpunkt oder eine Route mit Ziel.',
  required_place_unresolved: 'Ein gewünschter Stopp konnte nicht bestätigt werden. Prüfe den Namen oder wähle einen kartierten Stopp in der Nähe.',
  required_place_unreachable: 'Die geprüften Routen konnten einen erforderlichen Stopp für diese Aktivität nicht erreichen. Versuche einen anderen Startpunkt oder Stopp.',
  route_connection_not_found: 'Für diese Aktivität wurde keine Verbindung zwischen den gewünschten Punkten gefunden. Versuche einen kartierten Startpunkt in der Nähe.',
  route_area_outside_coverage: 'Der Routenanbieter deckt dieses Gebiet nicht ab. Wähle einen anderen Start- oder Zielpunkt.',
  route_point_not_found: 'In der Nähe eines gewünschten Punkts wurde kein passender Weg für diese Aktivität gefunden. Versuche einen kartierten Startpunkt in der Nähe.',
  route_anchor_not_reached: 'Die Route konnte nicht nah genug am gewünschten Punkt starten oder enden. Wähle einen kartierten Startpunkt in der Nähe.',
  route_stops_unreachable: 'Die geprüften Rundrouten konnten die gewünschten Stopps auf dem Wegenetz für diese Aktivität nicht erreichen. Versuche andere Stopps oder einen anderen Startpunkt.',
  loop_backtracking: 'Die geprüften Routen verliefen zu lange über dieselben Wege, um als Rundroute zu gelten. Versuche einen anderen Startpunkt, eine andere Distanz oder eine Tour mit Rückweg auf derselben Strecke.',
  loop_no_acceptable_route: 'Für diesen Startpunkt ließ sich keine passende Rundroute bestätigen. Versuche einen Startpunkt in der Nähe, eine andere Distanz oder eine Tour mit Rückweg auf derselben Strecke.',
  invalid_tool_arguments: 'Die Karten- oder Routensuche konnte nicht abgeschlossen werden. Versuche eine kürzere Anfrage mit einem konkreten Startpunkt und einer Distanz.',
  web_and_map_no_route: 'Die Webquellen konnten nicht bestätigt werden. Auch anhand der Kartendaten ließ sich keine passende Route bestätigen. Versuche einen kartierten Stopp oder Startpunkt in der Nähe.'
});

export const OUTDOOR_ADVENTURE_ORCHESTRATION_ERROR_CODES_V1 =
  Object.freeze(Object.keys(ERROR_DEFINITIONS));

export class OutdoorAdventureOrchestrationError extends Error {
  constructor(code, options = {}) {
    const safeCode = Object.hasOwn(ERROR_DEFINITIONS, code)
      ? code
      : "internal_failure";
    const researchMessages = options.locale === 'de' ? RESEARCH_FAILURE_MESSAGES_DE : RESEARCH_FAILURE_MESSAGES;
    const message = safeCode === 'expedition_mountaineering' && options.locale === 'de'
      ? RESEARCH_FAILURE_MESSAGES_DE.expedition_mountaineering
      : ['research_no_acceptable_route','research_unavailable'].includes(safeCode)&&
        Object.hasOwn(researchMessages,options.researchReason)?researchMessages[options.researchReason]:ERROR_DEFINITIONS[safeCode][1];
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
