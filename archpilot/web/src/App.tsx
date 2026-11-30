import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import { toast } from "sonner";
import {
  CommandIcon, FileDiffIcon, KeyboardIcon, ListTreeIcon, LogInIcon, MoreHorizontalIcon, PanelLeftOpenIcon,
  PencilIcon, PlusIcon, RotateCcwIcon, ShieldIcon, SquareIcon, Trash2Icon, WifiOffIcon,
} from "lucide-react";
import { api, isBusy, isTurn, type TurnMsg } from "@/lib/api";
import { useAppState, useConversation, useDesktopTheme, useStored } from "@/lib/hooks";
import { plural } from "@/lib/utils";
import { AGENT_ORDER, AgentLogo } from "@/components/AgentLogo";
import { ChatView } from "@/components/ChatView";
import { Composer, type ComposerHandle, type SlashCommand } from "@/components/Composer";
import { DiffDialog } from "@/components/DiffDialog";
import { Home, IDEAS } from "@/components/Home";
import { Palette, type PaletteAction } from "@/components/Palette";
import { Shortcuts } from "@/components/Shortcuts";
import { Sidebar } from "@/components/Sidebar";
import { ConfirmHost, confirm } from "@/components/ui/alert-dialog";
import { Button } from "@/components/ui/button";
import { Dialog, DialogContent, DialogFooter, DialogHeader, DialogTitle } from "@/components/ui/dialog";
import { DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuSeparator, DropdownMenuShortcut, DropdownMenuTrigger } from "@/components/ui/dropdown-menu";
import { Badge, Input } from "@/components/ui/misc";
import { Toaster } from "@/components/ui/sonner";
import { Tip, TooltipProvider } from "@/components/ui/tooltip";

const boot = window.BOOT ?? {};
const hashId = () => location.hash.slice(1).replace(/[^a-z0-9]/gi, "") || null;

