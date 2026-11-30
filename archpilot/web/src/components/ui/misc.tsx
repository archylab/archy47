import * as React from "react";
import { Collapsible as Co } from "radix-ui";
import { cva, type VariantProps } from "class-variance-authority";
import { cn } from "@/lib/utils";

export const Collapsible = Co.Root;
export const CollapsibleTrigger = Co.Trigger;
export const CollapsibleContent = ({ className, ...p }: React.ComponentProps<typeof Co.Content>) =>
  <Co.Content className={cn("overflow-hidden data-[state=closed]:animate-collapsible-up data-[state=open]:animate-collapsible-down", className)} {...p} />;

export const Kbd = ({ className, ...p }: React.ComponentProps<"kbd">) =>
  <kbd className={cn("inline-flex h-5 min-w-5 items-center justify-center rounded border border-b-2 bg-muted px-1.5 font-sans text-[11px] font-medium text-muted-foreground", className)} {...p} />;

export const badgeVariants = cva("inline-flex items-center gap-1 rounded-md border px-1.5 py-0.5 text-xs font-medium whitespace-nowrap [&_svg]:size-3", {
  variants: {
    variant: {
      default: "border-transparent bg-accent text-muted-foreground",
      primary: "border-transparent bg-primary-soft text-primary-soft-foreground",
      success: "border-success/30 bg-success/10 text-success",
      warning: "border-warning/30 bg-warning/10 text-warning",
      destructive: "border-destructive/30 bg-destructive/10 text-destructive",
      outline: "text-muted-foreground",
    },
  },
  defaultVariants: { variant: "default" },
});
export const Badge = ({ className, variant, ...p }: React.ComponentProps<"span"> & VariantProps<typeof badgeVariants>) =>
  <span className={cn(badgeVariants({ variant }), className)} {...p} />;

export const Input = ({ className, ...p }: React.ComponentProps<"input">) =>
  <input className={cn("flex h-9 w-full rounded-md border bg-transparent px-3 text-sm outline-none transition placeholder:text-faint focus-visible:border-ring focus-visible:ring-2 focus-visible:ring-ring/30", className)} {...p} />;

export const Spinner = ({ className }: { className?: string }) => (
  <svg className={cn("size-4 animate-spin", className)} viewBox="0 0 24 24" fill="none">
    <circle cx="12" cy="12" r="9" stroke="currentColor" strokeOpacity="0.2" strokeWidth="3" />
    <path d="M21 12a9 9 0 0 0-9-9" stroke="currentColor" strokeWidth="3" strokeLinecap="round" />
  </svg>
);
