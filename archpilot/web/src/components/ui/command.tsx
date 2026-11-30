import * as React from "react";
import { Command as C } from "cmdk";
import { SearchIcon } from "lucide-react";
import { cn } from "@/lib/utils";
import { Dialog, DialogContent, DialogTitle } from "./dialog";

export function Command({ className, ...p }: React.ComponentProps<typeof C>) {
  return <C className={cn("flex h-full w-full flex-col overflow-hidden rounded-xl bg-popover text-popover-foreground", className)} {...p} />;
}
export function CommandDialog({ open, onOpenChange, children, ...p }:
  React.ComponentProps<typeof C> & { open: boolean; onOpenChange: (o: boolean) => void }) {
  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent hideClose className="top-[18%] max-w-xl translate-y-0 overflow-hidden p-0">
        <DialogTitle className="sr-only">Command palette</DialogTitle>
        <Command loop {...p}>{children}</Command>
      </DialogContent>
    </Dialog>
  );
}
export function CommandInput({ className, ...p }: React.ComponentProps<typeof C.Input>) {
  return (
    <div className="flex h-12 items-center gap-2.5 border-b px-4">
      <SearchIcon className="size-4 shrink-0 text-faint" />
      <C.Input className={cn("flex h-full w-full bg-transparent text-[15px] outline-none placeholder:text-faint", className)} {...p} />
    </div>
  );
}
export const CommandList = ({ className, ...p }: React.ComponentProps<typeof C.List>) =>
  <C.List className={cn("max-h-[min(420px,60vh)] scroll-py-2 overflow-x-hidden overflow-y-auto p-1.5", className)} {...p} />;
export const CommandEmpty = (p: React.ComponentProps<typeof C.Empty>) =>
  <C.Empty className="py-8 text-center text-sm text-muted-foreground" {...p} />;
export const CommandGroup = ({ className, ...p }: React.ComponentProps<typeof C.Group>) =>
  <C.Group className={cn("overflow-hidden p-1 [&_[cmdk-group-heading]]:px-2 [&_[cmdk-group-heading]]:pt-1.5 [&_[cmdk-group-heading]]:pb-1 [&_[cmdk-group-heading]]:text-xs [&_[cmdk-group-heading]]:font-medium [&_[cmdk-group-heading]]:text-faint", className)} {...p} />;
export const CommandItem = ({ className, ...p }: React.ComponentProps<typeof C.Item>) =>
  <C.Item className={cn("relative flex cursor-default items-center gap-3 rounded-md px-2.5 py-2 text-sm outline-none select-none data-[selected=true]:bg-accent data-[disabled=true]:pointer-events-none data-[disabled=true]:opacity-45 [&_svg]:shrink-0 [&_svg:not([class*='size-'])]:size-4 [&_svg]:text-muted-foreground", className)} {...p} />;
export const CommandSeparator = ({ className, ...p }: React.ComponentProps<typeof C.Separator>) =>
  <C.Separator className={cn("-mx-1 my-1 h-px bg-border", className)} {...p} />;
export const CommandShortcut = ({ className, ...p }: React.ComponentProps<"span">) =>
  <span className={cn("ml-auto text-xs tracking-wide text-faint", className)} {...p} />;
