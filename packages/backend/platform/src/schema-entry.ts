// Where the directory database's schema and migrations live, relative to this package. The deploy
// (alchemy.run.ts), `pnpm db:generate` (drizzle.directory.config.ts) and the committed-migrations
// test read these same paths, so a migration the deploy would generate fails the test first.
// Imports nothing: alchemy.run.ts loads it in its own Node process.
export const directorySchemaEntry = {
  schema: "src/database-schema.ts",
  out: "migrations/directory",
} as const;

export const platformPackagePath = "packages/backend/platform";
