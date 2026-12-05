import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { directorySchemaEntry, platformPackagePath } from "../src/schema-entry.ts";

// A schema change without a committed migration would otherwise be generated during the deploy and
// applied without review (D1), or never reach the Worker bundle (Durable Object).
const plan = (schema: string, out: string) =>
  JSON.parse(
    execFileSync(
      "pnpm",
      [
        "exec",
        "drizzle-kit",
        "generate",
        "--dialect",
        "sqlite",
        "--schema",
        schema,
        "--out",
        out,
        "--explain",
        "--output",
        "json",
      ],
      { encoding: "utf8" },
    ),
  );

// drizzle-kit is a child process that replays every migration, so it takes seconds and grows with
// each migration: the default 5 s timeout is too short.
const planTimeout = 30_000;

describe("committed migrations", () => {
  it.each([
    // The deploy's own entry: a table it doesn't see, it drops (docs/alchemy.md#migrations).
    [`./${directorySchemaEntry.schema}`, `./${directorySchemaEntry.out}`],
    ["./src/room-schema.ts", "./migrations/room"],
  ])(
    "match %s",
    (schema, out) => {
      expect(plan(schema, out)).toEqual({ status: "no_changes", dialect: "sqlite" });
    },
    planTimeout,
  );

  // The plans above run from this package, as the deploy's paths are relative to the repository.
  it("are read by the deploy through the same entry", () => {
    expect(process.cwd().endsWith(`/${platformPackagePath}`)).toBe(true);
    const stack = readFileSync("../../../alchemy.run.ts", "utf8");
    const schema = /Schema\("DirectorySchema", \{([\s\S]*?)\n\}\);/.exec(stack)?.[1] ?? "";
    expect(schema).toContain("schema: `./${platformPackagePath}/${directorySchemaEntry.schema}`");
    expect(schema).toContain("out: `./${platformPackagePath}/${directorySchemaEntry.out}`");
  });
});
