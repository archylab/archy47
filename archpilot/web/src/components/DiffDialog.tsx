import { useEffect, useMemo, useRef, useState } from "react";
import { ChevronRightIcon, FileIcon, FileMinusIcon, FilePlusIcon, PackageIcon } from "lucide-react";
import { api } from "@/lib/api";
import { cn, plural } from "@/lib/utils";
import { Dialog, DialogContent, DialogDescription, DialogTitle } from "./ui/dialog";
import { Spinner } from "./ui/misc";

interface Line { kind: "add" | "del" | "ctx" | "hunk" | "note"; text: string; a?: number; b?: number }
interface FileDiff { path: string; kind: "new" | "deleted" | "modified" | "package"; lines: Line[]; add: number; del: number }

/** Split `git diff -p` output (archpilot's /api/diff) into files with numbered lines. */
export function parseDiff(src: string): FileDiff[] {
  const files: FileDiff[] = [];
  let f: FileDiff | null = null, a = 0, b = 0;
  for (const l of src.split("\n")) {
    if (l.startsWith("diff --git ")) {
      if (l.startsWith("diff --git package ")) {
        f = { path: l.slice(19), kind: "package", lines: [], add: 0, del: 0 };
      } else {
        const m = /^diff --git a\/(.*?) b\//.exec(l);
        f = { path: m ? m[1] : l.slice(11), kind: "modified", lines: [], add: 0, del: 0 };
      }
      files.push(f);
      continue;
    }
    if (!f) continue;
    if (l.startsWith("new file mode")) { f.kind = "new"; continue; }
    if (l.startsWith("deleted file mode")) { f.kind = "deleted"; continue; }
    if (/^(index |--- |\+\+\+ |old mode|new mode|similarity)/.test(l)) continue;
    if (l.startsWith("Binary files")) { f.lines.push({ kind: "note", text: "Binary file changed" }); continue; }
    const h = /^@@ -(\d+)(?:,\d+)? \+(\d+)(?:,\d+)? @@(.*)/.exec(l);
    if (h) { a = +h[1]; b = +h[2]; f.lines.push({ kind: "hunk", text: h[3].trim() }); continue; }
    if (f.kind === "package") {
      const add = l.startsWith("+");
      if (l.trim()) { f.lines.push({ kind: add ? "add" : "del", text: l.slice(2) }); add ? f.add++ : f.del++; }
      continue;
    }
    if (l.startsWith("+")) { f.lines.push({ kind: "add", text: l.slice(1), b: b++ }); f.add++; }
    else if (l.startsWith("-")) { f.lines.push({ kind: "del", text: l.slice(1), a: a++ }); f.del++; }
    else if (l.startsWith("\\")) f.lines.push({ kind: "note", text: l.slice(2) });
    else if (l.length || f.lines.length) f.lines.push({ kind: "ctx", text: l.slice(1), a: a++, b: b++ });
  }
  for (const x of files) while (x.lines.length && x.lines[x.lines.length - 1].kind === "ctx" && !x.lines[x.lines.length - 1].text) x.lines.pop();
  return files;
}

const ICON = { new: FilePlusIcon, deleted: FileMinusIcon, modified: FileIcon, package: PackageIcon };

