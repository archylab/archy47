// The archpilot server's HTTP API (archpilot.py, make_handler). Same-origin; the
// session cookie is set by the token URL the `archpilot` command opens.

export type AgentId = string;

export interface Agent { label: string; installed: boolean }
export interface ConvSummary { id: string; agent: AgentId; title: string; updated: number; busy: boolean }
export interface AppState {
  agents: Record<AgentId, Agent>;
  conversations: ConvSummary[];
  sandbox: { ok: boolean; msg: string };
  access: "system" | "sandbox";
  queue: number;
  current: string | null;
  version: number;
}
export interface Theme { mode: "dark" | "light"; mtime: number; colors: Record<string, string> }

export interface Part { kind: "text" | "activity"; text: string }
export interface Change { status: string; path: string }
export interface Check { name: string; ok: boolean; output: string }
export interface SystemChanges { files: Change[]; installed: string[]; removed: string[] }
export type TurnStatus = "queued" | "running" | "done" | "failed" | "stopped";

export interface UserMsg { role: "user"; text: string; ts: number }
export interface SystemMsg { role: "system"; text: string; ts: number }
export interface TurnMsg {
  role: "assistant";
  turn: string;
  agent: AgentId;
  status: TurnStatus;
  parts: Part[];
  ts: number;
  started?: number;
  finished?: number;
  changes: Change[];
  checks: Check[];
  system?: SystemChanges;
  undone?: { ts: number; reverted: string[]; skipped: string[] };
  error?: string;
}
export type Message = UserMsg | SystemMsg | TurnMsg;

export interface Conversation {
  id: string;
  agent: AgentId;
  title: string;
  session: string | null;
  created: number;
  updated: number;
  rev: number;
  messages: Message[];
  deleted?: boolean;
}

export interface Boot { state?: AppState; theme?: Theme; conv?: Conversation }
declare global { interface Window { BOOT?: Boot } }

export class ApiError extends Error {
  constructor(message: string, public status: number) { super(message); }
}

async function request<T>(path: string, body?: unknown, signal?: AbortSignal): Promise<T> {
  const init: RequestInit = body === undefined ? { signal } : {
    method: "POST",
    signal,
    headers: { "Content-Type": "application/json", "X-Archpilot": "1" },
    body: JSON.stringify(body),
  };
  const r = await fetch(path, init);
  const j = await r.json().catch(() => ({}));
  if (!r.ok) {
    const msg = r.status === 403 ? "archpilot restarted. Open it again with Super+P." : j.error || r.statusText;
    throw new ApiError(msg, r.status);
  }
  return j as T;
}

export const api = {
  /** Long-poll: resolves once the server's version moves past `v` (or after `wait` s). */
  state: (v?: number, wait = 0, signal?: AbortSignal) =>
    request<AppState>(v === undefined ? "/api/state" : `/api/state?v=${v}&wait=${wait}`, undefined, signal),
  conv: (id: string, rev = -1, wait = 0, signal?: AbortSignal) =>
    request<Conversation | { unchanged: true }>(`/api/conv/${id}?rev=${rev}&wait=${wait}`, undefined, signal),
  theme: () => request<Theme>("/api/theme"),
  diff: (turn: string) => request<{ diff: string }>(`/api/diff/${turn}`),
  newChat: (agent: AgentId) => request<Conversation>("/api/new", { agent }),
  send: (conv: string, text: string) => request<{ turn: string }>("/api/send", { conv, text }),
  stop: (turn: string) => request<{ ok: true }>("/api/stop", { turn }),
  undo: (turn: string) => request<{ reverted: string[]; skipped: string[] }>("/api/undo", { turn }),
  access: (access: "system" | "sandbox") =>
    request<{ access: AppState["access"]; sandbox: AppState["sandbox"] }>("/api/access", { access }),
  rename: (conv: string, title: string) => request("/api/rename", { conv, title }),
  remove: (conv: string) => request("/api/rename", { conv, delete: true }),
  login: (agent: AgentId) => request("/api/login", { agent }),
};

export const isTurn = (m: Message): m is TurnMsg => m.role === "assistant";
export const isBusy = (m: Message) => isTurn(m) && (m.status === "running" || m.status === "queued");
