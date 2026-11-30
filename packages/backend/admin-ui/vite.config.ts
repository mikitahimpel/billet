import { defineConfig } from "vite";

// Served by the Api Worker under /admin/ behind Cloudflare Access.
export default defineConfig({
  base: "/admin/",
  build: {
    outDir: "dist",
    emptyOutDir: true,
    // The Worker's CSP allows only 'self' scripts and styles, so nothing may be inlined.
    assetsInlineLimit: 0,
    modulePreload: { polyfill: false },
  },
  server: {
    proxy: { "/admin/api": process.env.ADMIN_API_ORIGIN ?? "http://localhost:1337" },
  },
});
