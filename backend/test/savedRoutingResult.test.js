import test from 'node:test';
import assert from 'node:assert/strict';
import {inspectSavedRoutingResult} from '../scripts/inspect-saved-routing-result.js';
import {safeWaypointFailure} from '../src/llmPlanning/waypointFailureEvidence.js';
import {safeBacktrackingFailure} from '../src/llmPlanning/backtrackingGeometry.js';

test('saved-result inspection marks missing original geometry; arbitrary source fields never become historical proof',()=>{
  const inspected=inspectSavedRoutingResult({state:'failed',intent:{rawPrompt:'PRIVATE'},resolvedStart:{coordinate:{latitude:1,longitude:2}},diagnostics:[{
    event:'llm_first_planning_completed',diagnosticRouteAttempts:[{attempt:1,accepted:false,durationMs:10,selectedStops:[{index:1,ref:1,required:false,introducedInAttempt:1}],
      reasonCode:'waypoint_not_reached',waypointEvidence:{index:1,count:3,role:'stop',measurement:'source_to_path',distanceMeters:105,thresholdMeters:100},
      token:'PRIVATE',coordinate:{latitude:1,longitude:2}}]}],planningResponse:{error:{message:'PRIVATE'}},secret:'PRIVATE'});
  assert.equal(inspected.geometryReplayAvailable,false);assert.equal(inspected.inputAvailability.selectedSourceRecords,false);
  assert.equal(inspected.recordedAttempts[0].waypointEvidence.distanceMeters>100,true);
  assert.ok(!JSON.stringify(inspected).includes('PRIVATE'));assert.ok(!JSON.stringify(inspected).includes('latitude'));
});

test('synthetic negative numeric evidence exercises the boundary independently of geometry',()=>{
  for(const distance of [105,115])assert.ok(safeWaypointFailure({index:1,count:3,role:'stop',measurement:'source_to_snap',distanceMeters:distance,thresholdMeters:100},'waypoint_snap_exceeded'));
  const evidence=safeBacktrackingFailure({metricVersion:'reverse_arc_length_v2',ratio:0.98,threshold:0.45,totalLengthMeters:9000,repeatedLengthMeters:8820},'loop');
  assert.ok(evidence);assert.ok(evidence.ratio>evidence.threshold);
});
