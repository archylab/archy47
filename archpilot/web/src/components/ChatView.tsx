import { useEffect, useLayoutEffect, useRef, useState } from "react";
import { ArrowDownIcon, InfoIcon } from "lucide-react";
import { isTurn, type AppState, type Conversation } from "@/lib/api";
import { AgentLogo } from "./AgentLogo";
import { Turn, type TurnActions } from "./Turn";
import { Button } from "./ui/button";

export function ChatView({ conv, state, expandSteps, actions }: {
  conv: Conversation; state: AppState; expandSteps: boolean; actions: TurnActions;
}) {
  const box = useRef<HTMLDivElement>(null);
  const stick = useRef(true);
  const [away, setAway] = useState(false);
  const label = (a: string) => state.agents[a]?.label ?? a;
  const lastTurn = [...conv.messages].reverse().find(isTurn)?.turn;

  // A different chat opens at its newest message.
  useLayoutEffect(() => { stick.current = true; }, [conv.id]);
  // Follow new output while the view is at the bottom.
  useLayoutEffect(() => {
    const el = box.current;
    if (el && stick.current) el.scrollTop = el.scrollHeight;
  }, [conv]);
  useEffect(() => {
    const el = box.current;
    if (!el) return;
    const onScroll = () => {
      const near = el.scrollHeight - el.scrollTop - el.clientHeight < 80;
      stick.current = near;
      setAway(!near);
    };
    el.addEventListener("scroll", onScroll, { passive: true });
    return () => el.removeEventListener("scroll", onScroll);
  }, []);
  useEffect(() => {
    const k = (e: KeyboardEvent) => {
      const el = box.current;
      if (!el || (e.target as HTMLElement)?.closest?.("[role=dialog]")) return;
      if (e.key === "PageUp" || e.key === "PageDown") {
        e.preventDefault();
        el.scrollBy({ top: (e.key === "PageUp" ? -1 : 1) * el.clientHeight * 0.85, behavior: "smooth" });
      }
    };
    window.addEventListener("keydown", k);
    return () => window.removeEventListener("keydown", k);
  }, []);

  return (
    <div className="relative min-h-0 flex-1">
      <div ref={box} className="h-full overflow-y-auto">
        <div className="mx-auto max-w-3xl space-y-7 px-6 pt-8 pb-10">
          {!conv.messages.length && (
            <div className="flex flex-col items-center gap-3 pt-[16vh] text-center">
              <AgentLogo agent={conv.agent} className="size-8" />
              <div className="text-lg font-semibold">{label(conv.agent)}</div>
              <p className="text-sm text-muted-foreground">Describe what you'd like to change.</p>
            </div>
          )}
          {conv.messages.map((m, i) => {
            if (m.role === "user") return (
              <div key={i} className="flex justify-end">
                <div className="max-w-[85%] rounded-2xl rounded-br-md bg-primary-soft px-4 py-2.5 text-[14.5px] leading-relaxed whitespace-pre-wrap text-primary-soft-foreground">
                  {m.text}
                </div>
              </div>
            );
            if (m.role === "system") return (
              <div key={i} className="flex gap-2.5 rounded-xl border border-dashed px-3.5 py-2.5 text-[13px] whitespace-pre-line text-muted-foreground">
                <InfoIcon className="mt-0.5 size-4 shrink-0 text-faint" />{m.text}
              </div>
            );
            return (
              <Turn key={m.turn} m={m} label={label(m.agent)} sandbox={state.access === "sandbox"}
                expandSteps={expandSteps} isLast={m.turn === lastTurn} actions={actions} />
            );
          })}
        </div>
      </div>
      {away && (
        <Button size="xs" variant="secondary" className="absolute bottom-3 left-1/2 -translate-x-1/2 rounded-full border shadow-lg"
          onClick={() => { const el = box.current; if (el) el.scrollTo({ top: el.scrollHeight, behavior: "smooth" }); }}>
          <ArrowDownIcon />Latest
        </Button>
      )}
    </div>
  );
}
