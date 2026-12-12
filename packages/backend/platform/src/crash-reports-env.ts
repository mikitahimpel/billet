// Apart from crash-reports.ts so the demo room can name these bindings without loading Effect
// (test/demo-imports.node.test.ts).
export interface CrashReportsEnv {
  /** The Sentry project's DSN. Absent or empty: no crash reports. */
  readonly SENTRY_WORKER_DSN?: string;
  readonly STAGE?: string;
}
