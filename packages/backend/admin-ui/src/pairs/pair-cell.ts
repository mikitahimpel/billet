import { PairId } from "@billet/contracts-domain/pair-id";
import { Option, Schema } from "effect";
import { AdminRoute } from "../routes.ts";
import { cell, link, monoCell, type RecordCell } from "../ui/records.ts";

/** A record cell that links a pair's id to its page; anything that isn't one is plain text. */
export const pairCell = (id: string): RecordCell =>
  Option.match(Schema.decodeOption(PairId)(id), {
    onNone: () => monoCell(id),
    onSome: (pairId) =>
      cell(id, link(id, AdminRoute.print(AdminRoute.Pair({ params: { pairId } })))),
  });