function FileSection({ f, open, onToggle, id }: { f: FileDiff; open: boolean; onToggle: () => void; id: string }) {
  const Icon = ICON[f.kind];
  return (
    <section id={id} className="overflow-hidden rounded-lg border bg-card">
      <button onClick={onToggle} className="sticky top-0 z-10 flex w-full items-center gap-2 border-b bg-card px-3 py-2 text-left text-[13px] hover:bg-accent/40">
        <ChevronRightIcon className={cn("size-4 text-faint transition-transform", open && "rotate-90")} />
        <Icon className={cn("size-4", f.kind === "new" ? "text-success" : f.kind === "deleted" ? "text-destructive" : "text-muted-foreground")} />
        <span className="truncate font-mono">{f.kind === "package" ? `package ${f.path}` : f.path}</span>
        <span className="ml-auto flex shrink-0 gap-2 font-mono text-xs">
          {f.add > 0 && <span className="text-success">+{f.add}</span>}
          {f.del > 0 && <span className="text-destructive">−{f.del}</span>}
        </span>
      </button>
      {open && (
        <div className="overflow-x-auto font-mono text-[12px] leading-[1.6]">
          <table className="w-full border-collapse">
            <tbody>
              {f.lines.map((l, i) => l.kind === "hunk" ? (
                <tr key={i} className="bg-muted text-faint">
                  <td colSpan={3} className="px-3 py-0.5 text-[11px]">{l.text || "⋯"}</td>
                </tr>
              ) : (
                <tr key={i} className={cn(l.kind === "add" && "bg-success/10", l.kind === "del" && "bg-destructive/10", l.kind === "note" && "text-faint italic")}>
                  <td className="w-10 px-2 text-right text-faint select-none">{l.a ?? ""}</td>
                  <td className="w-10 px-2 text-right text-faint select-none">{l.b ?? ""}</td>
                  <td className="pr-4 whitespace-pre">
                    <span className={cn("inline-block w-4 select-none", l.kind === "add" ? "text-success" : l.kind === "del" ? "text-destructive" : "text-faint")}>
                      {l.kind === "add" ? "+" : l.kind === "del" ? "−" : " "}
                    </span>
                    {l.text}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </section>
  );
}

export function DiffDialog({ turn, title, onClose }: { turn: string | null; title?: string; onClose: () => void }) {
  const [diff, setDiff] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [closed, setClosed] = useState<Set<number>>(new Set());
  const body = useRef<HTMLDivElement>(null);

  useEffect(() => {
    setDiff(null); setError(null); setClosed(new Set());
    if (turn) api.diff(turn).then(r => setDiff(r.diff), e => setError((e as Error).message));
  }, [turn]);

  const files = useMemo(() => (diff ? parseDiff(diff) : []), [diff]);
  const add = files.reduce((s, f) => s + f.add, 0), del = files.reduce((s, f) => s + f.del, 0);

  return (
    <Dialog open={!!turn} onOpenChange={o => !o && onClose()}>
      <DialogContent className="flex max-h-[min(86vh,900px)] min-h-[40vh] max-w-[min(1100px,calc(100%-2rem))] flex-col gap-0 p-0">
        <div className="border-b px-5 py-4 pr-12">
          <DialogTitle>What this turn changed</DialogTitle>
          <DialogDescription className="mt-1 truncate">
            {diff === null ? "Loading…" : (
              <>
                {plural(files.length, "file")}
                {" · "}<span className="text-success">+{add}</span> <span className="text-destructive">−{del}</span>
                {title && <> · “{title}”</>}
              </>
            )}
          </DialogDescription>
        </div>
        <div className="flex min-h-0 flex-1">
          {files.length > 1 && (
            <nav className="hidden w-60 shrink-0 overflow-y-auto border-r p-2 md:block">
              {files.map((f, i) => {
                const Icon = ICON[f.kind];
                return (
                  <button key={i} onClick={() => document.getElementById(`df-${i}`)?.scrollIntoView({ block: "start", behavior: "smooth" })}
                    className="flex w-full items-center gap-2 rounded-md px-2 py-1.5 text-left text-xs hover:bg-accent" title={f.path}>
                    <Icon className="size-3.5 shrink-0 text-faint" />
                    <span className="truncate font-mono">{f.path.split("/").pop()}</span>
                    <span className="ml-auto font-mono text-[10px] text-faint">{f.add + f.del}</span>
                  </button>
                );
              })}
            </nav>
          )}
          <div ref={body} className="min-w-0 flex-1 space-y-3 overflow-y-auto p-4">
            {error && <p className="text-sm text-destructive">{error}</p>}
            {diff === null && !error && <div className="flex justify-center py-16 text-muted-foreground"><Spinner /></div>}
            {diff !== null && !files.length && <p className="py-16 text-center text-sm text-muted-foreground">No differences recorded.</p>}
            {files.map((f, i) => (
              <FileSection key={i} id={`df-${i}`} f={f} open={!closed.has(i)}
                onToggle={() => setClosed(s => { const n = new Set(s); n.has(i) ? n.delete(i) : n.add(i); return n; })} />
            ))}
          </div>
        </div>
      </DialogContent>
    </Dialog>
  );
}
