import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import worker from "./worker.mjs";

const config = JSON.parse(readFileSync(new URL("./wrangler.jsonc", import.meta.url)));
const token = { DISPATCH_TOKEN: "test-only" };

test("dispatch only main without replay or repin inputs", async t => {
  const calls = [];
  t.mock.method(globalThis, "fetch", async (url, init) => {
    assert.equal(init.method, "POST");
    assert.equal(init.headers.Authorization, "Bearer test-only");
    assert.equal(init.redirect, "manual");
    calls.push([url, JSON.parse(init.body)]);
    return new Response(null, {status: 204});
  });
  assert.deepEqual(config.triggers.crons, ["17 */2 * * *", "47 * * * *"]);
  for (const cron of config.triggers.crons) await worker.scheduled({cron}, token);
  const root = "https://api.github.com/repos/rubyspins/spinel-canary/actions/workflows/";
  assert.deepEqual(calls, [
    [root + "hourly.yml/dispatches", {ref: "main", inputs: {timer: true}}],
    [root + "watch.yml/dispatches", {ref: "main"}],
  ]);
});

test("reject missing configuration and surface HTTP failures without logging secrets", async t => {
  const request = t.mock.method(globalThis, "fetch", async () => new Response("private", {status: 403}));
  const tick = {cron: config.triggers.crons[0]};
  await assert.rejects(worker.scheduled(tick, {}), /configuration/);
  await assert.rejects(worker.scheduled({cron: "unknown"}, token), /configuration/);
  assert.equal(request.mock.callCount(), 0);
  await assert.rejects(worker.scheduled(tick, token), {message: "hourly.yml dispatch failed with HTTP 403"});
});

test("reject a redirect without forwarding the dispatch token", async t => {
  const request = t.mock.method(globalThis, "fetch", async () =>
    Response.redirect("https://example.org/", 302));
  await assert.rejects(worker.scheduled({cron: "47 * * * *"}, token),
    {message: "watch.yml dispatch failed with HTTP 302"});
  assert.equal(request.mock.callCount(), 1);
});
