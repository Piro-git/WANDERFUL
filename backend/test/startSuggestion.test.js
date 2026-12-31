import test from 'node:test';
import assert from 'node:assert/strict';
import {parseIntentEndpoint,sanitizeIntent} from '../src/parseIntent.js';
import {intentJsonSchema} from '../src/intentSchema.js';

// A request that names only an area ("Sächsische Schweiz", "Harz") gets a start suggested by the
// model instead of a question. The suggestion never replaces a place the user wrote.

const raw = (prompt, extra = {}) => ({
  activityType: 'hiking', routeType: null, startLocationQuery: null, endLocationQuery: null, regionQuery: null,
  targetDistanceKm: null, targetDurationMinutes: null, durationDays: null, startSuggestion: null,
  difficulty: null, desiredFeatures: [], avoidFeatures: [], transportMode: null, bikeType: null, bikeAssist: null,
  rawPrompt: prompt, parserSource: 'remoteAI', confidence: 0.6, understanding: {}, ...extra
});

const SAXON_PROMPT = 'Ich möchte in der Sächsischen Schweiz mit ein paar Freunden wandern gehen, am besten 3 Tage oder so';
const saxonSuggestion = {
  startLocationQuery: 'Stadt Wehlen, Sächsische Schweiz',
  endLocationQuery: 'Bad Schandau, Sächsische Schweiz',
  reason: 'Über die Bastei und die Schrammsteine, Start und Ziel mit der S-Bahn erreichbar.'
};

test('the model schema carries a nullable start suggestion', () => {
  assert.ok(intentJsonSchema.required.includes('startSuggestion'));
  const object = intentJsonSchema.properties.startSuggestion.anyOf[0];
  assert.deepEqual(object.required, ['startLocationQuery', 'endLocationQuery', 'reason']);
  assert.equal(object.additionalProperties, false);
  assert.deepEqual(intentJsonSchema.properties.startSuggestion.anyOf[1], {type: 'null'});
});

test('a multi-day trip in an area keeps the suggested start and end', () => {
  const intent = sanitizeIntent(raw(SAXON_PROMPT, {
    regionQuery: 'Sächsische Schweiz', durationDays: 3, startSuggestion: saxonSuggestion
  }), SAXON_PROMPT);
  // A multi-day trip in an area is no inferred loop: the app plans it from a start to an end.
  assert.equal(intent.routeType, null);
  assert.equal(intent.startLocationQuery, null, 'the user named no start');
  assert.equal(intent.regionQuery, 'Sächsische Schweiz');
  assert.equal(intent.durationDays, 3);
  assert.deepEqual(intent.startSuggestion, {...saxonSuggestion, reason: null});
});

test('a loop in an area keeps only the suggested start', () => {
  const prompt = 'Halbtageswanderung in der Sächsischen Schweiz mit Hund';
  const intent = sanitizeIntent(raw(prompt, {
    routeType: 'loop', regionQuery: 'Sächsische Schweiz', startSuggestion: saxonSuggestion
  }), prompt);
  // The loop repair copies the area into the start; that is no start of the user's own.
  assert.equal(intent.startLocationQuery, 'Sächsische Schweiz');
  assert.deepEqual(intent.startSuggestion, {...saxonSuggestion, endLocationQuery: null, reason: null});
});

test('a journey in an area keeps the suggested end', () => {
  const prompt = 'Streckenwanderung im Harz';
  const intent = sanitizeIntent(raw(prompt, {
    routeType: 'pointToPoint', regionQuery: 'Harz',
    startSuggestion: {startLocationQuery: 'Ilsenburg, Harz', endLocationQuery: 'Schierke, Harz', reason: null}
  }), prompt);
  assert.deepEqual(intent.startSuggestion, {startLocationQuery: 'Ilsenburg, Harz', endLocationQuery: 'Schierke, Harz', reason: null});
});

test('a start the user wrote always wins over a suggestion', () => {
  const prompt = '3 Tage im Harz wandern ab Wernigerode';
  const intent = sanitizeIntent(raw(prompt, {
    startLocationQuery: 'Wernigerode, Harz', regionQuery: 'Harz', durationDays: 3,
    startSuggestion: {startLocationQuery: 'Ilsenburg, Harz', endLocationQuery: 'Thale, Harz', reason: 'x'}
  }), prompt);
  assert.equal(intent.startLocationQuery, 'Wernigerode, Harz');
  assert.equal(intent.startSuggestion, undefined);
});

