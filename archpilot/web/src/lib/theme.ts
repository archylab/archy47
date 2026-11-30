import type { Theme } from "./api";

// DankMaterialShell's Material 3 roles → this UI's tokens (see index.css).
const ROLES: Record<string, string> = {
  surface: "--background",
  on_surface: "--foreground",
  surface_container_low: "--card",
  surface_container_high: "--popover",
  surface_container: "--muted",
  surface_container_highest: "--accent",
  on_surface_variant: "--muted-foreground",
  outline_variant: "--border",
  outline: "--faint",
  primary: "--primary",
  on_primary: "--primary-foreground",
  primary_container: "--primary-soft",
  on_primary_container: "--primary-soft-foreground",
  error: "--destructive",
};

export function applyTheme(t: Theme) {
  const root = document.documentElement;
  for (const [role, v] of Object.entries(ROLES)) {
    const c = t.colors[role];
    if (c) root.style.setProperty(v, c);
  }
  const light = t.mode === "light";
  root.classList.toggle("dark", !light);
  root.style.colorScheme = light ? "light" : "dark";
  root.style.setProperty("--success", light ? "#2e7d32" : "#9bd49b");
  root.style.setProperty("--warning", light ? "#8a5a00" : "#f2c46d");
}
