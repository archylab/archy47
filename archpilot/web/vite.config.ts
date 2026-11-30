import { readFileSync } from "node:fs";
import { homedir } from "node:os";
import { resolve } from "node:path";
import react from "@vitejs/plugin-react";
import tailwindcss from "@tailwindcss/vite";
import { defineConfig } from "vite";

// `npm run dev` talks to the running archpilot server: it signs requests with the
// server's per-start token, the way the archpilot command's token URL would.
const state = process.env.XDG_STATE_HOME || resolve(homedir(), ".local/state");
const port = Number(process.env.ARCHPILOT_PORT || 47800);
const token = () => { try { return readFileSync(resolve(state, "archpilot/token"), "utf8").trim(); } catch { return ""; } };

export default defineConfig({
  plugins: [react(), tailwindcss()],
  resolve: { alias: { "@": resolve(import.meta.dirname, "src") } },
  // Built into ../ui, which is committed: installs (and the offline ISO) need no Node.
  build: { outDir: "../ui", emptyOutDir: true, chunkSizeWarningLimit: 900 },
  server: {
    proxy: {
      "/api": {
        target: `http://127.0.0.1:${port}`,
        changeOrigin: true,
        configure: proxy => proxy.on("proxyReq", req => req.setHeader("Cookie", `archpilot=${token()}`)),
      },
    },
  },
});
