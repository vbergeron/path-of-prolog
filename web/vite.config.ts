import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";
import { readdirSync, statSync } from "node:fs";
import { join } from "node:path";

/*  Tailles des fichiers .pl du dépôt, connues au build : la barre de
    chargement avance en octets. Le site déployé télécharge ces fichiers au
    commit même qui a été construit, les tailles sont donc exactes. */
function prologSizes(root: string): Record<string, number> {
  const sizes: Record<string, number> = {};
  const walk = (dir: string, rel: string) => {
    for (const name of readdirSync(dir)) {
      const full = join(dir, name), path = rel ? `${rel}/${name}` : name;
      const st = statSync(full);
      if (st.isDirectory()) { if (rel === "" ? name === "facts" : path.startsWith("facts/")) walk(full, path); }
      else if (name.endsWith(".pl")) sizes[path] = st.size;
    }
  };
  walk(root, "");
  return sizes;
}

// base relative : fonctionne sur https://<user>.github.io/<repo>/ comme en local
export default defineConfig({
  base: "./",
  plugins: [react()],
  define: { __PL_SIZES__: JSON.stringify(prologSizes(join(__dirname, ".."))) },
  worker: { format: "es" },
  optimizeDeps: { exclude: ["swipl-wasm"] },
  build: { target: "es2022", chunkSizeWarningLimit: 1500 },
});
