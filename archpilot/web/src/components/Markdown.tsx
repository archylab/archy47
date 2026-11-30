import { memo, useState, type ReactNode } from "react";
import ReactMarkdown, { type Components } from "react-markdown";
import remarkGfm from "remark-gfm";
import { CheckIcon, CopyIcon, ShieldAlertIcon, TerminalIcon } from "lucide-react";
import { cn } from "@/lib/utils";

const ROOT = /(^|\n|;|&&|\|\|)\s*(sudo|pkexec|doas|run0)\s/;

function text(node: ReactNode): string {
  if (typeof node === "string" || typeof node === "number") return String(node);
  if (Array.isArray(node)) return node.map(text).join("");
  if (node && typeof node === "object" && "props" in node) return text((node as { props: { children?: ReactNode } }).props.children);
  return "";
}

export function CopyButton({ value, className, label = "Copy" }: { value: string; className?: string; label?: string }) {
  const [done, setDone] = useState(false);
  return (
    <button
      type="button"
      className={cn("inline-flex items-center gap-1 rounded px-1.5 py-0.5 text-xs text-muted-foreground transition hover:bg-accent hover:text-foreground", className)}
      onClick={async () => {
        await navigator.clipboard.writeText(value).catch(() => {});
        setDone(true);
        setTimeout(() => setDone(false), 1400);
      }}
    >
      {done ? <CheckIcon className="size-3.5" /> : <CopyIcon className="size-3.5" />}
      {done ? "Copied" : label}
    </button>
  );
}

function CodeBlock({ code, lang, sandbox }: { code: string; lang: string; sandbox: boolean }) {
  const root = ROOT.test(code);
  const label = root
    ? sandbox ? "Needs root · run it yourself in a terminal" : "Runs as root · you approve it with your password"
    : lang;
  return (
    <div className={cn("group/code overflow-hidden rounded-lg border bg-muted", root && "border-warning/40 bg-warning/5")}>
      <div className={cn("flex h-8 items-center gap-2 border-b px-3 text-xs text-muted-foreground", root && "border-warning/30 text-warning")}>
        {root ? <ShieldAlertIcon className="size-3.5" /> : (lang === "bash" || lang === "sh") && <TerminalIcon className="size-3.5" />}
        <span className="font-medium">{label}</span>
        <CopyButton value={code} className="ml-auto" />
      </div>
      <pre className="overflow-x-auto px-3.5 py-3 font-mono text-[12.5px] leading-relaxed"><code>{code}</code></pre>
    </div>
  );
}

export const Markdown = memo(function Markdown({ source, sandbox }: { source: string; sandbox: boolean }) {
  const components: Components = {
    pre: ({ children }) => {
      const child = Array.isArray(children) ? children[0] : children;
      const cls = (child as { props?: { className?: string } })?.props?.className || "";
      const lang = /language-([\w+-]+)/.exec(cls)?.[1] ?? "";
      return <CodeBlock code={text(children).replace(/\n$/, "")} lang={lang} sandbox={sandbox} />;
    },
    a: ({ href, children }) => <a href={href} target="_blank" rel="noreferrer">{children}</a>,
  };
  return (
    <div className="prose-chat text-[14.5px]">
      <ReactMarkdown remarkPlugins={[remarkGfm]} components={components}>{source}</ReactMarkdown>
    </div>
  );
});
