import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";

// base relative : fonctionne sur https://<user>.github.io/<repo>/ comme en local
export default defineConfig({
  base: "./",
  plugins: [react()],
  worker: { format: "es" },
  optimizeDeps: { exclude: ["swipl-wasm"] },
  build: { target: "es2022", chunkSizeWarningLimit: 1500 },
});
