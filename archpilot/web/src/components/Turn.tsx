import { memo, useState } from "react";
import {
  AlertTriangleIcon, CheckCircle2Icon, ChevronRightIcon, CircleStopIcon, ClockIcon, FileCode2Icon,
  FilePenIcon, FileSearchIcon, GlobeIcon, PackageMinusIcon, PackagePlusIcon, RotateCcwIcon,
  SearchIcon, SparklesIcon, TerminalIcon, WrenchIcon, XCircleIcon,
} from "lucide-react";
import type { Part, TurnMsg } from "@/lib/api";
import { useNow } from "@/lib/hooks";
import { cn, duration, plural } from "@/lib/utils";
import { AgentAvatar } from "./AgentLogo";
import { Markdown } from "./Markdown";
import { Button } from "./ui/button";
import { Badge, Collapsible, CollapsibleTrigger, Spinner } from "./ui/misc";

export interface TurnActions {
  diff: (turn: string) => void;
  undo: (turn: string) => void;
  fix: (turn: string) => void;
  retry: (turn: string) => void;
}

function stepIcon(t: string) {
  const w = t.split(" ")[0].toLowerCase();
  if (t.startsWith("$ ")) return TerminalIcon;
  if (/^(read|view|cat|open)/.test(w)) return FileSearchIcon;
  if (/^(edit|write|multiedit|create|update|add|delete|apply|patch|str_replace)/.test(w)) return FilePenIcon;
  if (/^(grep|glob|search|find|ls|list)/.test(w)) return SearchIcon;
  if (/^(web|fetch|websearch|webfetch)/.test(w)) return GlobeIcon;
  if (/^(task|agent|todo)/.test(w)) return SparklesIcon;
  return WrenchIcon;
}

function Step({ text }: { text: string }) {
  const Icon = stepIcon(text);
  const cmd = text.startsWith("$ ");
  const [name, ...rest] = cmd ? ["$", text.slice(2)] : text.split(" ");
  return (
    <div className="flex min-w-0 items-start gap-2 py-[3px] text-[12.5px]">
      <Icon className="mt-[3px] size-3.5 shrink-0 text-faint" />
      <span className="min-w-0 truncate">
        {!cmd && <span className="mr-1.5 font-medium text-muted-foreground">{name}</span>}
        <span className={cn("font-mono text-[12px] text-faint", cmd && "text-muted-foreground")}>{cmd ? name + " " + rest.join(" ") : rest.join(" ")}</span>
      </span>
    </div>
  );
}

function Steps({ steps, live, forceOpen }: { steps: string[]; live: boolean; forceOpen: boolean }) {
  const [open, setOpen] = useState<boolean | null>(null);
  const isOpen = open ?? forceOpen;
  const shown = isOpen ? steps : live ? steps.slice(-3) : [];
  return (
    <Collapsible open={isOpen} onOpenChange={setOpen}>
      <CollapsibleTrigger className="group flex items-center gap-1.5 rounded-md py-0.5 pr-2 text-[12.5px] text-muted-foreground transition hover:text-foreground">
        <ChevronRightIcon className="size-3.5 transition-transform group-data-[state=open]:rotate-90" />
        {plural(steps.length, "step")}
      </CollapsibleTrigger>
      {(isOpen || shown.length > 0) && (
        <div className="mt-1 ml-[7px] border-l pl-3.5">
          {!isOpen && live && steps.length > 3 && <div className="py-0.5 text-[11px] text-faint">… {steps.length - 3} earlier</div>}
          {(isOpen ? steps : shown).map((s, i) => <Step key={i} text={s} />)}
        </div>
      )}
    </Collapsible>
  );
}

function group(parts: Part[]) {
  const out: ({ kind: "text"; text: string } | { kind: "steps"; steps: string[] })[] = [];
  for (const p of parts) {
    const last = out[out.length - 1];
    if (p.kind === "activity") last?.kind === "steps" ? last.steps.push(p.text) : out.push({ kind: "steps", steps: [p.text] });
    else out.push({ kind: "text", text: p.text });
  }
  return out;
}

const STATUS_CLS: Record<string, string> = {
  A: "text-success", D: "text-destructive line-through decoration-destructive/50", M: "text-foreground",
};

