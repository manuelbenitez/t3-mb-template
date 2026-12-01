import { defineConfig } from "vitest/config";

export default defineConfig({
  test: {
    // Both conventions: apps/api uses *.spec.ts, everything else *.test.ts.
    include: ["src/**/*.{test,spec}.{ts,mts,cts}"],
    exclude: ["node_modules", "dist"],
  },
});
