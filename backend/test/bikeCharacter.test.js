import test from 'node:test';
import assert from 'node:assert/strict';
import {bikeCharacter,detailLengths,maximumSustainedGradient,turnsPerKilometer} from '../src/routing/cycling/bikeCharacter.js';

// Points on a meridian, 100 m apart (0.000899322 degrees of latitude ≈ 100 m).
const STEP=0.000899322;
const line=(count,elevation=()=>100)=>Array.from({length:count},(_,i)=>[10,50+i*STEP,elevation(i)]);
const close=(actual,expected,tolerance=0.01)=>assert.ok(actual!==null&&Math.abs(actual-expected)<=tolerance,`${actual} ≉ ${expected}`);

test('shares are length-weighted over contiguous detail intervals', () => {
  const path={distance:1000,ascend:0,points:{type:'LineString',coordinates:line(11)},instructions:[],
    details:{road_class:[[0,2,'primary'],[2,5,'tertiary'],[5,10,'cycleway']],
      surface:[[0,5,'asphalt'],[5,7,'compacted'],[7,8,'cobblestone'],[8,10,'missing']]}};
  const c=bikeCharacter(path);
  close(c.trafficShare,0.2);close(c.tertiaryShare,0.3);close(c.quietShare,0.5);
  close(c.smoothPavedShare,0.5);close(c.firmUnpavedShare,0.2);close(c.cobblestoneShare,0.1);close(c.looseUnpavedShare,0);
  close(c.coverage.surface,0.8);close(c.coverage.roadClass,1);
  assert.equal(c.networkShare,null);assert.equal(c.roughShare,null);assert.equal(c.coverage.bikeNetwork,null);
});

test('gaps, overlaps or short coverage make a detail unknown instead of guessed', () => {
  const coordinates=line(5);
  for(const details of [[[0,2,'primary']],[[0,2,'primary'],[3,4,'track']],[[0,3,'primary'],[2,4,'track']],[[1,4,'track']]]) {
    assert.equal(detailLengths({points:{coordinates},details:{road_class:details}},'road_class'),null);
  }
  assert.equal(bikeCharacter({distance:400,points:{coordinates},instructions:[],details:{road_class:[[0,2,'primary']]}}).trafficShare,null);
});

test('push share prefers get_off_bike and falls back to steps', () => {
  const coordinates=line(11);
  const withFlag=bikeCharacter({distance:1000,points:{coordinates},instructions:[],
    details:{road_class:[[0,10,'path']],get_off_bike:[[0,3,true],[3,10,false]]}});
  close(withFlag.pushShare,0.3);
  const stepsOnly=bikeCharacter({distance:1000,points:{coordinates},instructions:[],details:{road_class:[[0,1,'steps'],[1,10,'residential']]}});
  close(stepsOnly.pushShare,0.1);
});

test('bike network share counts any mapped network level', () => {
  const c=bikeCharacter({distance:1000,points:{coordinates:line(11)},instructions:[],
    details:{bike_network:[[0,4,'REGIONAL'],[4,6,'LOCAL'],[6,10,'MISSING']]}});
  close(c.networkShare,0.6);
});

test('mtb_rating maps GraphHopper values to mtb:scale', () => {
  const c=bikeCharacter({distance:1000,points:{coordinates:line(11)},instructions:[],details:{mtb_rating:[[0,5,0],[5,8,2],[8,10,3]]}});
  assert.equal(c.technicalMaximum,2);
});

test('sustained gradient uses at least a 200 m window', () => {
  // 1 km flat, then 300 m at 8 %, with one 10 m spike that a short window would read as 10 %.
  const elevations=[0,0,0,10,0,0,0,0,0,0,0,8,16,24];
  const coordinates=elevations.map((e,i)=>[10,50+i*STEP,e]);
  close(maximumSustainedGradient(coordinates),0.08,0.002);
  assert.equal(maximumSustainedGradient(coordinates.slice(0,2)),null);
  assert.equal(maximumSustainedGradient(coordinates.map(([x,y])=>[x,y])),null);
});

test('downhill-only routes report zero sustained climb', () => {
  close(maximumSustainedGradient(line(6,i=>100-i*5)),0,1e-9);
});

test('turns per kilometre ignore continue, via and finish', () => {
  const path={distance:2000,instructions:[{sign:0},{sign:2},{sign:-2},{sign:5},{sign:6},{sign:4}]};
  close(turnsPerKilometer(path),1.5);
  assert.equal(turnsPerKilometer({distance:0,instructions:[]}),null);
});

test('climb per kilometre uses provider ascent', () => {
  const c=bikeCharacter({distance:2000,ascend:30,points:{coordinates:line(21)},instructions:[]});
  close(c.climbPerKm,15);
});
