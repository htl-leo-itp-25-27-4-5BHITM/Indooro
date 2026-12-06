import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";
import { editorChunk } from "./scripts/chunk-groups.mjs";

export default defineConfig({
  base: "/admin/next/",
  plugins: [react()],
  build: {
    manifest: true,
    outDir: "dist",
    emptyOutDir: true,
    rollupOptions: {
      output: {
        // Keep vendor boundaries explicit so deferred views stay deferred.
        onlyExplicitManualChunks: true,
        manualChunks(id) {
          const group = editorChunk(id);
          if (group) return group;
          if (!id.includes("/node_modules/")) return;
          if (/\/(react|react-dom|scheduler)\//.test(id)) return "react-vendor";
        }
      }
    }
  }
});