export default function App() {
  useDesktopTheme(boot.theme);
  const { state, offline, refresh: refreshState, patch } = useAppState(boot.state);
  const [current, setCurrent] = useState<string | null>(boot.conv?.id ?? hashId());
  const { conv: loaded, missing } = useConversation(current, boot.conv);
  const conv = loaded && loaded.id === current ? loaded : null;
  const [pick, setPick] = useStored<string | null>("archpilot.agent", null);
  const [sidebar, setSidebar] = useStored("archpilot.sidebar", true);
  const [expandSteps, setExpandSteps] = useStored("archpilot.steps", false);
  const [filter, setFilter] = useState("");
  const [palette, setPalette] = useState(false);
  const [help, setHelp] = useState(false);
  const [diffTurn, setDiffTurn] = useState<string | null>(null);
  const [renaming, setRenaming] = useState<{ id: string; title: string } | null>(null);
  const composer = useRef<ComposerHandle>(null);
  const search = useRef<HTMLInputElement>(null);
  const [agentMenu, setAgentMenu] = useState(false);

  // URL hash ⇄ open chat, so reloads and the back button work.
  useEffect(() => {
    const want = current ? `#${current}` : "";
    if (location.hash !== want) history.pushState(null, "", want || location.pathname);
  }, [current]);
  useEffect(() => {
    const onPop = () => setCurrent(hashId());
    window.addEventListener("popstate", onPop);
    return () => window.removeEventListener("popstate", onPop);
  }, []);
  useEffect(() => { if (missing) setCurrent(null); }, [missing]);

  const installed = (a?: string | null) => !!a && !!state.agents[a]?.installed;
  const agents = [...AGENT_ORDER.filter(k => state.agents[k]), ...Object.keys(state.agents).filter(k => !AGENT_ORDER.includes(k))];
  const agent = conv ? conv.agent : installed(pick) ? pick : agents.find(installed) ?? null;
  const turns = useMemo(() => (conv?.messages.filter(isTurn) ?? []) as TurnMsg[], [conv]);
  const busy = turns.find(t => isBusy(t)) ?? null;
  const lastChanged = [...turns].reverse().find(t => t.changes.length || t.system);
  const lastUndoable = [...turns].reverse().find(t => (t.changes.length || t.system) && !t.undone);
  const lastPrompt = [...(conv?.messages ?? [])].reverse().find(m => m.role === "user")?.text ?? "";
  const title = conv?.title ?? state.conversations.find(c => c.id === current)?.title;

  useEffect(() => {
    document.title = "archpilot";  // window lookup (archpilot_window) matches this title
  }, []);

  const fail = (e: unknown) => toast.error((e as Error).message);
  const focus = () => requestAnimationFrame(() => composer.current?.focus());

  const newChat = useCallback(() => { setCurrent(null); focus(); }, []);
  const openChat = useCallback((id: string) => { setCurrent(id); focus(); }, []);

  const send = async (text: string) => {
    try {
      let id = current;
      if (!id || !conv) {
        if (!agent) { toast.error("Install an assistant first: Claude Code, Codex, Grok or Antigravity"); return false; }
        const c = await api.newChat(agent);
        id = c.id;
        setCurrent(id);
      }
      await api.send(id, text);
      refreshState();
      return true;
    } catch (e) { fail(e); return false; }
  };
  const stop = () => { if (busy) api.stop(busy.turn).catch(fail); };

  const undo = async (turn: string) => {
    const t = turns.find(x => x.turn === turn);
    if (!t) return;
    const files = t.changes.length + (t.system?.files.length ?? 0);
    const ok = await confirm({
      title: "Undo this turn?",
      body: `${plural(files, "file")} go back to how they were before it.` +
        (t.system ? "\n\nSystem changes (packages, /etc) are undone too; you'll be asked for your password." : "") +
        "\n\nFiles you've edited since are left alone.",
      confirm: "Undo",
      danger: true,
    });
    if (!ok) return;
    try {
      const r = await api.undo(turn);
      toast.success(r.skipped.length ? `Undone. Left ${plural(r.skipped.length, "file")} alone (edited since).` : "Undone");
    } catch (e) { fail(e); }
  };
  const fix = (turn: string) => {
    const t = turns.find(x => x.turn === turn);
    if (!t) return;
    send("The config check failed after your change:\n\n" +
      t.checks.filter(c => !c.ok).map(c => `${c.name}:\n${c.output}`).join("\n\n") + "\n\nPlease fix it.");
  };
  const retry = () => { if (lastPrompt) send(lastPrompt); };

  const setAccess = async (mode?: "system" | "sandbox") => {
    const next = mode ?? (state.access === "sandbox" ? "system" : "sandbox");
    if (next === state.access) return;
    if (next === "system" && !await confirm({
      title: "Allow system changes?",
      body: "Assistants will be able to install packages and change system settings. Anything that needs root asks for your password first, and every turn can still be undone.",
      confirm: "Allow",
    })) return;
    try {
      const r = await api.access(next);
      patch({ access: r.access, sandbox: r.sandbox });
      toast(next === "system" ? "System access on" : "Sandbox on: home folder only, no root");
    } catch (e) { fail(e); }
  };
  const login = (a?: string | null) => {
    if (!a) return;
    api.login(a).then(() => toast("Sign-in opened in a terminal", { description: "Close it when you're done." }), fail);
  };
  const remove = async (id: string) => {
    if (!await confirm({ title: "Delete this chat?", body: "It's removed from your chats. Snapshots and undo history are kept.", confirm: "Delete", danger: true })) return;
    try {
      await api.remove(id);
      if (id === current) setCurrent(null);
      refreshState();
    } catch (e) { fail(e); }
  };
  const rename = (id: string) => setRenaming({ id, title: state.conversations.find(c => c.id === id)?.title ?? "" });
  const step = (dir: 1 | -1) => {
    const list = state.conversations;
    if (!list.length) return;
    const i = list.findIndex(c => c.id === current);
    const n = i < 0 ? (dir === 1 ? 0 : list.length - 1) : Math.min(list.length - 1, Math.max(0, i + dir));
    openChat(list[n].id);
  };
  const diffLast = () => lastChanged ? setDiffTurn(lastChanged.turn) : toast("Nothing in this chat changed any files yet");
  const undoLast = () => lastUndoable ? undo(lastUndoable.turn) : toast("Nothing to undo in this chat");

  const commands: SlashCommand[] = [
    { name: "new", desc: "start a new chat", run: newChat },
    { name: "diff", desc: "show what the last turn changed", run: diffLast },
    { name: "undo", desc: "undo the last turn that changed something", run: undoLast },
    { name: "agent", desc: "pick the assistant", run: () => setAgentMenu(true) },
    { name: "access", desc: "system access ⇄ home-only sandbox", run: () => setAccess() },
    { name: "steps", desc: "show or hide every step", run: () => setExpandSteps(!expandSteps) },
    { name: "login", desc: "sign in to the assistant", run: () => login(agent) },
    { name: "rename", desc: "rename this chat", run: () => current && rename(current) },
    { name: "delete", desc: "delete this chat from the list", run: () => current && remove(current) },
    { name: "help", desc: "keys and commands", run: () => setHelp(true) },
  ];
  const actions: PaletteAction[] = [
    { id: "new", label: "New chat", icon: <PlusIcon />, keys: "Ctrl+Shift+O", run: newChat },
    { id: "diff", label: "View the last turn's changes", icon: <FileDiffIcon />, keys: "Ctrl+D", run: diffLast, disabled: !lastChanged },
    { id: "undo", label: "Undo the last turn", icon: <RotateCcwIcon />, keys: "Ctrl+U", run: undoLast, disabled: !lastUndoable },
    { id: "stop", label: "Stop the running turn", icon: <SquareIcon />, keys: "Esc", run: stop, disabled: !busy },
    { id: "access", label: state.access === "sandbox" ? "Allow system changes" : "Switch to the home-only sandbox", icon: <ShieldIcon />, keys: "Ctrl+S", run: () => setAccess() },
    { id: "steps", label: expandSteps ? "Collapse steps" : "Show every step", icon: <ListTreeIcon />, keys: "Ctrl+E", run: () => setExpandSteps(!expandSteps) },
    { id: "rename", label: "Rename this chat", icon: <PencilIcon />, run: () => current && rename(current), disabled: !current },
    { id: "delete", label: "Delete this chat", icon: <Trash2Icon />, run: () => current && remove(current), disabled: !current },
    ...agents.filter(installed).map(a => ({
      id: "login-" + a, label: `Sign in to ${state.agents[a].label}`, icon: <LogInIcon />, run: () => login(a),
    })),
    ...(!conv ? agents.filter(installed).map(a => ({
      id: "use-" + a, label: `Use ${state.agents[a].label}`, icon: <AgentLogo agent={a} />, run: () => { setPick(a); focus(); },
    })) : []),
    { id: "keys", label: "Keys and commands", icon: <KeyboardIcon />, keys: "Ctrl+/", run: () => setHelp(true) },
  ];

  // Keyboard: the same keys as the terminal app where the browser allows it.
  const keys = useRef<(e: KeyboardEvent) => void>(() => {});
  keys.current = e => {
    if (document.querySelector("[role=dialog],[role=alertdialog]")) return;
    const k = e.key.toLowerCase(), ctrl = e.ctrlKey || e.metaKey;
    const hit = (f: () => void) => { e.preventDefault(); f(); };
    if (ctrl && !e.shiftKey && (k === "k" || k === "p")) return hit(() => setPalette(true));
    if (ctrl && (k === "n" || (e.shiftKey && k === "o"))) return hit(newChat);
    if (ctrl && !e.shiftKey && k === "o") return hit(() => !conv && setAgentMenu(true));
    if (ctrl && k === "d") return hit(diffLast);
    if (ctrl && k === "u") return hit(undoLast);
    if (ctrl && k === "s") return hit(() => setAccess());
    if (ctrl && k === "e") return hit(() => setExpandSteps(!expandSteps));
    if (ctrl && k === "b") return hit(() => setSidebar(!sidebar));
    if (ctrl && k === "f") return hit(() => { setSidebar(true); requestAnimationFrame(() => search.current?.focus()); });
    if (ctrl && (k === "/" || k === "?")) return hit(() => setHelp(true));
    if (e.key === "F1") return hit(() => setHelp(true));
    if (e.altKey && e.key === "ArrowUp") return hit(() => step(-1));
    if (e.altKey && e.key === "ArrowDown") return hit(() => step(1));
    if (e.altKey && !conv && /^[1-4]$/.test(e.key)) return hit(() => send(IDEAS[+e.key - 1].text));
    if (e.key === "Escape" && busy && !(e.target as HTMLElement).closest?.("input")) return hit(stop);
  };
  useEffect(() => {
    const h = (e: KeyboardEvent) => keys.current(e);
    window.addEventListener("keydown", h);
    return () => window.removeEventListener("keydown", h);
  }, []);

  const turnActions = { diff: setDiffTurn, undo, fix, retry };
  const queued = state.queue > 0 && busy?.status === "queued";

  return (
    <TooltipProvider>
      <div className="flex h-full">
        {sidebar && (
          <Sidebar ref={search} state={state} current={current} filter={filter} onFilter={setFilter}
            onOpen={openChat} onNew={newChat} onRename={rename} onDelete={remove} onLogin={login}
            onAccess={() => setAccess()} onCollapse={() => setSidebar(false)} />
        )}
        <main className="flex min-w-0 flex-1 flex-col">
          <header className="flex h-14 shrink-0 items-center gap-2 border-b px-3">
            {!sidebar && (
              <Tip label="Show chats" keys="Ctrl+B">
                <Button variant="ghost" size="icon-sm" onClick={() => setSidebar(true)}><PanelLeftOpenIcon /></Button>
              </Tip>
            )}
            {current && title ? (
              <button className="min-w-0 truncate rounded-md px-2 py-1 text-left text-[14px] font-medium hover:bg-accent" onClick={() => rename(current)} title="Rename">
                {title}
              </button>
            ) : <span className="px-2 text-[14px] font-medium text-muted-foreground">New chat</span>}
            {queued && <Badge>queued behind another chat</Badge>}
            <div className="ml-auto flex items-center gap-1">
              {offline && <Badge variant="destructive"><WifiOffIcon />Server not reachable</Badge>}
              {!state.sandbox.ok && <Tip label={state.sandbox.msg}><Badge variant="warning">Sandbox problem</Badge></Tip>}
              <Badge variant={state.access === "sandbox" ? "success" : "warning"} className="cursor-pointer" onClick={() => setAccess()}>
                <ShieldIcon />{state.access === "sandbox" ? "Sandbox" : "System access"}
              </Badge>
              {lastChanged && (
                <Tip label="Last turn's changes" keys="Ctrl+D">
                  <Button variant="ghost" size="icon-sm" onClick={diffLast}><FileDiffIcon /></Button>
                </Tip>
              )}
              <Tip label="Commands" keys="Ctrl+K">
                <Button variant="ghost" size="icon-sm" onClick={() => setPalette(true)}><CommandIcon /></Button>
              </Tip>
              {current && (
                <DropdownMenu>
                  <DropdownMenuTrigger asChild><Button variant="ghost" size="icon-sm"><MoreHorizontalIcon /></Button></DropdownMenuTrigger>
                  <DropdownMenuContent align="end">
                    <DropdownMenuItem onSelect={() => rename(current)}><PencilIcon />Rename</DropdownMenuItem>
                    <DropdownMenuItem onSelect={() => setExpandSteps(!expandSteps)}><ListTreeIcon />{expandSteps ? "Collapse steps" : "Show every step"}<DropdownMenuShortcut>Ctrl+E</DropdownMenuShortcut></DropdownMenuItem>
                    <DropdownMenuItem onSelect={() => login(agent)}><LogInIcon />Sign in to {state.agents[agent ?? ""]?.label ?? "the assistant"}</DropdownMenuItem>
                    <DropdownMenuSeparator />
                    <DropdownMenuItem variant="destructive" onSelect={() => remove(current)}><Trash2Icon />Delete chat</DropdownMenuItem>
                  </DropdownMenuContent>
                </DropdownMenu>
              )}
            </div>
          </header>

          {current && conv ? (
            <ChatView conv={conv} state={state} expandSteps={expandSteps} actions={turnActions} />
          ) : current ? (
            <div className="flex-1" />
          ) : (
            <div className="min-h-0 flex-1 overflow-y-auto">
              <Home state={state} agent={agent} onAgent={a => { setPick(a); focus(); }} onIdea={send} onLogin={login} />
            </div>
          )}

          <Composer ref={composer} state={state} agent={agent} agentLocked={!!conv} agentMenu={agentMenu} onAgentMenu={setAgentMenu} onAgent={a => { setPick(a); focus(); }}
            busyTurn={busy?.turn ?? null} onSend={send} onStop={stop} commands={commands}
            lastPrompt={lastPrompt} draftKey={current ?? "new"} />
        </main>
      </div>

      <Palette open={palette} onOpenChange={setPalette} actions={actions} state={state} onOpenChat={openChat} />
      <Shortcuts open={help} onOpenChange={setHelp} commands={commands} />
      <DiffDialog turn={diffTurn} title={turns.length ? [...(conv?.messages ?? [])].filter(m => m.role === "user").at(-1)?.text : undefined} onClose={() => setDiffTurn(null)} />
      <Dialog open={!!renaming} onOpenChange={o => !o && setRenaming(null)}>
        <DialogContent className="max-w-md">
          <DialogHeader><DialogTitle>Rename chat</DialogTitle></DialogHeader>
          <form onSubmit={async e => {
            e.preventDefault();
            if (!renaming?.title.trim()) return;
            await api.rename(renaming.id, renaming.title.trim()).catch(fail);
            setRenaming(null);
            refreshState();
          }} className="space-y-4">
            <Input autoFocus value={renaming?.title ?? ""} onChange={e => setRenaming(r => r && { ...r, title: e.target.value })} />
            <DialogFooter>
              <Button type="button" variant="ghost" onClick={() => setRenaming(null)}>Cancel</Button>
              <Button type="submit">Save</Button>
            </DialogFooter>
          </form>
        </DialogContent>
      </Dialog>
      <ConfirmHost />
      <Toaster />
    </TooltipProvider>
  );
}
