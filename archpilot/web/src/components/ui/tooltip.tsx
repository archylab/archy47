import * as React from "react";
import { Tooltip as T } from "radix-ui";
import { cn } from "@/lib/utils";

export const TooltipProvider = ({ delayDuration = 350, ...p }: React.ComponentProps<typeof T.Provider>) =>
  <T.Provider delayDuration={delayDuration} {...p} />;

/** <Tip label="Undo" keys="Ctrl+U"><Button/></Tip> */
export function Tip({ label, keys, side = "bottom", children }:
  { label: React.ReactNode; keys?: string; side?: "top" | "bottom" | "left" | "right"; children: React.ReactNode }) {
  return (
    <T.Root>
      <T.Trigger asChild>{children}</T.Trigger>
      <T.Portal>
        <T.Content
          side={side}
          sideOffset={6}
          className={cn(
            "z-50 flex items-center gap-2 rounded-md bg-foreground px-2.5 py-1.5 text-xs font-medium text-background shadow-md",
            "animate-in fade-in-0 zoom-in-95 data-[state=closed]:animate-out data-[state=closed]:fade-out-0",
          )}
        >
          {label}
          {keys && <span className="opacity-60">{keys}</span>}
        </T.Content>
      </T.Portal>
    </T.Root>
  );
}
