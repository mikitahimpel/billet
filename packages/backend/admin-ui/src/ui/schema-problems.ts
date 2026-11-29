import { SchemaIssue } from "effect";

export interface Problem {
  /** The field's path joined with dots, empty for the whole value. */
  readonly path: string;
  readonly message: string;
}

const formatter = SchemaIssue.makeFormatterStandardSchemaV1();

/** A decoding failure as one line per field, for a form to show next to its fields. */
export const problemsOf = (issue: SchemaIssue.Issue): ReadonlyArray<Problem> =>
  formatter(issue).issues.map(({ path, message }) => ({
    path: (path ?? [])
      .map((segment) => String(typeof segment === "object" ? segment.key : segment))
      .join("."),
    message,
  }));
