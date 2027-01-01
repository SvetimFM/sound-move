import { defineConfig } from "tsdown";

// One self-contained file for the deploy image: the workspace packages (@homer/*) export
// TypeScript source, so they are bundled together with every npm dependency. The runtime image
// then needs only Node and dist/, with no node_modules. packages/ai reads its .json files next to
// its own modules at startup, which in the bundle is dist/, so all of them are copied there.
// The mover check's Swytchcode projects and practice papers sit beside it for the same reason
// (src/errands/assets.ts). The Swytchcode program itself comes from the Dockerfile.
// test/bundle.test.ts builds it elsewhere and starts it, so a file that is missing here shows.
const outDir = process.env.GATEWAY_OUT_DIR ?? "dist";

export default defineConfig({
  entry: ["src/index.ts"],
  platform: "node",
  format: "esm",
  outDir,
  clean: true,
  deps: { alwaysBundle: [/.*/] },
  copy: [
    { from: "../../packages/ai/src/*.json", to: outDir },
    { from: ".swytchcode", to: outDir },
    { from: "mail", to: outDir },
    { from: "practice", to: outDir },
  ],
});
