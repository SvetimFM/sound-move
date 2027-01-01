import { defineConfig } from "vitest/config";

// The data tests read every row, which takes a while on a busy machine.
export default defineConfig({ test: { testTimeout: 60_000 } });
