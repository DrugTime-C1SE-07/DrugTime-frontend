import assert from "node:assert/strict";
import { registerHooks } from "node:module";
import { test } from "node:test";

// Next resolves extensionless TypeScript imports. Match that for these Node tests.
registerHooks({
  resolve(specifier, context, nextResolve) {
    if (specifier === "./browser-client" && context.parentURL?.includes("/lib/api/")) {
      return nextResolve("./browser-client.ts", context);
    }
    return nextResolve(specifier, context);
  },
});

const { browserRequest, isAuthorizationError } = await import("../lib/api/browser-client.ts");
const { medicationQuery, medicationPayload } = await import("../lib/api/medications.ts");
const { ruleEndpoint, rulePayload, ruleQuery } = await import("../lib/api/interactions.ts");

test("medication query keeps search and pagination in the API's query parameters", () => {
  const query = new URLSearchParams(medicationQuery("  A&B + C  ", 20));
  assert.deepEqual(Object.fromEntries(query), { skip: "20", limit: "20", q: "A&B + C" });
  assert.equal(new URLSearchParams(medicationQuery(" ", 0)).has("q"), false);
});

test("medication updates keep the source and source reference together", () => {
  const original = { name: "Example", source: "dav_drugbank", source_ref: "001" };
  assert.deepEqual(medicationPayload({ ...original, source_ref: "002" }, original), {
    source: "dav_drugbank", source_ref: "002",
  });
  assert.deepEqual(medicationPayload(original, original), {});
});

test("food rules omit drug-only filters and use their own endpoint", () => {
  const filters = { kind: "drug_food", search: " grapefruit ", severity: "4", interactionType: "chong_chi_dinh" };
  const query = Object.fromEntries(new URLSearchParams(ruleQuery(filters, 0, 13)));
  assert.deepEqual(query, { skip: "0", limit: "20", q: "grapefruit", severity_level: "4", medication_id: "13" });
  assert.equal(ruleEndpoint(filters.kind), "/api/session/drug-food-interactions");
});

test("rule patches send the expected version without changing the ingredient", () => {
  const original = { kind: "drug_food", version: 3, food_to_avoid: "Food A", severity_level: 2, reason: "Original", source: "Source" };
  const input = { ingredient_id: 10, food_to_avoid: "Food A", severity_level: 2, reason: "Updated", source: "Source" };
  assert.deepEqual(rulePayload("drug_food", input, original), { reason: "Updated", expected_version: 3 });
  assert.throws(() => rulePayload("drug_drug", {
    ingredient_a_id: 1, ingredient_b_id: 1, dose_thresholds: [],
  }), /khác nhau/);
});

test("browser requests handle 204 without JSON and normalize authorization errors", async (context) => {
  const fetchMock = context.mock.method(globalThis, "fetch", async () => new Response(null, { status: 204 }));
  assert.equal(await browserRequest("/api/session/medications/12", { method: "DELETE" }), undefined);
  assert.equal(fetchMock.mock.calls[0].arguments[1].cache, "no-store");

  for (const status of [401, 403, 409, 422, 503]) {
    fetchMock.mock.mockImplementation(async () => new Response("backend-only detail", { status }));
    await assert.rejects(browserRequest("/api/session/medications"), (error) => {
      assert.equal(error.status, status);
      assert.equal(isAuthorizationError(error), status === 401 || status === 403);
      assert.doesNotMatch(error.message, /backend-only detail/);
      return true;
    });
  }
});
