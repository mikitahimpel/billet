// The directory database's whole Drizzle schema: the directory's tables and every feature module's.
// alchemy.run.ts, `pnpm db:generate` and the migrations test all read this one file
// (`directorySchemaEntry`), because drizzle-kit loads a single module and treats a table it does
// not see as one to drop. One line per module (docs/modules.md); feature-modules.test.ts fails
// when this list and the modules' `tables` disagree. Like the files it gathers, it imports nothing
// but drizzle schemas, so drizzle-kit can load it in Node outside the Worker.
export * from "./directory-schema.ts";
export * from "./modules/tiers-schema.ts";
