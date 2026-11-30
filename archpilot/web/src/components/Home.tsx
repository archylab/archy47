import { AppWindowIcon, BatteryMediumIcon, LayoutGridIcon, MoonIcon, PaletteIcon, TerminalSquareIcon } from "lucide-react";
import type { AppState } from "@/lib/api";
import { cn } from "@/lib/utils";
import { AGENT_MAKER, AGENT_ORDER, AgentLogo } from "./AgentLogo";
import { Kbd } from "./ui/misc";

export const IDEAS = [
  { text: "Make the window gaps smaller and the borders thinner", icon: LayoutGridIcon },
  { text: "Switch the accent colour to a deep ocean blue", icon: PaletteIcon },
  { text: "Show the battery percentage in the bar", icon: BatteryMediumIcon },
  { text: "Turn on a night light from sunset to sunrise", icon: MoonIcon },
  { text: "Install VS Code and theme it to match", icon: AppWindowIcon },
  { text: "Bigger terminal font and 90% opacity", icon: TerminalSquareIcon },
];

export function Home({ state, agent, onAgent, onIdea, onLogin }: {
  state: AppState; agent: string | null; onAgent: (a: string) => void; onIdea: (t: string) => void; onLogin: (a: string) => void;
}) {
  const agents = [...AGENT_ORDER.filter(k => state.agents[k]), ...Object.keys(state.agents).filter(k => !AGENT_ORDER.includes(k))];
  const none = !agents.some(k => state.agents[k].installed);
  return (
    <div className="mx-auto flex w-full max-w-3xl flex-col px-6 pt-[12vh] pb-8">
      <h1 className="text-[28px] font-semibold tracking-tight">What should we change?</h1>
      <p className="mt-2 max-w-xl text-[15px] leading-relaxed text-muted-foreground">
        Describe it in plain words. The assistant makes the change and checks it works. Every turn is
        snapshotted, so you can undo it with one click.
      </p>

      <div className="mt-8 grid grid-cols-2 gap-2 sm:grid-cols-4">
        {agents.map(k => {
          const a = state.agents[k];
          const on = k === agent;
          return (
            <div key={k} role="button" tabIndex={a.installed ? 0 : -1} aria-disabled={!a.installed}
              onClick={() => a.installed && onAgent(k)}
              onKeyDown={e => (e.key === "Enter" || e.key === " ") && a.installed && onAgent(k)}
              className={cn(
                "group relative flex cursor-pointer flex-col gap-2 rounded-xl border bg-card p-3.5 text-left transition outline-none focus-visible:ring-2 focus-visible:ring-ring/50",
                on ? "border-primary/70 bg-primary-soft/25 ring-1 ring-primary/40" : "hover:border-faint/60",
                !a.installed && "cursor-not-allowed opacity-50",
              )}>
              <AgentLogo agent={k} className="size-6" />
              <div>
                <div className="text-[13.5px] font-medium">{a.label}</div>
                <div className="text-xs text-faint">{a.installed ? AGENT_MAKER[k] ?? "Ready" : "Not installed"}</div>
              </div>
              {a.installed && (
                <button onClick={e => { e.stopPropagation(); onLogin(k); }}
                  className="absolute top-2.5 right-2.5 rounded px-1.5 py-0.5 text-[11px] text-faint opacity-0 transition group-hover:opacity-100 hover:bg-accent hover:text-foreground">
                  Sign in
                </button>
              )}
            </div>
          );
        })}
      </div>
      {none && (
        <p className="mt-3 text-sm text-warning">
          No assistant is installed. Install Claude Code, Codex, Grok or Antigravity, then sign in from here.
        </p>
      )}

      <div className="mt-8 text-xs font-medium tracking-wide text-faint uppercase">Try</div>
      <div className="mt-2 grid gap-2 sm:grid-cols-2">
        {IDEAS.map((idea, i) => (
          <button key={idea.text} onClick={() => onIdea(idea.text)} disabled={none}
            className="group flex items-center gap-3 rounded-xl border bg-card/60 px-3.5 py-3 text-left text-[13.5px] text-muted-foreground transition hover:border-faint/60 hover:bg-card hover:text-foreground disabled:pointer-events-none disabled:opacity-50">
            <idea.icon className="size-4 shrink-0 text-faint group-hover:text-primary" />
            <span className="flex-1">{idea.text}</span>
            {i < 4 && <Kbd className="opacity-0 group-hover:opacity-100">Alt {i + 1}</Kbd>}
          </button>
        ))}
      </div>
    </div>
  );
}
