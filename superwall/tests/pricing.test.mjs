import assert from "node:assert/strict";
import test from "node:test";
import { build } from "esbuild";
import { JSDOM } from "jsdom";
import { createRequire } from "node:module";
import { act, createElement } from "react";
import { createRoot } from "react-dom/client";

// Render the actual paywall against a controllable host, with both shipping catalogs.
const path = "./paywalls/wanderful-dein-n-chstes-abenteuer";
const { outputFiles } = await build({
  stdin: {
    contents: `export { default as Paywall } from "${path}/app/index.tsx";
      export { default as en } from "${path}/messages/en.ts";
      export { default as de } from "${path}/messages/de.ts";`,
    resolveDir: process.cwd(),
  },
  bundle: true, write: false, platform: "node", packages: "external", jsx: "automatic",
});
const require = createRequire(import.meta.url);
const bundle = {};
const host = {};
const hooks = {
  useProducts: () => ({ getProduct: key => host.products[key] }),
  usePurchase: () => ({ purchase: async key => { host.bought.push(key); return { status: "completed" }; } }),
  useActions: () => ({
    requestCallback: async name => { host.callbacks.push(name); return { status: host.retryStatus }; },
    close: () => { host.closed++; },
    openUrl: url => host.links.push(url),
    restore: async () => { host.restored++; return { status: "restored" }; },
  }),
  useSuperwallSnapshot: () => ({ paywall: {} }),
  useVariables: () => ({ device: host.device, params: host.params }),
  useHaptics: () => ({ selection() {}, light() {}, success() {} }),
  useIntroductoryOffer: () => ({ eligible: host.eligible }),
  useTranslation: () => ({
    locale: host.lang,
    t: (key, args) => key.split(".").reduce((o, k) => o[k], bundle.exports[host.lang])
      .replace(/\{(\w+)\}/g, (_, k) => args[k]),
  }),
};
new Function("module", "require", outputFiles[0].text)(bundle, id => id === "superwall/hooks" ? hooks : require(id));
const dom = new JSDOM("<div id='root'></div>");
globalThis.window = dom.window;
globalThis.document = dom.window.document;
globalThis.IS_REACT_ACT_ENVIRONMENT = true;

for (const lang of ["en", "de"]) {
  test(`${lang}: missing prices, retry, restore, late data, trial eligibility and plan changes`, async t => {
    Object.assign(host, { lang, products: {}, bought: [], callbacks: [], closed: 0, restored: 0,
      links: [], device: {}, params: {}, eligible: true, retryStatus: "failure" });
    const root = createRoot(document.querySelector("#root"));
    t.after(() => act(() => root.unmount()));
    const render = () => act(() => root.render(createElement(bundle.exports.Paywall)));
    const click = selector => act(async () => document.querySelector(selector).click());
    const copy = bundle.exports[lang];
    await render();
    assert.equal(document.querySelector(".button").textContent, copy.cta.retry);
    assert.match(document.querySelector("h1").textContent, /Wanderful Premium/);
    await click(".links .link:nth-child(2)");
    await click(".links .link:nth-child(3)");
    assert.deepEqual(host.links, [
      "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/",
      "https://getwanderful.app/" + (lang === "de" ? "datenschutz" : "privacy"),
    ]);
    await click(".button");
    assert.ok(document.body.textContent.includes(copy.plans.reopen));
    host.products.annual = { variables: { price: "€39.99" } };
    await render();
    assert.ok(!document.body.textContent.includes(copy.plans.reopen));
    delete host.products.annual;
    await render();
    await click(".links .link");
    assert.equal(host.restored, 1);
    host.products.annual = { variables: { price: "  ", trialPeriodDays: 7, weeklyPrice: "€0.80", rawPrice: 40 } };
    host.products.weekly = { variables: { price: "€5.99", rawPrice: 5.99 } };
    host.retryStatus = "success";
    await render();
    assert.equal(document.querySelector(".timeline, .plan-badge, .plan-detail"), null);
    await click(".button");
    assert.equal(host.closed, 1);
    assert.deepEqual(host.callbacks, ["wanderful_retry_prices", "wanderful_retry_prices"]);
    assert.deepEqual(host.bought, []);
    const annual = host.products.annual.variables;
    annual.price = "n/a";
    await render();
    assert.equal(document.querySelector(".button").textContent, copy.cta.retry);
    assert.equal(document.querySelector(".timeline"), null);
    annual.price = "€39.99";
    for (const intro of [undefined, " ", "2.99", false]) {
      annual.rawTrialPeriodPrice = intro;
      await render();
      assert.equal(document.querySelector(".timeline"), null);
      assert.match(document.querySelector(".button").textContent, /€39\.99/);
    }
    annual.rawTrialPeriodPrice = "0.00";
    annual.currencyCode = "EUR";
    host.products.weekly.variables.currencyCode = "USD";
    await render();
    assert.equal(document.querySelector(".plan-badge"), null);
    host.products.weekly.variables.currencyCode = "EUR";
    host.params = { distance_km: 9 };
    host.device = { fontScale: 1.3 };
    await render();
    assert.equal(document.querySelector("h1").textContent, copy.headline.route);
    assert.ok(document.querySelector(".plan-badge"));
    assert.equal(document.querySelector(".actions .legal"), null);
    assert.match(document.querySelector(".timeline").textContent, /€39\.99/);
    assert.match(document.querySelector(".legal").textContent, /€39\.99/);
    assert.deepEqual(host.bought, []);
    host.eligible = false;
    await render();
    assert.equal(document.querySelector(".timeline"), null);
    assert.match(document.querySelector(".button").textContent, /€39\.99/);
    await click(".button");
    await click(".plan:last-child");
    assert.match(document.querySelector(".legal").textContent, /€5\.99/);
    await click(".button");
    delete host.products.weekly;
    await render();
    await click(".button");
    assert.deepEqual(host.bought, ["annual", "weekly"]);
    assert.equal(host.closed, 2);
  });
}
