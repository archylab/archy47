import * as React from "react";
import { AlertDialog as A } from "radix-ui";
import { cn } from "@/lib/utils";
import { buttonVariants } from "./button";

export interface ConfirmOptions {
  title: string;
  body?: React.ReactNode;
  confirm?: string;
  danger?: boolean;
}

/** Promise-based confirm: `if (await confirm({...}))`. Render <ConfirmHost/> once. */
let open: ((o: ConfirmOptions, done: (v: boolean) => void) => void) | null = null;
export const confirm = (o: ConfirmOptions) =>
  new Promise<boolean>(res => (open ? open(o, res) : res(window.confirm(o.title))));

export function ConfirmHost() {
  const [req, setReq] = React.useState<{ o: ConfirmOptions; done: (v: boolean) => void } | null>(null);
  React.useEffect(() => { open = (o, done) => setReq({ o, done }); return () => { open = null; }; }, []);
  const close = (v: boolean) => { req?.done(v); setReq(null); };
  return (
    <A.Root open={!!req} onOpenChange={o => !o && close(false)}>
      <A.Portal>
        <A.Overlay className="fixed inset-0 z-50 bg-black/55 backdrop-blur-[2px] data-[state=open]:animate-in data-[state=open]:fade-in-0" />
        <A.Content className="fixed top-1/2 left-1/2 z-50 grid w-[calc(100%-2rem)] max-w-md -translate-x-1/2 -translate-y-1/2 gap-4 rounded-xl border bg-popover p-6 shadow-2xl data-[state=open]:animate-in data-[state=open]:fade-in-0 data-[state=open]:zoom-in-[0.97]">
          <A.Title className="text-base font-semibold">{req?.o.title}</A.Title>
          {req?.o.body && <A.Description className="text-sm leading-relaxed whitespace-pre-line text-muted-foreground">{req.o.body}</A.Description>}
          <div className="flex justify-end gap-2 pt-1">
            <A.Cancel className={buttonVariants({ variant: "ghost" })}>Cancel</A.Cancel>
            <A.Action className={cn(buttonVariants({ variant: req?.o.danger ? "destructive" : "default" }))} onClick={() => close(true)}>
              {req?.o.confirm ?? "OK"}
            </A.Action>
          </div>
        </A.Content>
      </A.Portal>
    </A.Root>
  );
}
