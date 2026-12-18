import { useEffect, useRef, useState } from "react";
import { useStatus, type PrologClient } from "../prolog/client";
import type { ConsultResult } from "../types";

const SCRATCH = "scratch.pl";
const STORAGE_KEY = "path-of-prolog:scratch";

const DEFAULT_SCRATCH = `% Your own predicates, consulted into the running model (Ctrl+Enter).
% Everything is available: node/3, link/2, stat/3, mod/3, plan_build/3,
% solve_choices/4... Then query them from the Console tab, e.g.
%   ?- keystone_effect(Name, Effect).
%   ?- tagged_notables("Block", Names).

keystone_effect(Name, Effect) :-
    node(Id, keystone, Name),
    stat(Id, _, Effect).

tagged_notables(Tag, Names) :-
    findall(Name, notable_about(Tag, _, Name), Names0),
    sort(Names0, Names).

% Cheapest of a list of notables from a class start.
cheapest(Class, Names, Name-Points) :-
    findall(P-N, ( member(N, Names), node(Id, notable, N),
                   points_to(Class, Id, P, _) ), Ps),
    keysort(Ps, [Points-Name|_]).
`;

interface Props {
  client: PrologClient;
  files: string[];
  hidden: boolean;
  onConsulted: () => void;
}

/** Éditeur des fichiers Prolog chargés : brouillon personnel + fichiers du modèle. */
export function Editor({ client, files, hidden, onConsulted }: Props) {
  const status = useStatus(client);
  const editable = [SCRATCH, ...files.filter((f) => !f.startsWith("facts/")).sort((a, b) => (a === "model.pl" ? -1 : b === "model.pl" ? 1 : a.localeCompare(b)))];
  const [path, setPath] = useState(SCRATCH);
  const [texts, setTexts] = useState<Record<string, string>>(() => ({
    [SCRATCH]: localStorage.getItem(STORAGE_KEY) ?? DEFAULT_SCRATCH,
  }));
  const [originals, setOriginals] = useState<Record<string, string>>({});
  const [result, setResult] = useState<{ path: string; r: ConsultResult | null; error?: string } | null>(null);
  const [consulted, setConsulted] = useState<Set<string>>(new Set());
  const ta = useRef<HTMLTextAreaElement>(null);
  const gutter = useRef<HTMLDivElement>(null);

  // charge le fichier choisi depuis le système de fichiers du worker
  useEffect(() => {
    if (path === SCRATCH || texts[path] !== undefined || status.state !== "ready") return;
    client.readFile(path).then((t) => {
      setTexts((x) => ({ ...x, [path]: t ?? "" }));
      setOriginals((x) => ({ ...x, [path]: t ?? "" }));
    }, () => {});
  }, [path, texts, client, status.state]);

  useEffect(() => { localStorage.setItem(STORAGE_KEY, texts[SCRATCH] ?? ""); }, [texts]);

  // après un redémarrage de Prolog, on reconsulte ce qui l'avait été
  const lastReady = useRef(status);
  useEffect(() => {
    if (status.state !== "ready" || status === lastReady.current) return;
    lastReady.current = status;
    for (const f of consulted) void client.consult(f, texts[f] ?? "");
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [status]);

  const text = texts[path] ?? "";
  const modified = path !== SCRATCH && originals[path] !== undefined && originals[path] !== text;

  const consult = async () => {
    setResult({ path, r: null });
    try {
      const r = await client.consult(path, text);
      setResult({ path, r });
      setConsulted((s) => new Set(s).add(path));
      onConsulted();
    } catch (e) {
      setResult({ path, r: null, error: (e as Error).message });
    }
  };

  const onKey = (e: React.KeyboardEvent<HTMLTextAreaElement>) => {
    if ((e.ctrlKey || e.metaKey) && e.key === "Enter") { e.preventDefault(); void consult(); return; }
    if (e.key === "Tab" && !e.shiftKey) {
      e.preventDefault();
      const el = e.currentTarget, a = el.selectionStart, b = el.selectionEnd;
      const next = text.slice(0, a) + "    " + text.slice(b);
      setTexts((x) => ({ ...x, [path]: next }));
      requestAnimationFrame(() => { el.selectionStart = el.selectionEnd = a + 4; });
    }
  };

  const lines = text.split("\n").length;
  const errorLines = new Set(
    (result?.path === path ? result.r?.messages ?? [] : [])
      .flatMap((m) => [...m.text.matchAll(/:(\d+):(?:\d+:)?/g)].map((x) => Number(x[1]))));

  return (
    <div className="editor" hidden={hidden}>
      <div className="editor-bar">
        <select value={path} onChange={(e) => setPath(e.target.value)}>
          {editable.map((f) => (
            <option key={f} value={f}>
              {f === SCRATCH ? "scratch.pl (yours)" : f}
              {originals[f] !== undefined && texts[f] !== originals[f] ? " •" : ""}
            </option>
          ))}
        </select>
        <button className="primary" onClick={() => void consult()} title="Ctrl+Enter">Consult</button>
        {modified && <button onClick={() => setTexts((x) => ({ ...x, [path]: originals[path] }))}>Revert</button>}
        {path === SCRATCH && <button onClick={() => setTexts((x) => ({ ...x, [SCRATCH]: DEFAULT_SCRATCH }))} title="Restore the example">Reset</button>}
      </div>
      <div className="editor-body">
        <div className="gutter" ref={gutter}>
          {Array.from({ length: lines }, (_, i) => (
            <div key={i} className={errorLines.has(i + 1) ? "err" : ""}>{i + 1}</div>
          ))}
        </div>
        <textarea
          ref={ta}
          value={text}
          spellCheck={false}
          wrap="off"
          onChange={(e) => setTexts((x) => ({ ...x, [path]: e.target.value }))}
          onKeyDown={onKey}
          onScroll={(e) => { if (gutter.current) gutter.current.scrollTop = e.currentTarget.scrollTop; }}
        />
      </div>
      <div className="editor-out">
        {result?.path === path && !result.r && !result.error && <span className="muted">Consulting…</span>}
        {result?.path === path && result.error && <pre className="error">{result.error}</pre>}
        {result?.path === path && result.r && (
          <>
            <div className={result.r.ok ? "true" : "false"}>
              {result.r.ok ? `${path} consulted` : `${path}: errors`}
              {result.r.messages.length > 0 && ` · ${result.r.messages.length} message(s)`}
            </div>
            {result.r.messages.map((m, i) => (
              <pre key={i} className={m.kind === "error" ? "error" : "warning"}>{m.text.replace(/\[Thread main\] /g, "")}</pre>
            ))}
          </>
        )}
        {!result && (
          <p className="hint">
            {path === SCRATCH
              ? "Saved in your browser. Ctrl+Enter consults it into the model; query it from the Console."
              : "Edits to model files only live in this tab: Consult reloads the file into the running model, the build panel then uses it."}
          </p>
        )}
      </div>
    </div>
  );
}
