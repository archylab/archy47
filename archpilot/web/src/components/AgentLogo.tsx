import { BotIcon } from "lucide-react";
import { LOGOS } from "@/lib/logos";
import { cn } from "@/lib/utils";

export const AGENT_ORDER = ["claude", "codex", "grok", "antigravity"];
export const AGENT_MAKER: Record<string, string> = { claude: "Anthropic", codex: "OpenAI", grok: "xAI", antigravity: "Google" };

export function AgentLogo({ agent, className }: { agent?: string | null; className?: string }) {
  const l = agent ? LOGOS[agent] : undefined;
  if (!l) return <BotIcon className={cn("size-4", className)} />;
  return (
    <svg viewBox="0 0 24 24" className={cn("size-4 shrink-0", className)} fill={l.color} aria-hidden>
      <path d={l.d} />
    </svg>
  );
}

/** The logo on a rounded tile, as used for avatars. */
export function AgentAvatar({ agent, className }: { agent?: string | null; className?: string }) {
  return (
    <span className={cn("inline-flex size-7 shrink-0 items-center justify-center rounded-lg border bg-card", className)}>
      <AgentLogo agent={agent} className="size-[15px]" />
    </span>
  );
}

export function ArchpilotMark({ className }: { className?: string }) {
  return (
    <svg viewBox="0 0 24 24" className={cn("size-5", className)} fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round" aria-hidden>
      <path d="M12 3 4 20l8-4 8 4-8-17Z" fill="currentColor" fillOpacity="0.18" />
    </svg>
  );
}
