const MINUTE = 60_000;
const HOUR = 60 * MINUTE;
const DAY = 24 * HOUR;
const DAYS_BEFORE_A_DATE = 30;
const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];

/** "3 days ago", "in 2 hours", then a date past a month, as the old panel reads times. */
export const relativeTime = (at: number | null, now: number): string => {
  if (at === null) return "never";
  const ahead = at > now;
  const gap = Math.abs(now - at);
  const say = (count: number, unit: string) => {
    const text = `${count} ${unit}${count === 1 ? "" : "s"}`;
    return ahead ? `in ${text}` : `${text} ago`;
  };
  if (gap < MINUTE) return "just now";
  if (gap < HOUR) return say(Math.floor(gap / MINUTE), "minute");
  if (gap < DAY) return say(Math.floor(gap / HOUR), "hour");
  const days = Math.floor(gap / DAY);
  if (days === 1) return ahead ? "tomorrow" : "yesterday";
  if (days < DAYS_BEFORE_A_DATE) return say(days, "day");
  const date = new Date(at);
  const text = `${MONTHS[date.getUTCMonth()]} ${date.getUTCDate()}`;
  const sameYear = date.getUTCFullYear() === new Date(now).getUTCFullYear();
  return sameYear ? `on ${text}` : `on ${text}, ${date.getUTCFullYear()}`;
};

/** The exact moment for a hover title, in UTC. */
export const exactTime = (at: number): string =>
  new Date(at).toISOString().replace("T", " ").slice(0, 16) + " UTC";

/** The time of day in UTC, for "Loaded 14:32 UTC" in the top bar. */
export const clockTime = (at: number): string => `${new Date(at).toISOString().slice(11, 16)} UTC`;
