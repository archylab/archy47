import type { ReactNode } from "react";
import type { AppState } from "@/lib/api";
import { ago } from "@/lib/utils";
import { AgentLogo } from "./AgentLogo";
import { CommandDialog, CommandEmpty, CommandGroup, CommandInput, CommandItem, CommandList, CommandShortcut } from "./ui/command";

export interface PaletteAction { id: string; label: string; icon: ReactNode; keys?: string; run: () => void; disabled?: boolean }

export function Palette({ open, onOpenChange, actions, state, onOpenChat }: {
  open: boolean; onOpenChange: (o: boolean) => void; actions: PaletteAction[]; state: AppState; onOpenChat: (id: string) => void;
}) {
  const run = (f: () => void) => { onOpenChange(false); setTimeout(f, 0); };
  return (
    <CommandDialog open={open} onOpenChange={onOpenChange}>
      <CommandInput placeholder="Type a command or find a chat…" />
      <CommandList>
        <CommandEmpty>Nothing found.</CommandEmpty>
        <CommandGroup heading="Actions">
          {actions.filter(a => !a.disabled).map(a => (
            <CommandItem key={a.id} value={a.label} onSelect={() => run(a.run)}>
              {a.icon}{a.label}{a.keys && <CommandShortcut>{a.keys}</CommandShortcut>}
            </CommandItem>
          ))}
        </CommandGroup>
        {state.conversations.length > 0 && (
          <CommandGroup heading="Chats">
            {state.conversations.slice(0, 50).map(c => (
              <CommandItem key={c.id} value={`chat ${c.title} ${c.id}`} onSelect={() => run(() => onOpenChat(c.id))}>
                <AgentLogo agent={c.agent} />
                <span className="truncate">{c.title}</span>
                <CommandShortcut>{ago(c.updated)}</CommandShortcut>
              </CommandItem>
            ))}
          </CommandGroup>
        )}
      </CommandList>
    </CommandDialog>
  );
}