test('an outing from the user\'s own start gets the suggested end when it is open', () => {
  for (const [prompt, extra] of [
    ['Streckenwanderung ab Schmilka mit offenem Ziel, ungefähr 15 km', {routeType: 'pointToPoint', targetDistanceKm: 15}],
    ['3-tägige Wanderung ab Schmilka mit offenem Ziel', {durationDays: 3}]
  ]) {
    const intent = sanitizeIntent(raw(prompt, {
      startLocationQuery: 'Schmilka', ...extra,
      startSuggestion: {startLocationQuery: 'Schmilka, Sächsische Schweiz', endLocationQuery: 'Bad Schandau', reason: 'x'}
    }), prompt, {locale: 'de'});
    assert.equal(intent.startLocationQuery, 'Schmilka');
    assert.equal(intent.endLocationQuery, null, 'the end is only a suggestion');
    assert.deepEqual(intent.startSuggestion, {startLocationQuery: 'Schmilka', endLocationQuery: 'Bad Schandau', reason: 'Vorschlag für das Ziel.'});
  }
});

test('the app\'s sentence for an open journey is never read as a loop', () => {
  for (const [prompt, activityType] of [
    ['Radtour als Strecke ab Lüneburg mit offenem Ziel, ungefähr 40 km', 'biking'],
    ['One-way trail run from Lüneburg with an open finish, about 12 km', 'trailRunning'],
    ['3-tägige Wanderung ab Lüneburg mit offenem Ziel', 'hiking']
  ]) {
    const intent = sanitizeIntent(raw(prompt, {
      activityType, routeType: 'loop', startLocationQuery: 'Lüneburg',
      startSuggestion: {startLocationQuery: 'Lüneburg', endLocationQuery: 'Bad Bevensen', reason: null}
    }), prompt, {locale: 'de'});
    assert.equal(intent.routeType, 'pointToPoint', prompt);
    assert.equal(intent.startSuggestion?.endLocationQuery, 'Bad Bevensen', prompt);
  }
  const loop = 'Runde als Strecke ab Lüneburg';
  assert.equal(sanitizeIntent(raw(loop, {routeType: 'loop', startLocationQuery: 'Lüneburg'}), loop).routeType, 'loop', 'a stated loop stays one');
});

test('an open end is dropped for a loop, a named end, the same place or near me', () => {
  const suggestion = (prompt, extra, endLocationQuery = 'Thale') => sanitizeIntent(raw(prompt, {
    ...extra, startSuggestion: {startLocationQuery: extra.startLocationQuery, endLocationQuery, reason: null}
  }), prompt).startSuggestion;
  assert.equal(suggestion('Rundwanderung ab Ilsenburg', {routeType: 'loop', startLocationQuery: 'Ilsenburg'}), undefined);
  assert.equal(suggestion('Von Ilsenburg nach Schierke', {routeType: 'pointToPoint', startLocationQuery: 'Ilsenburg', endLocationQuery: 'Schierke'}), undefined);
  assert.equal(suggestion('Streckenwanderung ab Ilsenburg', {routeType: 'pointToPoint', startLocationQuery: 'Ilsenburg'}, 'Ilsenburg, Harz'), undefined);
  assert.equal(suggestion('Streckenwanderung bei mir', {routeType: 'pointToPoint', startLocationQuery: 'bei mir'}), undefined);
});

test('no area means no suggestion', () => {
  for (const prompt of ['3 Tage wandern', 'Wanderung bei mir in der Nähe']) {
    const intent = sanitizeIntent(raw(prompt, {
      startSuggestion: {startLocationQuery: 'Ilsenburg', endLocationQuery: null, reason: null}
    }), prompt);
    assert.equal(intent.startSuggestion, undefined, prompt);
  }
});

test('an area the user never wrote does not unlock a suggestion', () => {
  const prompt = '3 Tage wandern mit Freunden';
  const intent = sanitizeIntent(raw(prompt, {
    regionQuery: 'Harz', durationDays: 3,
    startSuggestion: {startLocationQuery: 'Ilsenburg, Harz', endLocationQuery: 'Thale, Harz', reason: null}
  }), prompt);
  assert.equal(intent.regionQuery, null);
  assert.equal(intent.startSuggestion, undefined);
});

test('a suggestion that is only the area, near me, or the same place twice is dropped', () => {
  const prompt = '3 Tage im Harz wandern';
  const base = {regionQuery: 'Harz', durationDays: 3};
  const suggested = (startLocationQuery, endLocationQuery) => sanitizeIntent(raw(prompt, {
    ...base, startSuggestion: {startLocationQuery, endLocationQuery, reason: null}
  }), prompt).startSuggestion;
  assert.equal(suggested('Harz', 'Thale'), undefined);
  assert.equal(suggested('Harz, Deutschland', 'Thale'), undefined);
  assert.equal(suggested('near me', 'Thale'), undefined);
  assert.equal(suggested('', 'Thale'), undefined);
  assert.deepEqual(suggested('Ilsenburg, Harz', 'Ilsenburg'),
    {startLocationQuery: 'Ilsenburg, Harz', endLocationQuery: null, reason: null});
  assert.deepEqual(suggested('Ilsenburg, Harz', 'Harz'),
    {startLocationQuery: 'Ilsenburg, Harz', endLocationQuery: null, reason: null});
});

