import { defineConfig } from "drizzle-kit";
import { directorySchemaEntry } from "./src/schema-entry.ts";

export default defineConfig({
  dialect: "sqlite",
  schema: directorySchemaEntry.schema,
  out: directorySchemaEntry.out,
});
