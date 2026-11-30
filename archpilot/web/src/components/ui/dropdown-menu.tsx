import * as React from "react";
import { DropdownMenu as M } from "radix-ui";
import { CheckIcon } from "lucide-react";
import { cn } from "@/lib/utils";

export const DropdownMenu = M.Root;
export const DropdownMenuTrigger = M.Trigger;
export const DropdownMenuGroup = M.Group;
export const DropdownMenuRadioGroup = M.RadioGroup;

export function DropdownMenuContent({ className, sideOffset = 6, ...props }: React.ComponentProps<typeof M.Content>) {
  return (
    <M.Portal>
      <M.Content
        sideOffset={sideOffset}
        className={cn(
          "z-50 min-w-[12rem] overflow-hidden rounded-lg border bg-popover p-1 text-popover-foreground shadow-xl",
          "data-[state=open]:animate-in data-[state=open]:fade-in-0 data-[state=open]:zoom-in-95 data-[state=closed]:animate-out data-[state=closed]:fade-out-0 data-[state=closed]:zoom-out-95",
          className,
        )}
        {...props}
      />
    </M.Portal>
  );
}
const item = "relative flex cursor-default items-center gap-2.5 rounded-md px-2 py-1.5 text-sm outline-none select-none focus:bg-accent data-[disabled]:pointer-events-none data-[disabled]:opacity-45 [&_svg]:pointer-events-none [&_svg]:shrink-0 [&_svg:not([class*='size-'])]:size-4";
export function DropdownMenuItem({ className, variant, ...props }:
  React.ComponentProps<typeof M.Item> & { variant?: "destructive" }) {
  return <M.Item className={cn(item, variant === "destructive" && "text-destructive focus:bg-destructive/12", className)} {...props} />;
}
export function DropdownMenuRadioItem({ className, children, ...props }: React.ComponentProps<typeof M.RadioItem>) {
  return (
    <M.RadioItem className={cn(item, "pr-8", className)} {...props}>
      {children}
      <span className="absolute right-2 flex size-4 items-center justify-center">
        <M.ItemIndicator><CheckIcon className="size-4 text-primary" /></M.ItemIndicator>
      </span>
    </M.RadioItem>
  );
}
export const DropdownMenuLabel = ({ className, ...p }: React.ComponentProps<typeof M.Label>) =>
  <M.Label className={cn("px-2 py-1.5 text-xs font-medium text-muted-foreground", className)} {...p} />;
export const DropdownMenuSeparator = ({ className, ...p }: React.ComponentProps<typeof M.Separator>) =>
  <M.Separator className={cn("-mx-1 my-1 h-px bg-border", className)} {...p} />;
export const DropdownMenuShortcut = ({ className, ...p }: React.ComponentProps<"span">) =>
  <span className={cn("ml-auto text-xs tracking-wide text-faint", className)} {...p} />;