test('a suggested start equal to the user\'s own destination is dropped', () => {
  const prompt = 'Im Harz nach Thale wandern';
  const intent = sanitizeIntent(raw(prompt, {
    routeType: 'pointToPoint', regionQuery: 'Harz', endLocationQuery: 'Thale',
    startSuggestion: {startLocationQuery: 'Thale, Harz', endLocationQuery: null, reason: null}
  }), prompt);
  assert.equal(intent.startSuggestion, undefined);
});

test('suggestion texts are bounded and cleaned of markup', () => {
  const prompt = '3 Tage im Harz wandern';
  const intent = sanitizeIntent(raw(prompt, {
    regionQuery: 'Harz', durationDays: 3,
    startSuggestion: {startLocationQuery: 'Ilsenburg <b>', endLocationQuery: 'x'.repeat(200), reason: 'r'.repeat(161)}
  }), prompt);
  assert.equal(intent.startSuggestion.startLocationQuery, 'Ilsenburg b');
  assert.equal(intent.startSuggestion.endLocationQuery, null);
  assert.equal(intent.startSuggestion.reason, null);
});

test('a malformed suggestion is ignored, never a failed reading', () => {
  const prompt = '3 Tage im Harz wandern';
  for (const startSuggestion of ['Ilsenburg', ['Ilsenburg'], 42, {startLocationQuery: 7}]) {
    const intent = sanitizeIntent(raw(prompt, {regionQuery: 'Harz', durationDays: 3, startSuggestion}), prompt);
    assert.equal(intent.startSuggestion, undefined);
    assert.equal(intent.regionQuery, 'Harz');
  }
});

test('a proposed hiking corridor cannot promise a summit or turn it into a required stop', () => {
  const prompt = 'Ich möchte mit Freunden drei Tage im Harz wandern.';
  const endpoints = {startLocationQuery: 'Ilsenburg, Harz', endLocationQuery: 'Thale, Harz'};
  const intent = sanitizeIntent(raw(prompt, {
    regionQuery: 'Harz', durationDays: 3,
    startSuggestion: {...endpoints, reason: 'Führt über den Brocken und durch das Bodetal.'}
  }), prompt);
  assert.deepEqual(intent.startSuggestion, {...endpoints, reason: null});
  assert.deepEqual(intent.understanding.mustVisitPlaces, []);
  for (const [locale, reason] of [['de', 'Vorschlag für eine Streckenwanderung.'], ['en', 'Suggested point-to-point hike.']]) {
    const localized = sanitizeIntent(raw(prompt, {
      regionQuery: 'Harz', durationDays: 3,
      startSuggestion: {...endpoints, reason: 'Führt über den Brocken und durch das Bodetal.'}
    }), prompt, {locale});
    assert.deepEqual(localized.startSuggestion, {...endpoints, reason});
  }
});

test('other activities retain a short suggested start explanation', () => {
  const prompt = 'Radtour im Harz';
  const startSuggestion = {startLocationQuery: 'Ilsenburg, Harz', endLocationQuery: null, reason: 'Start am Ortsrand.'};
  const intent = sanitizeIntent(raw(prompt, {
    regionQuery: 'Harz', activityType: 'biking', routeType: 'loop', startSuggestion
  }), prompt);
  assert.deepEqual(intent.startSuggestion, startSuggestion);
});

test('woodland area can repeat a loop start but cannot displace explicit departures',()=>{
  const startSuggestion={startLocationQuery:'Tiergarten, Lüneburg',endLocationQuery:null,reason:null};
  const loop={routeType:'loop',startLocationQuery:'Lüneburg',desiredFeatures:['forest'],startSuggestion};
  for(const prompt of ['Waldwanderung bei Lüneburg','Wandern in der Nähe von Lüneburg','Hike near Lüneburg']) {
    const result=sanitizeIntent(raw(prompt,loop),prompt);
    assert.equal(result.regionQuery,'Lüneburg');
    assert.equal(result.startSuggestion?.startLocationQuery,startSuggestion.startLocationQuery);
  }
  for(const prompt of ['ab Lüneburg','from Lüneburg','bei Lüneburg ab Bahnhof','near me in Lüneburg']) {
    assert.equal(sanitizeIntent(raw(prompt,{...loop,regionQuery:'Lüneburg'}),prompt).startSuggestion,undefined);
  }
});

