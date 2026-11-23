import test from 'node:test';
import assert from 'node:assert/strict';
import {circuitFixture} from './helpers/circuitFixture.js';
import {createDynamicItineraryRouter} from '../src/dynamicResearch/routing.js';
import {evaluateLLMRouteCandidateV1,GEOMETRY_FAILURE_CAUSES} from '../src/llmPlanning/llmFirstPlanningOrchestrator.js';
import {diagnoseResearchGuidedRoutePathV1} from '../src/routeResearch/routedAlternativesContract.js';
import {safePrivateProgress} from '../src/ownerAccess/privatePlanningDiagnostics.js';

// A malformed_geometry rejection names which part of the provider path failed, as a closed
// code, so a live failure can be diagnosed without logging provider text.
async function routeWith(mutate) {
  const f=circuitFixture({spur:false});
  const route=createDynamicItineraryRouter({provider:{route:async request=>{
    const response=f.response(request.points);mutate(response.paths[0]);return response;
  }}});
  return route({request:f.request,places:f.places});
}

test('a rejected provider path reports which part failed', async () => {
  const cases=[
    [p=>{p.instructions[0].street_name='Hexenstieg <Brocken>';},'path_instruction_street_name_angle_bracket'],
    [p=>{p.instructions[0].street_name='Hexenstieg ';},'path_instruction_street_name_untrimmed'],
    [p=>{p.instructions[0].text='x'.repeat(600);},'path_instruction_text_too_long'],
    [p=>{p.instructions[0].interval=[3,1];},'path_instruction_shape'],
    // Several faults in one instruction: the first one the validator checks is named.
    [p=>{p.instructions[0].interval=[3,1];p.instructions[0].street_name='Hexenstieg ';},'path_instruction_shape'],
    [p=>{p.instructions[0].text=' Turn';p.instructions[0].sign=1000;},'path_instruction_text_untrimmed'],
    [p=>{p.instructions[0].sign=1000;p.instructions[0].street_name='Hexenstieg ';},'path_instruction_shape'],
    [p=>{p.details.surface=[[0,1,{}]];},'path_details'],
    [p=>{p.points.coordinates[1]=[200,40];},'path_points'],
    [p=>{p.legs=[];},'path_fields'],
    [p=>{p.time=0;},'path_statistics']
  ];
  for(const [mutate,cause] of cases) {
    const result=await routeWith(mutate);
    assert.equal(result.accepted,false,cause);
    assert.equal(result.reasonCode,'malformed_geometry',cause);
    assert.equal(result.geometryCause,cause);
    assert.ok(GEOMETRY_FAILURE_CAUSES.includes(cause));
  }
  // The fixture's out-and-back path fails later checks, never with a geometry cause.
  const valid=await routeWith(()=>{});
  assert.notEqual(valid.reasonCode,'malformed_geometry');
  assert.equal(valid.geometryCause,undefined);
});

test('an unexpected exception is told apart from bad provider data', () => {
  const result=evaluateLLMRouteCandidateV1({intent:null,routeRequest:{},providerResponse:{},requestedWaypoints:[]});
  assert.deepEqual(result,{accepted:false,reasonCode:'malformed_geometry',geometryCause:'unexpected_type_error'});
  assert.equal(diagnoseResearchGuidedRoutePathV1(null),'path_fields');
});

test('private diagnostics keep only a known cause of a malformed_geometry attempt', () => {
  const row=extra=>({attempt:1,accepted:false,durationMs:10,reasonCode:'malformed_geometry',...extra});
  const rows=safePrivateProgress({privatePlannerAttempts:[
    row({geometryCause:'path_instruction_street_name_angle_bracket'}),
    {...row({geometryCause:'path_points'}),attempt:2,reasonCode:'excessive_detour'},
    {...row({geometryCause:'Hexenstieg <Brocken>'}),attempt:3}
  ]}).diagnosticRouteAttempts;
  assert.equal(rows[0].geometryCause,'path_instruction_street_name_angle_bracket');
  assert.equal(rows[1].geometryCause,undefined,'only for malformed_geometry');
  assert.equal(rows[2].geometryCause,undefined,'never free text');
});
