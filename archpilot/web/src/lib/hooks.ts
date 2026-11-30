import { useCallback, useEffect, useRef, useState } from "react";
import { api, type AppState, type Conversation, type Theme } from "./api";
import { applyTheme } from "./theme";

const sleep = (ms: number) => new Promise(r => setTimeout(r, ms));
const EMPTY: AppState = {
  agents: {}, conversations: [], sandbox: { ok: true, msg: "" }, access: "system",
  queue: 0, current: null, version: -1,
};

/** App state, kept current with the server's long-poll (it answers as soon as anything changes). */
export function useAppState(initial?: AppState) {
  const [state, setState] = useState<AppState>(initial ?? EMPTY);
  const [offline, setOffline] = useState(false);
  const version = useRef(initial?.version ?? -1);
  const kick = useRef<AbortController | null>(null);

  useEffect(() => {
    let alive = true;
    (async () => {
      while (alive) {
        const ac = new AbortController();
        kick.current = ac;
        try {
          const s = await api.state(version.current, 25, ac.signal);
          if (!alive) break;
          version.current = s.version;
          setState(s);
          setOffline(false);
        } catch (e) {
          if (!alive) break;
          if ((e as Error).name !== "AbortError") { setOffline(true); await sleep(1500); }
        }
      }
    })();
    return () => { alive = false; kick.current?.abort(); };
  }, []);

  /** Ask now instead of waiting for the next change. */
  const refresh = useCallback(() => { version.current = -1; kick.current?.abort(); }, []);
  const patch = useCallback((p: Partial<AppState>) => setState(s => ({ ...s, ...p })), []);
  return { state, offline, refresh, patch };
}

/** One chat, streamed by long-polling its revision. */
export function useConversation(id: string | null, initial?: Conversation) {
  const [conv, setConv] = useState<Conversation | null>(initial && initial.id === id ? initial : null);
  const [missing, setMissing] = useState(false);
  const rev = useRef(-1);
  const kick = useRef<AbortController | null>(null);

  useEffect(() => {
    setMissing(false);
    if (!id) { setConv(null); return; }
    let alive = true;
    rev.current = initial && initial.id === id ? initial.rev : -1;
    setConv(c => (c && c.id === id ? c : initial && initial.id === id ? initial : null));
    (async () => {
      while (alive) {
        const ac = new AbortController();
        kick.current = ac;
        try {
          const c = await api.conv(id, rev.current, rev.current < 0 ? 0 : 25, ac.signal);
          if (!alive) break;
          if ("unchanged" in c) continue;
          if (c.deleted) { setMissing(true); break; }
          rev.current = c.rev;
          setConv(c);
        } catch (e) {
          if (!alive) break;
          const err = e as Error & { status?: number };
          if (err.status === 404) { setMissing(true); break; }
          if (err.name !== "AbortError") await sleep(1500);
        }
      }
    })();
    return () => { alive = false; kick.current?.abort(); };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [id]);

  const refresh = useCallback(() => { rev.current = -1; kick.current?.abort(); }, []);
  return { conv, missing, refresh };
}

/** Follow the desktop's colours: archy47-theme rewrites them, and the page follows within seconds. */
export function useDesktopTheme(initial?: Theme) {
  useEffect(() => {
    let stamp = -1;
    const set = (t?: Theme) => { if (t && t.mtime !== stamp) { stamp = t.mtime; applyTheme(t); } };
    set(initial);
    const tick = () => api.theme().then(set).catch(() => {});
    const iv = setInterval(tick, 3000);
    window.addEventListener("focus", tick);
    return () => { clearInterval(iv); window.removeEventListener("focus", tick); };
  }, [initial]);
}

/** A clock that ticks while `on`, for "working for 12s". */
export function useNow(on: boolean, every = 1000) {
  const [now, setNow] = useState(() => Date.now() / 1000);
  useEffect(() => {
    if (!on) return;
    const iv = setInterval(() => setNow(Date.now() / 1000), every);
    return () => clearInterval(iv);
  }, [on, every]);
  return now;
}

/** localStorage-backed state (drafts, sidebar). */
export function useStored<T>(key: string, init: T) {
  const [v, setV] = useState<T>(() => {
    try { const s = localStorage.getItem(key); return s === null ? init : JSON.parse(s); } catch { return init; }
  });
  const set = useCallback((x: T) => {
    setV(x);
    try { localStorage.setItem(key, JSON.stringify(x)); } catch { /* full or disabled */ }
  }, [key]);
  return [v, set] as const;
}
