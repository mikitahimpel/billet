import { NodeRuntime, NodeServices } from "@effect/platform-node";
import { Effect, Layer } from "effect";
import { Command } from "effect/cli";
import { billetAdmin } from "./commands.ts";
import { AdminConnection } from "./connection.ts";

billetAdmin.pipe(
  Command.run({ version: "0.0.0" }),
  Effect.provide(AdminConnection.layer.pipe(Layer.provideMerge(NodeServices.layer))),
  NodeRuntime.runMain,
);
