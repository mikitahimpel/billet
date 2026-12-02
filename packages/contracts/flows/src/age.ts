import { Schema } from "effect";

/** The ranges the age question offers. Labels name ranges only, so none hints at which passes. */
export const AgeBand = Schema.Literals(["under-13", "13-15", "16-17", "18+"]);
export type AgeBand = typeof AgeBand.Type;
