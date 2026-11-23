import assert from "node:assert/strict";
import { describe, it } from "node:test";
import {
  buildGraphHopperRequest,
  createGraphHopperProvider, FLEXIBLE_REJECTION_MEMORY_MS } from "../src/routing/graphHopperProvider.js";
import { validateRouteRequest } from "../src/routing/routeValidation.js";
import {
  alternativeRouteRequest,
  graphHopperResponse,
  loopRequest,
  multiPointLoopRequest,
  pointToPointRequest,
  routePath
} from "./routeTestSupport.js";

const API_KEY = "provider-secret-for-tests";
const CONFIGURATION = {
  apiKey: API_KEY,
  baseUrl: "https://graphhopper.com/api/1",
  timeoutMs: 30_000
};

describe("GraphHopper provider", () => {
  it("converts named coordinates to longitude/latitude upstream", () => {
    const request = validateRouteRequest(pointToPointRequest());
    const upstream = buildGraphHopperRequest(request, CONFIGURATION);
    const body = JSON.parse(upstream.init.body);
    assert.deepEqual(body.points, [[10.678, 51.866], [10.653, 51.765]]);
    assert.equal(body.points_encoded, false);
    assert.equal(body.elevation, true);
    assert.equal(body.instructions, true);
  });

  it("constructs supported alternative-route settings without free-plan flexible mode", () => {
    const request = validateRouteRequest(alternativeRouteRequest());
    const body = JSON.parse(buildGraphHopperRequest(request, CONFIGURATION).init.body);
    assert.equal(body.algorithm, "alternative_route");
    assert.equal(body["alternative_route.max_paths"], 3);
    assert.equal(body["alternative_route.max_weight_factor"], 1.4);
    assert.equal(body["alternative_route.max_share_factor"], 0.65);
    assert.equal("ch.disable" in body, false);
  });

  it("requests unsimplified geometry only for the internal strict-geometry lane", () => {
    for (const fixture of [pointToPointRequest, loopRequest, alternativeRouteRequest, multiPointLoopRequest]) {
      const request = validateRouteRequest(fixture());
      const regular = JSON.parse(buildGraphHopperRequest(request, CONFIGURATION).init.body);
      const strict = JSON.parse(buildGraphHopperRequest(request, CONFIGURATION, { unsimplifiedGeometry: true }).init.body);
      assert.equal(regular.way_point_max_distance, undefined);
      assert.deepEqual(strict, { ...regular, way_point_max_distance: 0 });
    }
  });

  it("constructs supported round-trip settings without free-plan flexible mode", () => {
    const request = validateRouteRequest(loopRequest());
    const body = JSON.parse(buildGraphHopperRequest(request, CONFIGURATION).init.body);
    assert.equal(body.algorithm, "round_trip");
    assert.equal(body["round_trip.distance"], 15_000);
    assert.equal(body["round_trip.seed"], 11);
    assert.equal("ch.disable" in body, false);
  });

  it("keeps standard multi-point loop fallbacks out of flexible mode", () => {
    const request = validateRouteRequest(multiPointLoopRequest());
    const body = JSON.parse(buildGraphHopperRequest(request, CONFIGURATION).init.body);
    assert.deepEqual(body.points, [
      [10.678, 51.866],
      [10.72, 51.89],
      [10.71, 51.84],
      [10.678, 51.866]
    ]);
    assert.equal("algorithm" in body, false);
    assert.equal("round_trip.distance" in body, false);
    assert.equal("ch.disable" in body, false);
    assert.equal("custom_model" in body, false);
  });

  it("constructs a server-owned custom model from typed preferences", () => {
    const request = validateRouteRequest(alternativeRouteRequest({
      preferences: {
        activityType: "trailRunning",
        avoid: ["majorRoads", "steepClimbs"],
        difficulty: "easy"
      }
    }));
    const body = JSON.parse(buildGraphHopperRequest(request, CONFIGURATION).init.body);
    assert.equal(body["ch.disable"], true);
    assert.ok(body.custom_model.priority.some((item) => item.if.includes("RESIDENTIAL") && Number(item.multiply_by) < 1));
    assert.ok(body.custom_model.priority.some((item) => item.if.includes("FOOTWAY") && item.if.includes("ASPHALT") && Number(item.multiply_by) < 1));
    assert.ok(body.custom_model.priority.some((item) => item.if.includes("max_slope")));
    assert.equal(body.custom_model.distance_influence, 70);
    assert.equal(body["alternative_route.max_share_factor"], 0.65);
  });

  it("enables flexible mode for a shaped via-point loop", () => {
    const shaped = JSON.parse(buildGraphHopperRequest(
      validateRouteRequest(multiPointLoopRequest({
        preferences: { activityType: "hiking", avoid: ["steepClimbs"] },
        passThrough: true
      })),
      CONFIGURATION
    ).init.body);
    assert.equal(shaped.pass_through, true);
    assert.equal(shaped["ch.disable"], true);
    assert.ok(shaped.custom_model.priority.some((item) => item.if.includes("max_slope")));
    assert.equal("distance_influence" in shaped.custom_model, false);
    assert.equal("algorithm" in shaped, false);

    const plain = JSON.parse(buildGraphHopperRequest(
      validateRouteRequest(multiPointLoopRequest()),
      CONFIGURATION
    ).init.body);
    assert.equal("pass_through" in plain, false);
    assert.equal("ch.disable" in plain, false);
  });

  it("adds the API key only to the fixed upstream URL", async () => {
    const calls = [];
    const provider = createGraphHopperProvider({
      env: { GRAPHHOPPER_API_KEY: API_KEY },
      fetchImpl: async (url, init) => {
        calls.push({ url, init });
        return Response.json(graphHopperResponse());
      }
    });
    const result = await provider.route(validateRouteRequest(pointToPointRequest()));
    assert.equal(calls[0].url.origin, "https://graphhopper.com");
    assert.equal(calls[0].url.pathname, "/api/1/route");
    assert.equal(calls[0].url.searchParams.get("key"), API_KEY);
    assert.equal(calls[0].init.redirect, "manual");
    assert.equal(calls[0].init.body.includes(API_KEY), false);
    assert.equal(JSON.stringify(result).includes(API_KEY), false);
  });

  it("preserves successful geometry and route statistics unchanged", async () => {
    const path = routePath();
    const snapped = { type: "MultiPoint", coordinates: [[10.678, 51.866], [10.653, 51.765]] };
    const provider = providerReturning(graphHopperResponse([path], { snapped_waypoints: snapped }));
    const result = await provider.route(validateRouteRequest(pointToPointRequest()));
    assert.deepEqual(result.paths[0], path);
    assert.deepEqual(result.snapped_waypoints, snapped);
  });

  it("removes only the padding around instruction text and street names", async () => {
    // A Harz MTB loop failed malformed_geometry five times on a padded instruction text.
    const padded = routePath({ instructions: [
      { text: " Links abbiegen auf Hexenstieg ", street_name: "Hexenstieg\u00a0", distance: 100, time: 60_000, interval: [0, 1], sign: -2 }
    ] });
    const result = await providerReturning(graphHopperResponse([padded])).route(validateRouteRequest(pointToPointRequest()));
    assert.deepEqual(result.paths[0].instructions, [
      { text: "Links abbiegen auf Hexenstieg", street_name: "Hexenstieg", distance: 100, time: 60_000, interval: [0, 1], sign: -2 }
    ]);
    const { validateResearchGuidedRoutePathV1 } = await import("../src/routeResearch/routedAlternativesContract.js");
    assert.doesNotThrow(() => validateResearchGuidedRoutePathV1(result.paths[0]));
    assert.throws(() => validateResearchGuidedRoutePathV1(padded), "the validator itself stays strict");
  });

  it("drops unexpected provider fields rather than reflecting secrets", async () => {
    const provider = providerReturning(graphHopperResponse([{ ...routePath(), debug: API_KEY }], { debug: API_KEY }));
    const result = await provider.route(validateRouteRequest(pointToPointRequest()));
    assert.equal(JSON.stringify(result).includes(API_KEY), false);
    assert.equal("debug" in result.paths[0], false);
  });

  it("returns a safe missing-configuration error", async () => {
    const provider = createGraphHopperProvider({ env: {}, fetchImpl: async () => assert.fail("fetch called") });
    await assert.rejects(
      provider.route(validateRouteRequest(pointToPointRequest())),
      (error) => error.code === "configuration_missing" && !error.message.includes(API_KEY)
    );
  });

  it("normalizes provider timeouts", async () => {
    const provider = createGraphHopperProvider({
      env: { GRAPHHOPPER_API_KEY: API_KEY, ROUTE_REQUEST_TIMEOUT_MS: "1000" },
      setTimeoutImpl(callback) {
        queueMicrotask(callback);
        return 1;
      },
      clearTimeoutImpl() {},
      fetchImpl: async (_url, init) => new Promise((_resolve, reject) => {
        init.signal.addEventListener("abort", () => reject(abortError()), { once: true });
      })
    });
    await assert.rejects(
      provider.route(validateRouteRequest(pointToPointRequest())),
      (error) => error.code === "route_timed_out" && error.statusCode === 504
    );
  });

  it("normalizes provider rate limits", async () => {
    const provider = providerReturning({ message: "quota details" }, 429);
    await assert.rejects(
      provider.route(validateRouteRequest(pointToPointRequest())),
      (error) => error.code === "routing_rate_limited" && !error.message.includes("quota")
    );
  });

  it("normalizes provider authentication failures as server configuration", async () => {
    for (const status of [401, 403]) {
      const provider = providerReturning({ message: "provider credential rejected" }, status);
      await assert.rejects(
        provider.route(validateRouteRequest(pointToPointRequest())),
        (error) => error.code === "configuration_missing" && error.statusCode === 503
      );
    }
  });

  it("preserves flexible-mode failures for routing fallback", async () => {
    const provider = providerReturning({ message: "Flexible mode unavailable" }, 400);
    await assert.rejects(
      provider.route(validateRouteRequest(pointToPointRequest())),
      (error) => error.code === "flexible_mode_unavailable" && error.statusCode === 422
    );
  });

  it("routes a shaped via-point loop in standard mode when the plan has no flexible mode", async () => {
    const bodies = [];
    const provider = createGraphHopperProvider({
      env: { GRAPHHOPPER_API_KEY: API_KEY },
      fetchImpl: async (_url, init) => {
        const body = JSON.parse(init.body);
        bodies.push(body);
        return body["ch.disable"] === true
          ? Response.json({ message: "Flexible mode unavailable" }, { status: 400 })
          : Response.json(graphHopperResponse());
      }
    });
    const result = await provider.route(validateRouteRequest(multiPointLoopRequest({
      preferences: { activityType: "hiking", avoid: ["steepClimbs"] },
      passThrough: true
    })));

    assert.ok(result);
    assert.equal(bodies.length, 2);
    assert.equal(bodies[0]["ch.disable"], true);
    assert.equal(bodies[0].pass_through, true);
    assert.deepEqual(bodies[1].points, bodies[0].points);
    assert.equal("ch.disable" in bodies[1], false);
    assert.equal("pass_through" in bodies[1], false);
    assert.equal("custom_model" in bodies[1], false);
  });

  it("remembers a flexible-mode rejection instead of paying for it on every request", async () => {
    let clock = 0;
    const bodies = [];
    const provider = createGraphHopperProvider({
      env: { GRAPHHOPPER_API_KEY: API_KEY },
      now: () => clock,
      fetchImpl: async (_url, init) => {
        const body = JSON.parse(init.body);
        bodies.push(body);
        return body["ch.disable"] === true
          ? Response.json({ message: "Flexible mode unavailable" }, { status: 400 })
          : Response.json(graphHopperResponse());
      }
    });
    const shaped = () => validateRouteRequest(multiPointLoopRequest({
      preferences: { activityType: "hiking", avoid: ["steepClimbs"] },
      passThrough: true
    }));
    await provider.route(shaped());
    await provider.route(shaped());
    assert.deepEqual(bodies.map((b) => b["ch.disable"] === true), [true, false, false]);
    clock += FLEXIBLE_REJECTION_MEMORY_MS;
    await provider.route(shaped());
    assert.deepEqual(bodies.slice(3).map((b) => b["ch.disable"] === true), [true, false], "tried again after the window");
  });

  it("normalizes provider no-route responses", async () => {
    const provider = providerReturning({ message: "Connection not found between points" }, 400);
    await assert.rejects(
      provider.route(validateRouteRequest(pointToPointRequest())),
      (error) => error.code === "route_not_found" && error.statusCode === 422
    );
  });

  it("keeps supported-parameter rejections fallback-compatible", async () => {
    const provider = providerReturning({ message: "custom model rejected" }, 400);
    await assert.rejects(
      provider.route(validateRouteRequest(pointToPointRequest())),
      (error) => error.code === "invalid_request" && error.statusCode === 400
    );
  });

  it("normalizes malformed successful responses", async () => {
    for (const payload of [{ paths: "invalid" }, { paths: [{}] }]) {
      const provider = providerReturning(payload);
      await assert.rejects(
        provider.route(validateRouteRequest(pointToPointRequest())),
        (error) => error.code === "routing_unavailable"
      );
    }
  });

  it("rejects successful responses with out-of-range geometry", async () => {
    const provider = providerReturning(graphHopperResponse([
      routePath({
        points: { type: "LineString", coordinates: [[181, 51], [10, 51]] }
      })
    ]));
    await assert.rejects(
      provider.route(validateRouteRequest(pointToPointRequest())),
      (error) => error.code === "routing_unavailable"
    );
  });

  it("handles an already-aborted request without calling the provider", async () => {
    let fetchCalled = false;
    const provider = createGraphHopperProvider({
      env: { GRAPHHOPPER_API_KEY: API_KEY },
      fetchImpl: async () => {
        fetchCalled = true;
        return Response.json(graphHopperResponse());
      }
    });
    const client = new AbortController();
    client.abort();
    await assert.rejects(
      provider.route(validateRouteRequest(pointToPointRequest()), { signal: client.signal }),
      (error) => error.code === "request_cancelled"
    );
    assert.equal(fetchCalled, false);
  });

  it("normalizes provider server errors without leaking provider bodies or keys", async () => {
    const provider = providerReturning({ message: `internal ${API_KEY}` }, 500);
    await assert.rejects(
      provider.route(validateRouteRequest(pointToPointRequest())),
      (error) => error.code === "routing_unavailable" && !error.message.includes(API_KEY)
    );
  });

  it("aborts upstream fetch when the client disconnects", async () => {
    let upstreamAborted = false;
    const provider = createGraphHopperProvider({
      env: { GRAPHHOPPER_API_KEY: API_KEY },
      fetchImpl: async (_url, init) => new Promise((_resolve, reject) => {
        init.signal.addEventListener("abort", () => {
          upstreamAborted = true;
          reject(abortError());
        }, { once: true });
      })
    });
    const client = new AbortController();
    const pending = provider.route(validateRouteRequest(pointToPointRequest()), { signal: client.signal });
    client.abort();
    await assert.rejects(pending, (error) => error.code === "request_cancelled");
    assert.equal(upstreamAborted, true);
  });
});

function providerReturning(payload, status = 200) {
  return createGraphHopperProvider({
    env: { GRAPHHOPPER_API_KEY: API_KEY },
    fetchImpl: async () => Response.json(payload, { status })
  });
}

function abortError() {
  return Object.assign(new Error("aborted"), { name: "AbortError" });
}
