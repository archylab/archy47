import { clsx, type ClassValue } from "clsx";
import { twMerge } from "tailwind-merge";

export function cn(...inputs: ClassValue[]) {
  return twMerge(clsx(inputs));
}

export const plural = (n: number, word: string) => `${n} ${word}${n === 1 ? "" : "s"}`;

export function ago(ts: number) {
  const s = Date.now() / 1000 - ts;
  if (s < 60) return "now";
  if (s < 3600) return `${Math.floor(s / 60)}m`;
  if (s < 86400) return `${Math.floor(s / 3600)}h`;
  if (s < 86400 * 7) return `${Math.floor(s / 86400)}d`;
  return new Date(ts * 1000).toLocaleDateString([], { month: "short", day: "numeric" });
}

export function duration(secs: number) {
  const s = Math.max(0, Math.round(secs));
  if (s < 60) return `${s}s`;
  const m = Math.floor(s / 60);
  return m < 60 ? `${m}m ${s % 60}s` : `${Math.floor(m / 60)}h ${m % 60}m`;
}

/** Day bucket for the chat list. */
export function dayGroup(ts: number) {
  const d = new Date(ts * 1000), now = new Date();
  const start = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime() / 1000;
  if (ts >= start) return "Today";
  if (ts >= start - 86400) return "Yesterday";
  if (ts >= start - 86400 * 6) return "This week";
  if (d.getFullYear() === now.getFullYear()) return d.toLocaleDateString([], { month: "long" });
  return String(d.getFullYear());
}

export const isMac = typeof navigator !== "undefined" && /Mac/.test(navigator.platform);
