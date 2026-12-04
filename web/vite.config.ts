import { reactRouter } from "@react-router/dev/vite";
import tailwindcss from "@tailwindcss/vite";
import { defineConfig } from "vite";

const api = process.env.VENUS_URL ?? "http://127.0.0.1:3000";

export default defineConfig({
  base: "/",
  plugins: [tailwindcss(), reactRouter()],
  resolve: { tsconfigPaths: true },
  server: {
    proxy: {
      "/api": api,
      "/script.js": api,
      "/recorder.js": api,
      "/q": api,
      "/p": api,
      "/mcp": api,
      "/compat": api,
      "/health": api,
      "/ready": api,
    },
  },
});
