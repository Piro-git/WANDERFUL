import test from 'node:test';
import assert from 'node:assert/strict';
import {multiDayCountOrNull, parseIntentEndpoint, sanitizeIntent, statedDurationDays} from '../src/parseIntent.js';
import {intentJsonSchema} from '../src/intentSchema.js';

const raw = (prompt, extra = {}) => ({
  activityType: 'hiking', routeType: null, startLocationQuery: null, endLocationQuery: null, regionQuery: null,
  targetDistanceKm: null, targetDurationMinutes: null, difficulty: null, desiredFeatures: [], avoidFeatures: [],
  transportMode: null, rawPrompt: prompt, parserSource: 'remoteAI', confidence: 0.35,
  understanding: {namedTrails: ['Rennsteig']}, ...extra
});

test('the model schema carries a nullable day count of at least two days', () => {
  assert.ok(intentJsonSchema.required.includes('durationDays'));
  assert.deepEqual(intentJsonSchema.properties.durationDays,
    {anyOf: [{type: 'number', minimum: 2, maximum: 30}, {type: 'null'}]});
});

test('a multi-day reading is kept as whole days and only on multi-day intents', () => {
  const prompt = 'Mehrtägige Wanderung auf dem Rennsteig, 3 Tage';
  assert.equal(sanitizeIntent(raw(prompt, {durationDays: 3}), prompt).durationDays, 3);
  assert.equal(sanitizeIntent(raw(prompt, {durationDays: 2.6}), prompt).durationDays, 3);
  // Older readings without the field, and single days, leave the response unchanged.
  for (const durationDays of [undefined, null, 1, 0, 31, 'drei', Number.NaN]) {
    const intent = sanitizeIntent(raw(prompt, durationDays === undefined ? {} : {durationDays}), prompt);
    assert.ok(!('durationDays' in intent), String(durationDays));
  }
});

test('a stated single day wins over a model day count', () => {
  for (const prompt of ['Tagestour im Harz', 'Tageswanderung, 3 Tage Urlaub im Harz', 'A day hike near Boulder', '1-Tag Tour', 'one-day trip']) {
    assert.equal(multiDayCountOrNull(3, prompt), null, prompt);
  }
  for (const prompt of ['3-day hike on the West Highland Way', 'Rennsteig in 3 Tagen wandern', 'two-day hike']) {
    assert.equal(multiDayCountOrNull(3, prompt), 3, prompt);
  }
});

test('the rule parser reads only plainly stated multi-day lengths', () => {
  const cases = [
    ['Mehrtägige Wanderung auf dem Rennsteig, 3 Tage', 3],
    ['drei Tage im Harz wandern', 3],
    ['Zweitägige Tour ab Oberstdorf', 2],
    ['3-tägige Wanderung', 3],
    ['Mehrtageswanderung von Eisenach nach Blankenstein', 2],
    ['3-day hike on the West Highland Way', 3],
    ['hike for 5 days in the Lake District', 5],
    ['multi-day hike in the Dolomites', 2],
    ['over multiple days in the Alps', 2],
    // Not a multi-day length.
    ['In 3 Tagen eine Runde ab Ilsenburg', null],
    ['Hike in 3 days near Boulder', null],
    ['Wanderung in den nächsten 3 Tagen', null],
    ['A hike in the next 3 days', null],
    ['3 hours trail run', null],
    ['3 Stunden wandern', null],
    ['15 km Runde ab Ilsenburg', null],
    ['Tagestour, 20 km', null],
    ['A day hike near Boulder', null],
    ['1 day hike', null],
    ['Wochenendwanderung im Harz', null]
  ];
  for (const [prompt, days] of cases) assert.equal(statedDurationDays(prompt.toLowerCase()), days, prompt);
});

test('the deterministic local intent carries the day count', async () => {
  const env = {NODE_ENV: 'test', INTENT_ALLOW_DETERMINISTIC_MOCK: 'true'};
  const trip = await parseIntentEndpoint({prompt: 'Mehrtägige Wanderung von Eisenach nach Blankenstein, 3 Tage', locale: 'de'}, {env});
  assert.equal(trip.durationDays, 3);
  const day = await parseIntentEndpoint({prompt: 'Entspannte Rundwanderung um Schierke, 3 Stunden', locale: 'de'}, {env});
  assert.ok(!('durationDays' in day));
});