function ChangeCard({ m, actions }: { m: TurnMsg; actions: TurnActions }) {
  const sys = m.system ?? { files: [], installed: [], removed: [] };
  const nFiles = m.changes.length + sys.files.length, nPkgs = sys.installed.length + sys.removed.length;
  const [all, setAll] = useState(false);
  if (!nFiles && !nPkgs) return null;
  const items = [
    ...m.changes.map(c => ({ key: "h" + c.path, label: "~/" + c.path, cls: STATUS_CLS[c.status], icon: FileCode2Icon })),
    ...sys.files.map(c => ({ key: "s" + c.path, label: c.path, cls: STATUS_CLS[c.status], icon: FileCode2Icon, sys: true })),
    ...sys.installed.map(p => ({ key: "i" + p, label: p, cls: "text-success", icon: PackagePlusIcon })),
    ...sys.removed.map(p => ({ key: "r" + p, label: p, cls: "text-destructive", icon: PackageMinusIcon })),
  ];
  const shown = all ? items : items.slice(0, 6);
  const what = [nFiles ? plural(nFiles, "file") : "", nPkgs ? plural(nPkgs, "package") : ""].filter(Boolean).join(" · ");
  return (
    <div className={cn("overflow-hidden rounded-xl border bg-card", m.undone && "opacity-70")}>
      <div className="flex items-center gap-2 px-3.5 pt-3 pb-2">
        <span className="text-[13px] font-medium">Changed {what}</span>
        {nPkgs > 0 || sys.files.length ? <Badge variant="warning">system</Badge> : null}
        {m.undone && <Badge variant="outline"><RotateCcwIcon />Undone</Badge>}
      </div>
      <ul className="space-y-0.5 px-3.5 pb-2">
        {shown.map(it => (
          <li key={it.key} className="flex min-w-0 items-center gap-2 text-[12.5px]">
            <it.icon className="size-3.5 shrink-0 text-faint" />
            <span className={cn("truncate font-mono", it.cls)} title={it.label}>{it.label}</span>
          </li>
        ))}
        {items.length > 6 && (
          <li>
            <button className="text-xs text-muted-foreground hover:text-foreground" onClick={() => setAll(!all)}>
              {all ? "Show fewer" : `+ ${items.length - 6} more`}
            </button>
          </li>
        )}
      </ul>
      <div className="flex gap-1.5 border-t bg-muted/40 px-2.5 py-2">
        <Button size="xs" variant="secondary" onClick={() => actions.diff(m.turn)}>View changes</Button>
        {!m.undone && (
          <Button size="xs" variant="destructive-ghost" onClick={() => actions.undo(m.turn)}>
            <RotateCcwIcon />Undo
          </Button>
        )}
      </div>
    </div>
  );
}

export const Turn = memo(function Turn({ m, label, sandbox, expandSteps, isLast, actions }: {
  m: TurnMsg; label: string; sandbox: boolean; expandSteps: boolean; isLast: boolean; actions: TurnActions;
}) {
  const running = m.status === "running";
  const live = running || m.status === "queued";
  const now = useNow(running);
  const groups = group(m.parts);
  const steps = m.parts.filter(p => p.kind === "activity").length;
  const took = m.finished && m.started ? duration(m.finished - m.started) : null;
  const time = new Date(m.ts * 1000).toLocaleTimeString([], { hour: "2-digit", minute: "2-digit" });

  return (
    <div className="group/turn flex gap-3">
      <AgentAvatar agent={m.agent} className="mt-0.5" />
      <div className="min-w-0 flex-1 space-y-3">
        <div className="flex h-7 items-center gap-2 text-[13px]">
          <span className="font-semibold">{label}</span>
          <span className="text-faint">{time}</span>
          {took && <span className="flex items-center gap-1 text-faint opacity-0 transition group-hover/turn:opacity-100"><ClockIcon className="size-3" />{took}</span>}
        </div>

        {groups.map((g, i) => g.kind === "text"
          ? <Markdown key={i} source={g.text} sandbox={sandbox} />
          : <Steps key={i} steps={g.steps} live={live && i === groups.length - 1} forceOpen={expandSteps} />)}

        {m.status === "queued" && (
          <div className="flex items-center gap-2 text-[13px] text-muted-foreground">
            <ClockIcon className="size-4" />Waiting for another chat to finish…
          </div>
        )}
        {running && (
          <div className="flex items-center gap-2.5 text-[13px]">
            <Spinner className="text-primary" />
            <span className="shimmer-text font-medium">Working</span>
            <span className="text-faint">{duration(now - (m.started ?? m.ts))}{steps ? ` · ${plural(steps, "step")}` : ""}</span>
          </div>
        )}
        {m.status === "failed" && (
          <div className="rounded-xl border border-destructive/35 bg-destructive/8 p-3.5">
            <div className="flex items-center gap-2 text-[13px] font-medium text-destructive"><XCircleIcon className="size-4" />That didn't work</div>
            <pre className="mt-2 max-h-56 overflow-auto font-mono text-xs leading-relaxed whitespace-pre-wrap text-muted-foreground">{m.error || "Something went wrong."}</pre>
            {isLast && <Button size="xs" variant="secondary" className="mt-3" onClick={() => actions.retry(m.turn)}><RotateCcwIcon />Try again</Button>}
          </div>
        )}
        {m.status === "stopped" && (
          <div className="flex items-center gap-2 text-[13px] text-muted-foreground"><CircleStopIcon className="size-4" />Stopped</div>
        )}

        {m.checks.map((c, i) => c.ok ? (
          <div key={i} className="flex items-center gap-2 text-[12.5px] text-success">
            <CheckCircle2Icon className="size-3.5" />{c.name}: {c.output}
          </div>
        ) : (
          <div key={i} className="rounded-xl border border-warning/40 bg-warning/8 p-3.5">
            <div className="flex items-center gap-2 text-[13px] font-medium text-warning"><AlertTriangleIcon className="size-4" />{c.name} has problems</div>
            <pre className="mt-2 max-h-48 overflow-auto font-mono text-xs whitespace-pre-wrap text-muted-foreground">{c.output}</pre>
            {!m.undone && (
              <div className="mt-3 flex gap-1.5">
                <Button size="xs" onClick={() => actions.fix(m.turn)}>Ask to fix it</Button>
                <Button size="xs" variant="ghost" onClick={() => actions.undo(m.turn)}>Undo this turn</Button>
              </div>
            )}
          </div>
        ))}

        {!live && <ChangeCard m={m} actions={actions} />}
        {!live && m.status === "done" && !m.changes.length && !m.system && (
          <div className="text-xs text-faint">No files changed</div>
        )}
      </div>
    </div>
  );
});
