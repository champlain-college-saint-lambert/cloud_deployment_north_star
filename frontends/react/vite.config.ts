import { defineConfig } from "vite";
import framework from "@vitejs/plugin-react";

export default defineConfig({
  envDir: false,
  plugins: [framework()],
  resolve: { dedupe: ["oidc-client-ts"] },
  server: {
    headers: process.env.OIDC_DEV_CSP
      ? { "Content-Security-Policy": process.env.OIDC_DEV_CSP }
      : undefined,
    proxy: { "/api": "http://localhost:8080" },
  },
});
