import { useEffect, useState, useSyncExternalStore } from "react";
import glue from "./ui.pl?raw";
import { rawUrl, type SourceConfig } from "../config";
import type { ConsultResult, LoadProgress, QueryResult, WorkerIn, WorkerOut } from "../types";

export type Status =
  | { state: "loading"; phase: string; progress: LoadProgress | null }
  | { state: "ready"; ms: number; files: string[] }
  | { state: "failed"; error: string };

interface Pending { resolve: (json: string) => void; reject: (e: Error) => void }

/** Client du worker Prolog : une file de requêtes, redémarrable. */
export class PrologClient {
  private worker!: Worker;
  private seq = 0;
  private pending = new Map<number, Pending>();
  private listeners = new Set<() => void>();
  status: Status = { state: "loading", phase: "Starting", progress: null };
  busy = 0;

  constructor(private cfg: SourceConfig) { this.start(); }

  private start() {
    this.worker = new Worker(new URL("./worker.ts", import.meta.url), { type: "module" });
    this.worker.onmessage = (ev: MessageEvent<WorkerOut>) => this.onMessage(ev.data);
    this.worker.onerror = (ev) => this.set({ state: "failed", error: ev.message || "worker error" });
    this.post({ type: "init", base: rawUrl(this.cfg, ""), tree: this.cfg.tree, glue });
  }

  /** Arrête une requête trop longue : le worker est remplacé et la base rechargée. */
  restart() {
    this.worker.terminate();
    for (const p of this.pending.values()) p.reject(new Error("Query interrupted"));
    this.pending.clear();
    this.busy = 0;
    this.set({ state: "loading", phase: "Restarting", progress: null });
    this.start();
  }

  private post(m: WorkerIn) { this.worker.postMessage(m); }

  private onMessage(m: WorkerOut) {
    switch (m.type) {
      case "progress": this.set({ state: "loading", phase: m.phase, progress: m.progress }); break;
      case "ready": this.set({ state: "ready", ms: m.ms, files: m.files }); break;
      case "failed": this.set({ state: "failed", error: m.error }); break;
      case "result":
      case "error": {
        const p = this.pending.get(m.id);
        if (!p) return;
        this.pending.delete(m.id);
        this.busy--;
        this.emit();
        if (m.type === "result") p.resolve(m.json); else p.reject(new Error(m.error));
      }
    }
  }

  private set(s: Status) { this.status = s; this.emit(); }
  private emit() { for (const l of this.listeners) l(); }

  subscribe = (l: () => void) => { this.listeners.add(l); return () => { this.listeners.delete(l); }; };

  private send(make: (id: number) => WorkerIn): Promise<string> {
    const id = ++this.seq;
    this.busy++;
    this.emit();
    return new Promise((resolve, reject) => {
      this.pending.set(id, { resolve, reject });
      this.post(make(id));
    });
  }

  /** Exécute un but où la variable Out porte le résultat (JSON). */
  async run<T>(goal: string): Promise<T> {
    const r = JSON.parse(await this.send((id) => ({ type: "run", id, goal }))) as
      { ok: boolean; value?: T; error?: string };
    if (!r.ok) throw new Error(r.error ?? "failed");
    return r.value as T;
  }

  /** Contenu d'un fichier chargé (null s'il n'existe pas). */
  async readFile(path: string): Promise<string | null> {
    return JSON.parse(await this.send((id) => ({ type: "read", id, path }))) as string | null;
  }

  /** Écrit un fichier puis le (re)consulte. */
  async consult(path: string, text: string): Promise<ConsultResult> {
    return JSON.parse(await this.send((id) => ({ type: "consult", id, path, text }))) as ConsultResult;
  }

  /** Requête libre de la console. */
  async query(text: string, max: number): Promise<QueryResult> {
    return JSON.parse(await this.send((id) => ({ type: "query", id, text, max }))) as QueryResult;
  }
}

export function useStatus(client: PrologClient): Status {
  return useSyncExternalStore(client.subscribe, () => client.status);
}

export function useBusy(client: PrologClient): boolean {
  return useSyncExternalStore(client.subscribe, () => client.busy > 0);
}

/** Résultat d'un but, recalculé quand `goal` change (null = rien à demander). */
export function useGoal<T>(client: PrologClient, goal: string | null, ready: boolean) {
  const [state, setState] = useState<{ goal: string | null; value: T | null; error: string | null }>(
    { goal: null, value: null, error: null });
  useEffect(() => {
    if (!goal || !ready) return;
    let live = true;
    client.run<T>(goal).then(
      (value) => live && setState({ goal, value, error: null }),
      (e: Error) => live && setState({ goal, value: null, error: e.message }));
    return () => { live = false; };
  }, [client, goal, ready]);
  return state.goal === goal ? state : { goal, value: null, error: null };
}

/** Construction de termes Prolog sûrs à partir de valeurs JS. */
export const pl = {
  str: (s: string) => `"${s.replace(/\\/g, "\\\\").replace(/"/g, '\\"').replace(/\n/g, "\\n")}"`,
  atom: (s: string) => `'${s.replace(/\\/g, "\\\\").replace(/'/g, "\\'")}'`,
  num: (n: number) => (Number.isFinite(n) ? String(n) : "0"),
  ints: (ns: number[]) => `[${ns.map((n) => String(Math.trunc(n))).join(", ")}]`,
  list: (xs: string[]) => `[${xs.join(", ")}]`,
};