test('Google forest proposals stay out of the app when the lookup is disabled or fails',async()=>{
  const prompt='12 km Waldwanderung bei Lüneburg';
  const model=raw(prompt,{routeType:'loop',regionQuery:'Lüneburg',desiredFeatures:['forest'],
    startSuggestion:{startLocationQuery:'Tiergarten, Lüneburg',endLocationQuery:null,reason:null}});
  for(const enabled of [false,true]) {
    const env={AI_PROVIDER:'google',GOOGLE_API_KEY:'fixture',GEOAPIFY_API_KEY:'fixture',
      DYNAMIC_HIKING_JUNCTIONS_ARCHIVE:'https://maps.example.org/trails',DYNAMIC_HIKING_STARTS:enabled?'enabled':''};
    let calls=0;
    const fetchImpl=async()=>{
      if(++calls>1)throw new Error('offline');
      return Response.json({status:'completed',steps:[{type:'model_output',content:[{type:'text',text:JSON.stringify(model)}]}]});
    };
    const result=await parseIntentEndpoint({prompt,locale:'de'},{env,fetchImpl});
    assert.equal(result.regionQuery,'Lüneburg');
    assert.equal(result.startSuggestion,undefined);
    assert.equal(calls,enabled?2:1);
  }
});

// One unmistakable sight is enough to know where a day hike belongs.
const overBrocken = (prompt, extra = {}) => sanitizeIntent(raw(prompt, {
  routeType: 'loop', confidence: 0.7, understanding: {mustVisitPlaces: ['Brocken']},
  startSuggestion: {startLocationQuery: 'Schierke, Harz', endLocationQuery: null, reason: null}, ...extra
}), prompt);

test('a named summit without an area or a start gets a suggested start', () => {
  const intent = overBrocken('Eine Runde über den Brocken');
  assert.deepEqual(intent.startSuggestion, {startLocationQuery: 'Schierke, Harz', endLocationQuery: null, reason: null});
  assert.equal(intent.startLocationQuery, null);
  assert.equal(intent.regionQuery, null);
  assert.equal(intent.confidence, 0.7);
  // Without a suggestion the place is still missing.
  assert.equal(overBrocken('Eine Runde über den Brocken', {startSuggestion: null}).confidence, 0.35);
});

test('a sight never overrides a start, a position, several days or an invented place', () => {
  assert.equal(overBrocken('Runde ab Ilsenburg über den Brocken', {startLocationQuery: 'Ilsenburg'}).startSuggestion, undefined);
  assert.equal(overBrocken('Runde bei mir über den Brocken').startSuggestion, undefined);
  assert.equal(overBrocken('3 Tage über den Brocken', {routeType: null, durationDays: 3}).startSuggestion, undefined);
  assert.equal(overBrocken('Eine Runde über einen Gipfel').startSuggestion, undefined, 'the user never wrote Brocken');
  assert.equal(overBrocken('Runde über Brocken und Wurmberg', {understanding: {mustVisitPlaces: ['Brocken', 'Wurmberg']}}).startSuggestion, undefined);
  assert.equal(overBrocken('Eine Runde über den Brocken', {startSuggestion: {startLocationQuery: 'Brocken, Harz', endLocationQuery: null, reason: null}}).startSuggestion, undefined);
});

test('a forest walk in a town names an area, any other walk there a start', () => {
  const inTown = (prompt, desiredFeatures) => sanitizeIntent(raw(prompt, {routeType: 'loop', startLocationQuery: 'Lüneburg', desiredFeatures}), prompt);
  for (const prompt of ['Waldrunde in Lüneburg', 'Waldspaziergang rund um Lüneburg', 'Durch den Wald um Lüneburg']) {
    assert.equal(inTown(prompt, ['forest']).regionQuery, 'Lüneburg');
  }
  assert.equal(inTown('Spaziergang in Lüneburg', []).regionQuery, null);
  assert.equal(inTown('Waldrunde ab Lüneburg', ['forest']).regionQuery, null);
});

test('two swapped letters are one typing slip', () => {
  const prompt = 'Eine Runde über den Brocken, Illsneburg';
  assert.equal(overBrocken(prompt, {startLocationQuery: 'Ilsenburg'}).startLocationQuery, 'Ilsenburg');
  assert.equal(overBrocken('Eine Runde ab Goslar', {startLocationQuery: 'Ilsenburg'}).startLocationQuery, null);
});

test('the article before a place is not part of its name', () => {
  const around = (prompt) => sanitizeIntent(raw(prompt, {routeType: 'loop'}), prompt).startLocationQuery;
  assert.equal(around('Eine Runde um den Eibsee'), 'Eibsee');
  assert.equal(around('A loop around the Serpentine'), 'Serpentine');
  assert.equal(around('Eine Runde ab Den Haag'), 'Den Haag');
});
