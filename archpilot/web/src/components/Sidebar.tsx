import { forwardRef, useMemo } from "react";
import { LogInIcon, MoreHorizontalIcon, PanelLeftCloseIcon, PencilIcon, PlusIcon, SearchIcon, ShieldCheckIcon, ShieldIcon, Trash2Icon } from "lucide-react";
import type { AppState } from "@/lib/api";
import { ago, cn, dayGroup } from "@/lib/utils";
import { AGENT_ORDER, AgentLogo, ArchpilotMark } from "./AgentLogo";
import { Button } from "./ui/button";
import { DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuSeparator, DropdownMenuTrigger } from "./ui/dropdown-menu";
import { Kbd, Spinner } from "./ui/misc";
import { Tip } from "./ui/tooltip";

interface Props {
  state: AppState;
  current: string | null;
  filter: string;
  onFilter: (s: string) => void;
  onOpen: (id: string) => void;
  onNew: () => void;
  onRename: (id: string) => void;
  onDelete: (id: string) => void;
  onLogin: (agent: string) => void;
  onAccess: () => void;
  onCollapse: () => void;
}

export const Sidebar = forwardRef<HTMLInputElement, Props>(function Sidebar(p, searchRef) {
  const { state } = p;
  const chats = useMemo(() => {
    const q = p.filter.trim().toLowerCase();
    return state.conversations.filter(c => !q || c.title.toLowerCase().includes(q));
  }, [state.conversations, p.filter]);
  const groups = useMemo(() => {
    const out: [string, typeof chats][] = [];
    for (const c of chats) {
      const g = c.busy ? "Working" : dayGroup(c.updated);
      const last = out[out.length - 1];
      last && last[0] === g ? last[1].push(c) : out.push([g, [c]]);
    }
    return out;
  }, [chats]);
  const agents = [...AGENT_ORDER.filter(k => state.agents[k]), ...Object.keys(state.agents).filter(k => !AGENT_ORDER.includes(k))];
  const sandbox = state.access === "sandbox";

  return (
    <aside className="flex h-full w-[272px] shrink-0 flex-col border-r bg-card">
      <div className="flex h-14 items-center gap-2 px-3">
        <span className="flex size-8 items-center justify-center rounded-lg bg-primary-soft text-primary-soft-foreground"><ArchpilotMark className="size-[18px]" /></span>
        <span className="text-[15px] font-semibold tracking-tight">archpilot</span>
        <Tip label="Hide chats" keys="Ctrl+B">
          <Button variant="ghost" size="icon-sm" className="ml-auto" onClick={p.onCollapse}><PanelLeftCloseIcon /></Button>
        </Tip>
      </div>

      <div className="space-y-2 px-3 pb-2">
        <Button variant="soft" className="w-full justify-start" onClick={p.onNew}>
          <PlusIcon />New chat<Kbd className="ml-auto border-primary-soft-foreground/20 bg-transparent text-primary-soft-foreground/70">Ctrl ⇧ O</Kbd>
        </Button>
        <label className="flex h-8 items-center gap-2 rounded-md border bg-background/40 px-2.5 text-sm focus-within:border-ring">
          <SearchIcon className="size-3.5 text-faint" />
          <input ref={searchRef} value={p.filter} onChange={e => p.onFilter(e.target.value)} placeholder="Find a chat"
            onKeyDown={e => {
              if (e.key === "Escape") { p.onFilter(""); (e.target as HTMLInputElement).blur(); }
              if (e.key === "Enter" && chats[0]) p.onOpen(chats[0].id);
            }}
            className="w-full bg-transparent text-[13px] outline-none placeholder:text-faint" />
        </label>
      </div>

      <nav className="min-h-0 flex-1 overflow-y-auto px-2 pb-2">
        {!chats.length && (
          <p className="px-3 py-6 text-center text-[13px] text-faint">{p.filter ? "No chat matches" : "Your chats show up here"}</p>
        )}
        {groups.map(([g, list]) => (
          <div key={g} className="mt-2">
            <div className="px-2.5 pb-1 text-[11px] font-medium tracking-wide text-faint uppercase">{g}</div>
            {list.map(c => (
              <div key={c.id} className={cn("group relative flex items-center rounded-md transition", c.id === p.current ? "bg-accent" : "hover:bg-accent/55")}>
                <button className="flex min-w-0 flex-1 items-center gap-2.5 px-2.5 py-[7px] text-left" onClick={() => p.onOpen(c.id)}>
                  {c.busy ? <Spinner className="size-3.5 text-primary" /> : <AgentLogo agent={c.agent} className="size-3.5 opacity-80" />}
                  <span className={cn("min-w-0 flex-1 truncate text-[13px]", c.id === p.current ? "text-foreground" : "text-muted-foreground")}>{c.title}</span>
                  <span className="text-[11px] text-faint group-hover:opacity-0">{ago(c.updated)}</span>
                </button>
                <DropdownMenu>
                  <DropdownMenuTrigger asChild>
                    <button className="absolute right-1 rounded p-1 text-muted-foreground opacity-0 transition group-hover:opacity-100 hover:bg-background/60 focus-visible:opacity-100 data-[state=open]:opacity-100">
                      <MoreHorizontalIcon className="size-4" />
                    </button>
                  </DropdownMenuTrigger>
                  <DropdownMenuContent align="start" className="min-w-40">
                    <DropdownMenuItem onSelect={() => p.onRename(c.id)}><PencilIcon />Rename</DropdownMenuItem>
                    <DropdownMenuSeparator />
                    <DropdownMenuItem variant="destructive" onSelect={() => p.onDelete(c.id)}><Trash2Icon />Delete</DropdownMenuItem>
                  </DropdownMenuContent>
                </DropdownMenu>
              </div>
            ))}
          </div>
        ))}
      </nav>

      <div className="space-y-0.5 border-t p-2">
        <div className="px-2.5 pt-1 pb-1 text-[11px] font-medium tracking-wide text-faint uppercase">Assistants</div>
        {agents.map(k => {
          const a = state.agents[k];
          return (
            <div key={k} className="group flex h-8 items-center gap-2.5 rounded-md px-2.5 text-[13px] hover:bg-accent/55">
              <AgentLogo agent={k} className={cn("size-3.5", !a.installed && "opacity-40 grayscale")} />
              <span className={cn("flex-1 truncate", !a.installed && "text-faint")}>{a.label}</span>
              {a.installed ? (
                <button onClick={() => p.onLogin(k)} className="flex items-center gap-1 rounded px-1.5 py-0.5 text-[11px] text-faint opacity-0 transition group-hover:opacity-100 hover:bg-background/60 hover:text-foreground">
                  <LogInIcon className="size-3" />Sign in
                </button>
              ) : <span className="text-[11px] text-faint">not installed</span>}
            </div>
          );
        })}
        <button onClick={p.onAccess} className="mt-1 flex w-full items-center gap-2.5 rounded-md px-2.5 py-2 text-left text-[12.5px] hover:bg-accent/55">
          {sandbox ? <ShieldCheckIcon className="size-4 text-success" /> : <ShieldIcon className="size-4 text-warning" />}
          <span className="flex-1">
            <span className="block font-medium">{sandbox ? "Sandbox" : "System access"}</span>
            <span className="block text-[11px] text-faint">{sandbox ? "Home folder only, no root" : "Root asks for your password"}</span>
          </span>
          {!state.sandbox.ok && <span className="size-2 rounded-full bg-destructive" title={state.sandbox.msg} />}
        </button>
      </div>
    </aside>
  );
});
