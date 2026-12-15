import { defineConfig, type Plugin } from "vite";
import framework from "@vitejs/plugin-react";

function runtimeConfigDevPlugin(): Plugin {
  return {
    name: "runtime-config-dev",
    configureServer(server) {
      server.middlewares.use("/config.json", (_req, res) => {
        res.setHeader("Content-Type", "application/json");
        res.setHeader("Cache-Control", "no-store");
        res.end(process.env.OIDC_DEV_CONFIG ?? "{}");
      });
    },
  };
}

export default defineConfig({
  envDir: false,
  plugins: [framework(), runtimeConfigDevPlugin()],
  resolve: { dedupe: ["oidc-client-ts"] },
  server: {
    headers: process.env.OIDC_DEV_CSP
      ? { "Content-Security-Policy": process.env.OIDC_DEV_CSP }
      : undefined,
    proxy: { "/api": "http://localhost:8080" },
  },
});
