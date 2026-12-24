import { defineConfig } from "vitest/config";
import { NAME } from "./src/client/brand.ts";

export default defineConfig({
  build: { target: "es2022" },
  // `wrangler dev` runs the room server on this port.
  server: { proxy: { "/api": { target: "http://localhost:8787", ws: true } } },
  plugins: [{ name: "brand", transformIndexHtml: (html) => html.replaceAll("%NAME%", NAME) }],
  test: { include: ["tests/**/*.test.ts"] },
});
