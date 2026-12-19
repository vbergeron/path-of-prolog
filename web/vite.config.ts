import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";
import { readdirSync, statSync } from "node:fs";
import { join } from "node:path";

/*  Sizes of the repository's .pl files, known at build time: the loading
    bar advances in bytes. The deployed site downloads these files at the
    very commit that was built, so the sizes are exact. */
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

// relative base: works on https://<user>.github.io/<repo>/ as well as locally
export default defineConfig({
  base: "./",
  plugins: [react()],
  define: { __PL_SIZES__: JSON.stringify(prologSizes(join(__dirname, ".."))) },
  worker: { format: "es" },
  optimizeDeps: { exclude: ["swipl-wasm"] },
  build: { target: "es2022", chunkSizeWarningLimit: 1500 },
});
