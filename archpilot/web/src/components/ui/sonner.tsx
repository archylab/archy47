import { Toaster as Sonner } from "sonner";

export const Toaster = () => (
  <Sonner
    position="bottom-center"
    toastOptions={{
      classNames: {
        toast: "!bg-popover !text-foreground !border-border !rounded-lg !shadow-xl !text-sm",
        description: "!text-muted-foreground",
        actionButton: "!bg-primary !text-primary-foreground",
      },
    }}
  />
);
