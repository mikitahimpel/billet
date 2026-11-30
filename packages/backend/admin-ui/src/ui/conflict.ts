import type { Html } from "@effect/ui/html";

/** Whether the refetch after a 409 has brought the version that won. Until it has, the props
 * still hold what the form started from, and loading them would drop the edits for nothing.
 * `current` is the Worker's version in the 409, or null when it sent none. */
export const latestArrived = (loaded: number, base: number, current: number | null): boolean =>
  current === null ? loaded > base : loaded >= current;

/** "Load latest", disabled while the version that won is still on its way. */
export const LoadLatestButton = <M>(h: Html.H<M>, arrived: boolean, onClick: M) =>
  h.button
    .attr("type", "button")
    .class("button", "small")
    .disabled(!arrived)
    .on("click", onClick)
    .children(arrived ? "Load latest" : "Loading the latest…");
