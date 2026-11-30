import { forwardRef, useEffect, useImperativeHandle, useLayoutEffect, useRef, useState } from "react";
import { ArrowUpIcon, ChevronDownIcon, SquareIcon } from "lucide-react";
import type { AppState } from "@/lib/api";
import { cn } from "@/lib/utils";
import { AGENT_MAKER, AGENT_ORDER, AgentLogo } from "./AgentLogo";
import { Button } from "./ui/button";
import { DropdownMenu, DropdownMenuContent, DropdownMenuLabel, DropdownMenuRadioGroup, DropdownMenuRadioItem, DropdownMenuTrigger } from "./ui/dropdown-menu";
import { Tip } from "./ui/tooltip";

export interface SlashCommand { name: string; desc: string; run: () => void }

export interface ComposerHandle { focus: () => void; set: (text: string) => void }

interface Props {
  state: AppState;
  agent: string | null;
  agentLocked: boolean;
  agentMenu: boolean;
  onAgentMenu: (open: boolean) => void;
  onAgent: (a: string) => void;
  busyTurn: string | null;
  onSend: (text: string) => Promise<boolean>;
  onStop: () => void;
  commands: SlashCommand[];
  lastPrompt: string;
  draftKey: string;
}

const drafts = new Map<string, string>();

export const Composer = forwardRef<ComposerHandle, Props>(function Composer(p, ref) {
  const [text, setTextState] = useState(() => drafts.get(p.draftKey) ?? "");
  const key = useRef(p.draftKey);
  key.current = p.draftKey;
  const setText = (t: string) => { setTextState(t); t ? drafts.set(key.current, t) : drafts.delete(key.current); };
  const [sel, setSel] = useState(0);
  const ta = useRef<HTMLTextAreaElement>(null);

  useImperativeHandle(ref, () => ({
    focus: () => ta.current?.focus(),
    set: t => { setText(t); requestAnimationFrame(() => { ta.current?.focus(); ta.current?.setSelectionRange(t.length, t.length); }); },
  }));

  // Each chat keeps its own unsent draft.
  useEffect(() => { setTextState(drafts.get(p.draftKey) ?? ""); }, [p.draftKey]);

  useLayoutEffect(() => {
    const t = ta.current;
    if (!t) return;
    t.style.height = "auto";
    t.style.height = Math.min(t.scrollHeight, 260) + "px";
  }, [text]);

  const slash = text.startsWith("/") && !text.includes("\n") ? text.slice(1).trim().toLowerCase() : null;
  const hits = slash === null ? [] : p.commands.filter(c => c.name.startsWith(slash.split(" ")[0]));
  useEffect(() => setSel(0), [slash]);

  const runCommand = (c: SlashCommand) => { setText(""); c.run(); };
  const submit = async () => {
    if (slash !== null) {
      const c = hits[sel] ?? p.commands.find(c => c.name === slash);
      if (c) runCommand(c);
      return;
    }
    const t = text.trim();
    if (!t || p.busyTurn) return;
    const from = key.current;
    if (await p.onSend(t)) { drafts.delete(from); setText(""); }
  };

  const agents = [...AGENT_ORDER.filter(k => p.state.agents[k]), ...Object.keys(p.state.agents).filter(k => !AGENT_ORDER.includes(k))];
  const label = p.agent ? p.state.agents[p.agent]?.label ?? p.agent : "No assistant";

  return (
    <div className="relative mx-auto w-full max-w-3xl px-4 pb-4">
      {slash !== null && (
        <div className="absolute right-4 bottom-full left-4 mb-2 overflow-hidden rounded-xl border bg-popover p-1 shadow-xl">
          {hits.length ? hits.map((c, i) => (
            <button key={c.name} onMouseEnter={() => setSel(i)} onMouseDown={e => { e.preventDefault(); runCommand(c); }}
              className={cn("flex w-full items-center gap-3 rounded-md px-2.5 py-1.5 text-left text-sm", i === sel && "bg-accent")}>
              <span className="w-16 font-mono text-primary">/{c.name}</span>
              <span className="text-muted-foreground">{c.desc}</span>
            </button>
          )) : <div className="px-3 py-2 text-sm text-faint">No command /{slash}</div>}
        </div>
      )}
      <div className="rounded-2xl border bg-card shadow-[0_8px_30px_-12px_rgb(0_0_0/0.45)] transition focus-within:border-primary/50">
        <textarea
          ref={ta}
          rows={1}
          value={text}
          autoFocus
          onChange={e => setText(e.target.value)}
          placeholder={p.busyTurn ? "Working… you can type your next message" : "Describe a change, or type / for commands"}
          className="block max-h-[260px] w-full resize-none bg-transparent px-4 pt-3.5 pb-1 text-[14.5px] leading-relaxed outline-none placeholder:text-faint"
          onKeyDown={e => {
            if (slash !== null && hits.length) {
              if (e.key === "ArrowDown") { e.preventDefault(); setSel((sel + 1) % hits.length); return; }
              if (e.key === "ArrowUp") { e.preventDefault(); setSel((sel - 1 + hits.length) % hits.length); return; }
              if (e.key === "Tab") { e.preventDefault(); setText("/" + hits[sel].name); return; }
            }
            if (e.key === "Escape" && slash !== null) { e.preventDefault(); setText(""); return; }
            if (e.key === "ArrowUp" && !text && p.lastPrompt) { e.preventDefault(); setText(p.lastPrompt); return; }
            if (e.key === "Enter" && !e.shiftKey && !e.altKey && !e.nativeEvent.isComposing) { e.preventDefault(); submit(); }
          }}
        />
        <div className="flex items-center gap-1 px-2 pb-2">
          <DropdownMenu open={p.agentMenu && !p.agentLocked} onOpenChange={p.onAgentMenu}>
            <Tip label={p.agentLocked ? "This chat's assistant. Start a new chat to switch." : "Pick the assistant"} keys={p.agentLocked ? undefined : "Ctrl+O"} side="top">
              <DropdownMenuTrigger asChild disabled={p.agentLocked}>
                <Button variant="ghost" size="xs" className="gap-1.5 text-muted-foreground disabled:opacity-100">
                  <AgentLogo agent={p.agent} className="size-3.5" />{label}
                  {!p.agentLocked && <ChevronDownIcon className="size-3 opacity-60" />}
                </Button>
              </DropdownMenuTrigger>
            </Tip>
            <DropdownMenuContent align="start" side="top" className="w-64">
              <DropdownMenuLabel>Assistant for this chat</DropdownMenuLabel>
              <DropdownMenuRadioGroup value={p.agent ?? ""} onValueChange={p.onAgent}>
                {agents.map(k => (
                  <DropdownMenuRadioItem key={k} value={k} disabled={!p.state.agents[k].installed}>
                    <AgentLogo agent={k} />
                    <span className="flex-1">{p.state.agents[k].label}</span>
                    <span className="text-xs text-faint">{p.state.agents[k].installed ? AGENT_MAKER[k] ?? "" : "not installed"}</span>
                  </DropdownMenuRadioItem>
                ))}
              </DropdownMenuRadioGroup>
            </DropdownMenuContent>
          </DropdownMenu>
          <span className="ml-auto hidden pr-2 text-[11px] text-faint sm:block">
            {p.busyTurn ? "Esc stops" : "Enter sends · Shift+Enter new line"}
          </span>
          {p.busyTurn ? (
            <Tip label="Stop" keys="Esc" side="top">
              <Button size="icon-sm" variant="secondary" className="rounded-full" onClick={p.onStop}><SquareIcon className="size-3.5 fill-current" /></Button>
            </Tip>
          ) : (
            <Tip label="Send" keys="Enter" side="top">
              <Button size="icon-sm" className="rounded-full" disabled={!text.trim()} onClick={submit}><ArrowUpIcon className="size-4" strokeWidth={2.5} /></Button>
            </Tip>
          )}
        </div>
      </div>
    </div>
  );
});
