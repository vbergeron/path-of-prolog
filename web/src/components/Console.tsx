import { forwardRef, useImperativeHandle, useRef, useState } from "react";
import type { PrologClient } from "../prolog/client";
import type { QueryResult } from "../types";

export interface ConsoleHandle { setInput: (t: string) => void }

interface Entry { id: number; query: string; result: QueryResult | null; error?: string; ms?: number }

const EXAMPLES: [string, string][] = [
  ["Class starts", "start(Class, Node)."],
  ["Witch ascendancies", "asc_of(\"Witch\", Id, Name)."],
  ["Cost of a notable", "node(Id, notable, \"Shockwaves\"), points_to(\"Warrior\", Id, Points, Path)."],
  ["Keystones", "node(Id, keystone, Name), stat(Id, 0, Effect)."],
  ["“Block” notables", "notable_about(\"Block\", Id, Name)."],
  ["Mechanics", "mechanic(Ref, M), M \\= choose_one(_)."],
  ["README example",
    "plan_build(\"Warrior\", [targets([1087, 52392, 14540])], B0),\n" +
    "solve_choices(B0, [str >= 40, dex >= 25], max(str), B),\n" +
    "build_attributes(B, Attrs)."],
  ["Ascendancy notables", "asc_notable(\"Ranger3\", Id, Name, Points)."],
];

export const Console = forwardRef<ConsoleHandle, { client: PrologClient; hidden: boolean }>(function Console({ client, hidden }, ref) {
  const [input, setInput] = useState(EXAMPLES[0][1]);
  const [entries, setEntries] = useState<Entry[]>([]);
  const [max, setMax] = useState(20);
  const [history, setHistory] = useState<string[]>([]);
  const [hpos, setHpos] = useState(-1);
  const ta = useRef<HTMLTextAreaElement>(null);
  const seq = useRef(0);

  useImperativeHandle(ref, () => ({
    setInput: (t: string) => { setInput(t); ta.current?.focus(); },
  }), []);

  const run = async () => {
    let q = input.trim();
    if (!q) return;
    if (q.endsWith(".")) q = q.slice(0, -1);
    const id = ++seq.current;
    setEntries((es) => [{ id, query: input.trim(), result: null }, ...es]);
    setHistory((h) => [input.trim(), ...h.filter((x) => x !== input.trim())].slice(0, 50));
    setHpos(-1);
    const t0 = performance.now();
    try {
      const result = await client.query(q, max);
      const ms = Math.round(performance.now() - t0);
      setEntries((es) => es.map((e) => (e.id === id ? { ...e, result, ms } : e)));
    } catch (e) {
      setEntries((es) => es.map((x) => (x.id === id ? { ...x, error: (e as Error).message } : x)));
    }
  };

  const onKey = (e: React.KeyboardEvent<HTMLTextAreaElement>) => {
    if (e.key === "Enter" && !e.shiftKey) { e.preventDefault(); void run(); return; }
    const atStart = ta.current?.selectionStart === 0;
    if (e.key === "ArrowUp" && atStart && history.length) {
      e.preventDefault();
      const n = Math.min(hpos + 1, history.length - 1);
      setHpos(n); setInput(history[n]);
    } else if (e.key === "ArrowDown" && atStart && hpos >= 0) {
      e.preventDefault();
      const n = hpos - 1;
      setHpos(n); setInput(n >= 0 ? history[n] : "");
    }
  };

  return (
    <section className="console" hidden={hidden}>
      <div className="console-main">
        <div className="console-input">
          <span className="prompt">?-</span>
          <textarea ref={ta} value={input} onChange={(e) => setInput(e.target.value)} onKeyDown={onKey}
                    rows={Math.min(8, input.split("\n").length + 1)} spellCheck={false} />
        </div>
        <div className="console-bar">
          <button className="primary" onClick={() => void run()}>Run ⏎</button>
          <label className="muted">max <select value={max} onChange={(e) => setMax(Number(e.target.value))}>
            {[1, 5, 20, 100, 500].map((n) => <option key={n} value={n}>{n}</option>)}
          </select> solutions</label>
          <span className="muted">Shift+⏎: new line · ↑: history</span>
          <button onClick={() => setEntries([])}>Clear</button>
        </div>
        <div className="console-out">
          {entries.map((e) => <EntryView key={e.id} e={e} onReuse={(q) => setInput(q)} />)}
          {entries.length === 0 && (
            <p className="hint">
              The whole database is loaded: <code>node/3</code>, <code>link/2</code>, <code>stat/3</code>, <code>mod/3</code>…
              and the model predicates (<code>plan_build/3</code>, <code>solve_choices/4</code>, <code>build_errors/2</code>…).
              Predicates consulted from the Prolog editor are available too. Long queries can be interrupted with “Stop” at the top right.
            </p>
          )}
        </div>
      </div>
      <aside className="console-side">
        <h3>Examples</h3>
        {EXAMPLES.map(([label, q]) => (
          <button key={label} className="example" onClick={() => setInput(q)}>
            <b>{label}</b>
            <code>{q}</code>
          </button>
        ))}
      </aside>
    </section>
  );
});

function EntryView({ e, onReuse }: { e: Entry; onReuse: (q: string) => void }) {
  const r = e.result;
  return (
    <div className="entry">
      <button className="entry-q" onClick={() => onReuse(e.query)} title="Reuse"><span className="prompt">?-</span> {e.query}</button>
      {!r && !e.error && <div className="muted">…</div>}
      {e.error && <div className="error">{e.error}</div>}
      {r && (
        <>
          {r.output && <pre className="output">{r.output}</pre>}
          {!r.ok && <pre className="error">{r.error}</pre>}
          {r.ok && r.solutions!.length === 0 && <div className="false">false.</div>}
          {r.ok && <Solutions sols={r.solutions!} />}
          {r.ok && (
            <div className="muted small">
              {r.solutions!.length} solution(s){r.more ? " (more available)" : ""} · {e.ms} ms
            </div>
          )}
        </>
      )}
    </div>
  );
}

function Solutions({ sols }: { sols: { name: string; value: string }[][] }) {
  if (sols.length === 0) return <div className="false">false.</div>;
  const cols = [...new Set(sols.flatMap((s) => s.map((b) => b.name)))];
  if (cols.length === 0) return <div className="true">true.</div>;
  return (
    <table className="sols">
      <thead><tr>{cols.map((c) => <th key={c}>{c}</th>)}</tr></thead>
      <tbody>
        {sols.map((s, i) => (
          <tr key={i}>{cols.map((c) => <td key={c}><code>{s.find((b) => b.name === c)?.value ?? ""}</code></td>)}</tr>
        ))}
      </tbody>
    </table>
  );
}
