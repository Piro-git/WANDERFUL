import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { validateDynamicRequest } from '../../src/dynamicResearch/contract.js';
import { distanceMeters, distanceToSegmentMeters, validCoordinate } from '../../src/dynamicResearch/places.js';
import { routeMetrics } from './bench.js';
import { personalTestAccess, remoteBenchClients } from './remote.js';

const requestFile = new URL('../../../docs/route-quality/coverage-live-check/requests.json', import.meta.url);
const production = 'https://backend-zeta-amber-69.vercel.app';
const productionAliases = new Set([production, 'https://backend-piros-projects-7e6430a1.vercel.app',
  'https://backend-git-main-piros-projects-7e6430a1.vercel.app']);
const quotaCode = /^(?:.*(?:rate_limited|quota(?:_.*)?|_session_exhausted)|resource_exhausted|too_many_requests)$/i;
const privateField = /^(?:.*headers?|authorization|cookie|set-cookie|.*token|.*api[_-]?key|password|credential[s]?|email|.*request[_-]?id)$/i;
const publicTransportCode = error => {
  const code = error.cause?.code ?? error.code ?? error.name;
  return typeof code === 'string' && /^(?:[A-Z][A-Z0-9_]{1,39}|AbortError|TimeoutError|TypeError)$/.test(code)
    ? code : 'unknown';
};

function redact(value, token) {
  if (typeof value === 'string') {
    return value.replaceAll(token, '[redacted]')
      .replace(/(?:TrailMindRouteSession|Bearer|Basic)\s+[A-Za-z0-9+/=_.-]+/gi, '[redacted]')
      .replace(/\b(?:AIza[A-Za-z0-9_-]{35}|eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+|[A-Za-z0-9_-]{43})\b/g, '[redacted]')
      .replace(/\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b/gi, '[redacted]')
      .replace(/https?:\/\/[^\s<>"']+/gi, match => {
        try {
          const url = new URL(match);
          if (url.username || url.password || url.search || url.hash) return '[redacted URL]';
        } catch { return '[redacted URL]'; }
        return match;
      });
  }
  if (Array.isArray(value)) return value.map(item => redact(item, token));
  if (value && typeof value === 'object') return Object.fromEntries(Object.entries(value)
    .filter(([key]) => !privateField.test(key))
    .map(([key, item]) => [redact(key, token), redact(item, token)]));
  return value;
}

function measureRoute(route, request) {
  if (route?.accepted !== true) return null;
  const coordinates = route.path?.points?.coordinates;
  const points = Array.isArray(coordinates) ? coordinates.map(point => ({ longitude: point?.[0], latitude: point?.[1] })) : [];
  const path = points.length >= 2 && points.every(validCoordinate) ? points : null;
  const endpoint = (actual, expected) => {
    if (!actual) return null;
    const meters = distanceMeters(actual, expected);
    return { meters: Math.round(meters * 10) / 10, within100m: meters <= 100 };
  };
  const highlights = (Array.isArray(route.places) ? route.places : []).map(place => {
    let nearest = Infinity;
    if (path && validCoordinate(place.coordinate)) {
      for (let i = 1; i < path.length; i++) {
        nearest = Math.min(nearest, distanceToSegmentMeters(place.coordinate, path[i - 1], path[i]));
      }
    }
    return {
      name: place.name, category: place.category,
      mappedPointToRouteMeters: Number.isFinite(nearest) ? Math.round(nearest * 10) / 10 : null,
      routedTarget: route.stopVisits?.find(visit => visit.placeId === place.id) ?? null
    };
  });
  return {
    geometryProvider: route.geometryProvider ?? null,
    pathPoints: path?.length ?? null,
    start: endpoint(path?.[0], request.anchor),
    end: endpoint(path?.at(-1), request.end ?? request.anchor),
    highlights,
    wishCoverage: route.wishCoverage ?? null,
    qualityReview: route.qualityReview ?? null,
    ...routeMetrics(route, request)
  };
}

