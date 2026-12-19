/*  Worker : SWI-Prolog (WebAssembly) + base téléchargée depuis GitHub.
    Les requêtes sont synchrones côté Prolog ; on les garde hors du thread UI.  */
import SWIPL from "swipl-wasm/dist/swipl/swipl-web.js";
import wasmUrl from "swipl-wasm/dist/swipl/swipl-web.wasm?url";
import dataUrl from "swipl-wasm/dist/swipl/swipl-web.data?url";
import type { WorkerIn, WorkerOut } from "../types";

type Swipl = Awaited<ReturnType<typeof SWIPL>>;

const post = (m: WorkerOut) => (self as unknown as Worker).postMessage(m);
let swipl: Swipl | null = null;

const ROOT = "/app";

async function fetchText(url: string, onBytes: (n: number) => void): Promise<string> {
  const res = await fetch(url);
  if (!res.ok) throw new Error(`${res.status} ${res.statusText} — ${url}`);
  if (!res.body) return res.text();
  const reader = res.body.getReader();
  const chunks: Uint8Array[] = [];
  for (;;) {
    const { done, value } = await reader.read();
    if (done) break;
    chunks.push(value);
    onBytes(value.byteLength);
  }
  const all = new Uint8Array(chunks.reduce((n, c) => n + c.byteLength, 0));
  let o = 0;
  for (const c of chunks) { all.set(c, o); o += c.byteLength; }
  return new TextDecoder().decode(all);
}

/** Fichiers consultés par model.pl :  :- consult(nom). */
function consultedFiles(modelSrc: string): string[] {
  return [...modelSrc.matchAll(/^:-\s*consult\(\s*'?([\w./-]+?)'?\s*\)\s*\./gm)]
    .map((m) => (m[1].endsWith(".pl") ? m[1] : `${m[1]}.pl`));
}

/** Domaines de faits déclarés dans tree.pl :  tree_domains([graph, ...]). */
function treeDomains(treeSrc: string | undefined): string[] {
  const m = treeSrc?.match(/tree_domains\(\[([^\]]*)\]\)/);
  return m ? m[1].split(",").map((s) => s.trim()).filter(Boolean)
           : ["graph", "content", "rules", "classes", "layout"];
}

async function init(base: string, tree: string, glue: string) {
  const t0 = performance.now();
  let bytes = 0;
  const files: string[] = [];
  // octets attendus : tailles connues au build, remplacées par les tailles réelles
  const planned = new Set<string>(["model.pl"]);
  const received = new Map<string, number>();
  const finished = new Set<string>();
  let factsPlanned = false;
  const factsPrefix = `facts/${tree}/`;
  const totalBytes = () => {
    let t = 0;
    for (const p of planned) {
      const got = received.get(p) ?? 0;
      t += finished.has(p) ? got : Math.max(__PL_SIZES__[p] ?? 0, got);
    }
    if (!factsPlanned)
      for (const [p, n] of Object.entries(__PL_SIZES__)) if (p.startsWith(factsPrefix)) t += n;
    return Math.max(t, bytes);
  };
  const progress = (phase: string, file: string, done: number, total: number) =>
    post({ type: "progress", phase, progress: { file, done, total, bytes, totalBytes: totalBytes() } });

  progress("Starting SWI-Prolog", "", 0, 1);
  const enginePromise = SWIPL({
    arguments: ["-q"],
    locateFile: (p: string) => (p.endsWith(".wasm") ? wasmUrl : p.endsWith(".data") ? dataUrl : p),
    print: () => {},
    printErr: (s: string) => console.warn("[swipl]", s),
  } as Parameters<typeof SWIPL>[0]);

  // 1. le modèle : model.pl puis les fichiers qu'il consulte
  const sources = new Map<string, string>();
  let total = 1;
  const get = async (path: string) => {
    planned.add(path);
    const txt = await fetchText(base + path, (n) => {
      bytes += n;
      received.set(path, (received.get(path) ?? 0) + n);
      progress("Downloading", path, files.length, total);
    });
    finished.add(path);
    sources.set(path, txt);
    files.push(path);
    progress("Downloading", path, files.length, total);
  };
  await get("model.pl");
  const modelFiles = consultedFiles(sources.get("model.pl")!);
  total += modelFiles.length;
  await Promise.all(modelFiles.map(get));
  // 2. les faits : facts/<tag>/<domaine>.pl
  const factFiles = treeDomains(sources.get("tree.pl")).map((d) => `facts/${tree}/${d}.pl`);
  total += factFiles.length;
  factFiles.forEach((f) => planned.add(f));
  factsPlanned = true;
  await Promise.all(factFiles.map(get));

  swipl = await enginePromise;
  const FS = swipl.FS;
  for (const [path, txt] of sources) {
    const full = `${ROOT}/${path}`;
    FS.mkdirTree(full.slice(0, full.lastIndexOf("/")));
    FS.writeFile(full, txt);
  }
  FS.writeFile(`${ROOT}/ui.pl`, glue);

  progress("Consulting the model", "model.pl", files.length, total);
  await tick();
  must(`working_directory(_, '${ROOT}/'), consult(model), consult(ui)`);
  progress(`Loading tree ${tree}`, `facts/${tree}/`, files.length, total);
  await tick();
  must(`load_tree('${tree.replace(/'/g, "\\'")}')`);
  post({ type: "ready", ms: Math.round(performance.now() - t0), files });
}

/** Chemin dans /app, sans remontée. */
function safePath(path: string): string {
  if (!/^[\w./-]+\.pl$/.test(path) || path.split("/").includes("..")) throw new Error(`Invalid path: ${path}`);
  return `${ROOT}/${path}`;
}

const tick = () => new Promise((r) => setTimeout(r, 0));

function must(goal: string) {
  const r = swipl!.prolog.query(goal).once() as { error?: boolean; message?: string; success?: boolean } | false;
  if (!r || r.error || r.success === false) throw new Error(`${goal} : ${(r && r.message) || "failed"}`);
}

function once(goal: string, input: Record<string, unknown>): string {
  const r = swipl!.prolog.query(goal, input).once() as { J?: string; error?: boolean; message?: string } | false;
  if (!r || typeof r.J !== "string") throw new Error((r && r.message) || "unexpected failure");
  return r.J;
}

self.onmessage = async (ev: MessageEvent<WorkerIn>) => {
  const m = ev.data;
  if (m.type === "init") {
    try { await init(m.base, m.tree, m.glue); }
    catch (e) { post({ type: "failed", error: String((e as Error).message ?? e) }); }
    return;
  }
  if (!swipl) { post({ type: "error", id: m.id, error: "Prolog is not ready" }); return; }
  try {
    let json: string;
    if (m.type === "run") json = once("ui_run(T, J)", { T: m.goal });
    else if (m.type === "query") json = once("ui_query(T, M, J)", { T: m.text, M: m.max });
    else if (m.type === "read") {
      const full = safePath(m.path);
      json = JSON.stringify(swipl.FS.analyzePath(full).exists ? swipl.FS.readFile(full, { encoding: "utf8" }) : null);
    } else {
      const full = safePath(m.path);
      swipl.FS.writeFile(full, m.text);
      json = once("ui_consult(F, J)", { F: full });
    }
    post({ type: "result", id: m.id, json });
  } catch (e) {
    post({ type: "error", id: m.id, error: String((e as Error).message ?? e) });
  }
};
