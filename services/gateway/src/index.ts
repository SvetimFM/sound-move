import { buildRunDeps } from "@homer/ai";
import { FmcsaClient, FmcsaOpenData } from "@homer/fmcsa";
import { serve } from "@hono/node-server";
import { createApp } from "./app";
import { loadEnv } from "./env";
import { type Errands, startErrands } from "./errands/boot";
import { consoleLogger } from "./logger";

const env = loadEnv();
const runDeps = buildRunDeps({
  adaptionApiKey: env.adaptionApiKey,
  anthropicApiKey: env.anthropicApiKey,
});
// docs/briefs/phase-1d-fmcsa-lookup.md: FMCSA_WEB_KEY is optional - null here means POST
// /v1/lookups/fmcsa answers from FMCSA's open data, which needs no key. Mover checks always do.
const openData = new FmcsaOpenData();
const fmcsaClient = env.fmcsaWebKey ? new FmcsaClient({ webKey: env.fmcsaWebKey }) : openData;
let errands: Errands | null = null;
try {
  errands = env.errands
    ? await startErrands({
        env: env.errands,
        registry: openData,
        production: process.env.NODE_ENV === "production",
      })
    : null;
} catch {
  // Mover checks stay closed (503) and everything else starts. The reason isn't printed: it can
  // name a file or hold what a program said.
}
console.log(`mover checks are ${errands ? "on" : "off"}`);
const app = createApp({
  env,
  version: "0.0.0",
  runDeps,
  fmcsaClient,
  errands,
  logger: consoleLogger,
});
const port = Number(process.env.PORT ?? 8787);
// Security review L1: binds to loopback only unless HOST is explicitly set, so a dev build
// never accidentally exposes the gateway (and its dev-token auth) on the network.
const hostname = process.env.HOST ?? "127.0.0.1";

serve(
  {
    fetch: app.fetch,
    port,
    hostname,
    // Security review fix round 2, item 7: bounds how long Node will wait for a client to finish
    // sending a request (headers and body together) before closing the connection outright -
    // defense in depth alongside the per-instance in-flight slot now being taken only after the
    // body is read (./app.ts's `handleTask`), so a slow/stalled upload can't hold a connection
    // (and whatever it's holding at lower layers) indefinitely either.
    serverOptions: { requestTimeout: 30_000 },
  },
  (info) => {
    console.log(`services/gateway listening on http://${hostname}:${info.port}`);
    // Which company reads documents on this deployment. The app's disclosure has to name it.
    console.log(`model provider: ${Object.keys(runDeps.adapters).join(", ")}`);
  },
);
