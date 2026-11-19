// Credential-free fixtures from the production backend's identity/validation code.
import assert from 'node:assert/strict';
import { readFileSync, writeFileSync } from 'node:fs';
import { deriveResearchGuidedRouteLineageIdV2, deriveResearchGuidedRouteAttemptIdV2,
  deriveResearchGuidedRouteResultIdV2 } from '../../backend/src/routeResearch/routedAlternativesContractV2.js';
import { validateOutdoorAdventurePlanningResponseV2 } from '../../backend/src/outdoorAdventure/orchestrationContractV2.js';

const input = new URL('../../TrailMindTests/Fixtures/research-led-itinerary.json', import.meta.url);
const output = new URL('../../TrailMindTests/Fixtures/research-led-limitation-contracts.json', import.meta.url);
const fixture = JSON.parse(readFileSync(input));
validateOutdoorAdventurePlanningResponseV2(fixture.response);
const codes = ['pre_routing_backtracking_risk', 'pre_routing_distance_heuristic_only',
  'heuristic_distance_range_below_target', 'heuristic_distance_range_above_target',
  'unknown_native_contract_limitation'];
const cases = codes.map(code => {
  const response = structuredClone(fixture.response);
  const nested = response.routedAlternatives;
  const attempt = nested.attempts[0];
  const replace = values => [...new Set(values.map(value =>
    value === 'pre_routing_distance_heuristic_only' ? code : value))].sort();
  attempt.provenance.knownLimitations = replace(attempt.provenance.knownLimitations);
  attempt.provenance.lineageId = deriveResearchGuidedRouteLineageIdV2(attempt.provenance);
  attempt.attemptId = deriveResearchGuidedRouteAttemptIdV2(attempt.provenance.proposalId, attempt.provenance.lineageId);
  for (const result of attempt.routeResults) {
    result.routeResultId = deriveResearchGuidedRouteResultIdV2(attempt.attemptId, result.pathIndex, result);
  }
  nested.remainingLimitations = replace(nested.remainingLimitations);
  const accepted = code !== 'unknown_native_contract_limitation';
  if (accepted) validateOutdoorAdventurePlanningResponseV2(response);
  else assert.throws(() => validateOutdoorAdventurePlanningResponseV2(response));
  return { code, accepted, response };
});
const serialized = JSON.stringify({ syntheticFixture: true, cases }) + '\n';
if (process.argv.includes('--write')) writeFileSync(output, serialized);
else assert.equal(readFileSync(output, 'utf8'), serialized, 'Native fixtures differ from current backend contracts; regenerate with --write.');
console.log('5 backend-bound native limitation contracts verified (4 accepted, 1 rejected).');
