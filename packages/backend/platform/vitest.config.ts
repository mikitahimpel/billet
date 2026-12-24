import { cloudflareTest } from "@cloudflare/vitest-plugin";
import { defineConfig } from "vitest/config";
import { defaultTestNow } from "./test/test-now.ts";

// The module runner sends each module to workerd in one WebSocket message with its source map
// inline, and workerd closes the socket (1009) on a message over 1 MiB, which kills that test
// file. effect's Effect.js and Schema.js carry maps that embed their TypeScript sources and come
// to about 1.3 MB that way, so dependencies run without source maps.
const dependenciesWithoutSourceMaps = {
  name: "dependencies-without-source-maps",
  enforce: "post" as const,
  transform: (code: string, id: string) =>
    id.includes("/node_modules/") ? { code, map: { mappings: "" } } : undefined,
};

// The instant the test rooms live at; see test/test-now.ts.
const bindings = { TEST_NOW: process.env["TEST_NOW"] ?? defaultTestNow };

// `*.node.test.ts` runs drizzle-kit, which needs Node. Everything else runs inside workerd, with the
// bindings from alchemy.run.ts. The date is the newest this pool's workerd supports; Alchemy deploys
// with its own default.
export default defineConfig({
  test: {
    projects: [
      {
        extends: true,
        plugins: [
          // Alchemy's bundler imports `.sql` as text, and migrations.js relies on it.
          {
            name: "sql-as-text",
            enforce: "pre",
            transform: (code, id) =>
              id.endsWith(".sql")
                ? { code: `export default ${JSON.stringify(code)};`, map: null }
                : undefined,
          },
          dependenciesWithoutSourceMaps,
          cloudflareTest({
            main: "./test/test-worker.ts",
            miniflare: {
              compatibilityDate: "2026-08-15",
              compatibilityFlags: ["nodejs_compat"],
              bindings,
              d1Databases: ["DB"],
              r2Buckets: ["MEDIA"],
              kvNamespaces: ["STATUS", "TITLES"],
              durableObjects: {
                PAIR_ROOM: { className: "PairRoom", useSQLite: true },
                ACTIVATED_ROOM: { className: "ActivatedRoom", useSQLite: true },
                LANE_ROOM: { className: "LaneRoom", useSQLite: true },
                LEGACY_ROOM: { className: "LegacyRoom", useSQLite: true },
                BROKEN_ROOM: { className: "BrokenRoom", useSQLite: true },
              },
            },
          }),
        ],
        test: {
          name: "workerd",
          sequence: { groupOrder: 1 },
          include: ["test/**/*.test.ts"],
          exclude: ["test/**/*.node.test.ts", "test/demo-*.test.ts"],
        },
      },
      {
        extends: true,
        plugins: [
          dependenciesWithoutSourceMaps,
          cloudflareTest({
            main: "./test/demo-worker.ts",
            miniflare: {
              compatibilityDate: "2026-08-15",
              compatibilityFlags: ["nodejs_compat"],
              bindings,
              durableObjects: {
                STUB_DEMO_ROOM: { className: "StubbedDemoRoom", useSQLite: true },
                HANG_DEMO_ROOM: { className: "HangingApnsRoom", useSQLite: true },
                CLOCK_DEMO_ROOM: { className: "ClockedDemoRoom", useSQLite: true },
                DEMO_ROOM: { className: "DemoRoom", useSQLite: true },
              },
            },
          }),
        ],
        test: {
          name: "workerd-demo",
          sequence: { groupOrder: 1 },
          include: ["test/demo-*.test.ts"],
          exclude: ["test/**/*.node.test.ts"],
        },
      },
      {
        test: {
          name: "node",
          environment: "node",
          include: ["test/**/*.node.test.ts"],
          // drizzle-kit spawns here with only the default timeout, so it runs before the workerd
          // projects instead of beside them, where they starve it.
          sequence: { groupOrder: 0 },
        },
      },
    ],
  },
});