async function run() {
  const cases = JSON.parse(readFileSync(requestFile, 'utf8'));
  if (cases.length !== 4 || new Set(cases.map(entry => entry.id)).size !== 4) throw Error('invalid_case_count');
  for (const entry of cases) validateDynamicRequest(entry.body);
  const [configPath, output, productionSha, extra] = process.argv.slice(2);
  if (configPath === '--dry-run' && !output) {
    console.log('Four coverage requests passed schema validation.');
    return;
  }
  if (!configPath || !output || !/^[a-f0-9]{40}$/.test(productionSha ?? '') || extra) {
    throw Error('usage: coverageLive.js <PersonalTest.xcconfig> <new-output-directory> <verified-production-sha>');
  }
  const configured = personalTestAccess(configPath);
  if (!productionAliases.has(configured.origin)) throw Error('personal_test_origin_mismatch');
  const access = { origin: production, token: configured.token };
  mkdirSync(output, { mode: 0o700 });

  const summary = { productionSha, startedAt: new Date().toISOString(), calls: 0, cases: [] };
  const save = (file, data) => writeFileSync(join(output, file), JSON.stringify(data, null, 2) + '\n', { mode: 0o600 });
  let stopReason = null;
  for (const entry of cases) {
    if (stopReason) {
      summary.cases.push({ id: entry.id, state: 'unrun', reason: stopReason });
      continue;
    }
    const result = { id: entry.id, startedAt: new Date().toISOString(), httpStatus: null, body: null };
    const started = performance.now();
    const { plan } = remoteBenchClients(access, { fetchImpl: async (url, options) => {
      summary.calls++;
      try {
        const response = await fetch(url, options);
        result.httpStatus = response.status;
        const text = await response.text();
        const body = JSON.parse(text);
        result.body = redact(body, access.token);
        return { ok: response.ok, status: response.status, json: async () => body };
      } catch (error) {
        if (error instanceof SyntaxError) result.invalidJson = true;
        else result.transportCode = publicTransportCode(error);
        throw error;
      }
    } });
    let state;
    try {
      const route = await plan(entry.body, { signal: AbortSignal.timeout(200_000) });
      state = route.accepted === true ? 'routed' : 'not_accepted';
    } catch {
      state = result.transportCode ? 'transport_error' : result.invalidJson ? 'invalid_json' : 'http_response';
    }
    const error = result.body?.error ?? null;
    const quota = result.httpStatus === 429 || quotaCode.test(error?.code ?? '');
    const rejected = result.httpStatus === 401 || result.httpStatus === 403 ||
      /^(?:authorization_failed|unauthorized|route_session_(?:invalid|expired)|token_(?:invalid|expired))$/.test(error?.code ?? '');
    if (quota) stopReason = 'quota_or_rate_limit';
    if (rejected) {
      stopReason = 'authorization_rejected';
      state = stopReason;
      result.body = null;
    }
    result.elapsedMs = Math.round(performance.now() - started);
    save(`${entry.id}.json`, result);
    const receipt = { id: entry.id, state, httpStatus: result.httpStatus, elapsedMs: result.elapsedMs, error: rejected ? null : error,
      placeResolution: 'fixed_request_coordinates', route: measureRoute(result.body?.route, entry.body),
      ...(result.transportCode ? { transportCode: result.transportCode } : {}) };
    summary.cases.push(receipt);
    save('summary.json', summary);
    console.log(`${entry.id} ${result.httpStatus ?? state} ${result.elapsedMs} ms`);
  }
  summary.completedAt = new Date().toISOString();
  summary.stopReason = stopReason;
  save('summary.json', summary);
}

try {
  await run();
} catch (error) {
  const known = /^(?:invalid_case_count|invalid_request|personal_test_[a-z_]+|usage: coverageLive\.js .*)$/;
  console.error(known.test(error.message) ? error.message : `Coverage run stopped (${publicTransportCode(error)}).`);
  process.exitCode = 1;
}
