import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from "./ui/dialog";
import { Kbd } from "./ui/misc";
import type { SlashCommand } from "./Composer";

export const KEYS: [string, string][] = [
  ["Enter", "Send"], ["Shift+Enter", "New line"], ["↑", "Bring back your last message (empty prompt)"],
  ["Ctrl+K", "Command palette"], ["Ctrl+Shift+O", "New chat"], ["Alt+↑ / Alt+↓", "Previous / next chat"],
  ["Ctrl+F", "Find a chat"], ["Ctrl+O", "Pick the assistant"], ["Ctrl+D", "View the last turn's changes"],
  ["Ctrl+U", "Undo the last turn that changed something"], ["Ctrl+S", "System access ⇄ home-only sandbox"], ["Esc", "Stop the running turn"],
  ["Ctrl+E", "Show every step"], ["Ctrl+B", "Hide or show the chat list"], ["Ctrl+/", "This page"],
];

export function Shortcuts({ open, onOpenChange, commands }: { open: boolean; onOpenChange: (o: boolean) => void; commands: SlashCommand[] }) {
  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="max-w-2xl">
        <DialogHeader>
          <DialogTitle>Keys and commands</DialogTitle>
          <DialogDescription>Everything works with the mouse too.</DialogDescription>
        </DialogHeader>
        <div className="grid gap-x-8 gap-y-6 sm:grid-cols-2">
          <div className="space-y-1.5">
            {KEYS.map(([k, d]) => (
              <div key={k} className="flex items-center justify-between gap-4 text-[13px]">
                <span className="text-muted-foreground">{d}</span>
                <span className="flex shrink-0 gap-1">{k.split(" / ").map(x => <Kbd key={x}>{x}</Kbd>)}</span>
              </div>
            ))}
          </div>
          <div className="space-y-1.5">
            <div className="pb-1 text-xs font-medium text-faint uppercase">Type in the prompt</div>
            {commands.map(c => (
              <div key={c.name} className="flex items-center gap-3 text-[13px]">
                <span className="w-16 font-mono text-primary">/{c.name}</span>
                <span className="text-muted-foreground">{c.desc}</span>
              </div>
            ))}
            <div className="pt-4 text-xs leading-relaxed text-faint">
              Desktop broken? From any terminal or a TTY: <code className="font-mono">archpilot history</code>,{" "}
              <code className="font-mono">archpilot undo</code>, <code className="font-mono">archpilot restore &lt;snap&gt;</code>.
            </div>
          </div>
        </div>
      </DialogContent>
    </Dialog>
  );
}
