import test from 'node:test';
import assert from 'node:assert/strict';
import {sanitizeIntent} from '../src/parseIntent.js';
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
