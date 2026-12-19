import { useEffect, useState } from "react";
import { pl, type PrologClient } from "../prolog/client";
import type { TreeModel } from "../model";
import type { AscNotable, SearchHit } from "../types";
import {
  ATTR_OPTIONS, QTY_LABELS, newQty,
  type BuildSpec, type Constraint, type Objective, type Qty, type QtyKind,
} from "../build";

interface Props {
  client: PrologClient;
  tree: TreeModel;
  spec: BuildSpec;
  updateSpec: (p: Partial<BuildSpec>) => void;
  changeClass: (c: string) => void;
  changeAsc: (a: string | null) => void;
  ascNotables: AscNotable[] | null;
  templates: string[];
  auto: boolean;
  setAuto: (b: boolean) => void;
  manual: boolean;
  onPlan: () => void;
  onClear: () => void;
  onExample: () => void;
  onSelect: (id: number) => void;
  toggleTarget: (id: number) => void;
  setHits: (s: Set<number>) => void;
}

export function BuildPanel(p: Props) {
  const { tree, spec } = p;
  const cls = tree.classes.find((c) => c.name === spec.cls);
  const ascs = (cls?.ascendancies ?? []).map((id) => tree.ascendancies.get(id)!).filter(Boolean);

  return (
    <div className="build-panel">
      <section>
        <h3>Class</h3>
        <div className="row">
          <select value={spec.cls} onChange={(e) => p.changeClass(e.target.value)}>
            {tree.classes.map((c) => (
              <option key={c.name} value={c.name}>
                {c.name} — {c.base.join("/")}{c.ascendancies.length ? "" : " (no ascendancy)"}
              </option>
            ))}
          </select>
        </div>
        <div className="row">
          <select value={spec.asc ?? ""} onChange={(e) => p.changeAsc(e.target.value || null)} disabled={!ascs.length}>
            <option value="">— no ascendancy —</option>
            {ascs.map((a) => <option key={a.id} value={a.id}>{a.name}</option>)}
          </select>
        </div>
      </section>

      <Search client={p.client} cls={spec.cls} onSelect={p.onSelect} toggleTarget={p.toggleTarget} setHits={p.setHits}
              targets={new Set([...spec.targets, ...spec.ascTargets])} />

      <section>
        <h3>Targets <span className="muted">({spec.targets.length})</span></h3>
        {spec.targets.length === 0 && <p className="hint">Double-click a node in the tree, or use the search.</p>}
        <div className="chips">
          {spec.targets.map((id) => (
            <span key={id} className={`chip kind-${tree.byId.get(id)?.kind}`}>
              <button className="chip-label" onClick={() => p.onSelect(id)}>{tree.byId.get(id)?.name ?? id}</button>
              <button className="chip-x" onClick={() => p.toggleTarget(id)} title="Remove">×</button>
            </span>
          ))}
        </div>
      </section>

      {spec.asc && (
        <section>
          <h3>Ascendancy notables</h3>
          {!p.ascNotables && <p className="hint">…</p>}
          <ul className="asc-list">
            {p.ascNotables?.map((n) => (
              <li key={n.id}>
                <label>
                  <input type="checkbox" checked={spec.ascTargets.includes(n.id)} onChange={() => p.toggleTarget(n.id)} />
                  <button className="link-btn" onClick={() => p.onSelect(n.id)}>{n.name}</button>
                </label>
                <span className="muted">{n.points} pt{n.points > 1 ? "s" : ""}</span>
              </li>
            ))}
          </ul>
        </section>
      )}

      <section>
        <h3>Constraints <span className="muted">(CLP(FD))</span></h3>
        {spec.constraints.map((c, i) => (
          <ConstraintRow key={i} c={c} templates={p.templates}
            onChange={(nc) => p.updateSpec({ constraints: spec.constraints.map((x, j) => (j === i ? nc : x)) })}
            onRemove={() => p.updateSpec({ constraints: spec.constraints.filter((_, j) => j !== i) })} />
        ))}
        <button className="small-btn" onClick={() => p.updateSpec({ constraints: [...spec.constraints, { qty: newQty("str"), op: ">=", value: 20 }] })}>
          + constraint
        </button>
        <h3>Objective</h3>
        <ObjectiveRow o={spec.objective} templates={p.templates} onChange={(objective) => p.updateSpec({ objective })} />
        <datalist id="templates">{p.templates.map((t) => <option key={t} value={t} />)}</datalist>
      </section>

      <section className="actions">
        <button className="primary" onClick={p.onPlan} disabled={!spec.targets.length && !spec.ascTargets.length}>
          Plan
        </button>
        <label className="check"><input type="checkbox" checked={p.auto} onChange={(e) => p.setAuto(e.target.checked)} /> auto</label>
        <button onClick={p.onClear}>Clear</button>
        <button onClick={p.onExample} title="The README example">Example</button>
      </section>
      {p.manual && <p className="hint">Allocation edited by hand: choices are re-solved on this allocation. “Plan” starts again from the targets.</p>}
    </div>
  );
}

function Search({ client, cls, onSelect, toggleTarget, setHits, targets }: {
  client: PrologClient; cls: string; onSelect: (id: number) => void; toggleTarget: (id: number) => void;
  setHits: (s: Set<number>) => void; targets: Set<number>;
}) {
  const [q, setQ] = useState("");
  const [hits, setLocal] = useState<SearchHit[]>([]);
  useEffect(() => {
    const text = q.trim();
    if (text.length < 2) { setLocal([]); setHits(new Set()); return; }
    let live = true;
    const t = setTimeout(() => {
      client.run<SearchHit[]>(`ui_search(${pl.str(cls)}, ${pl.str(text)}, 60, Out)`).then((h) => {
        if (!live) return;
        setLocal(h);
        setHits(new Set(h.map((x) => x.id)));
      }, () => {});
    }, 200);
    return () => { live = false; clearTimeout(t); };
  }, [q, cls, client, setHits]);

  return (
    <section>
      <h3>Search</h3>
      <input type="search" placeholder="name or stat: “shock”, “block”…" value={q} onChange={(e) => setQ(e.target.value)} />
      {hits.length > 0 && (
        <ul className="hits">
          {hits.map((h) => (
            <li key={h.id}>
              <button className={`hit kind-${h.kind}`} onClick={() => onSelect(h.id)} title={h.match ?? undefined}>
                <span className="hit-name">{h.name}</span>
                <span className="muted"> {h.kind}{h.ascendancy ? ` · ${h.ascendancy}` : ""}</span>
                {h.match && <span className="hit-match">{h.match}</span>}
              </button>
              {h.kind !== "mastery" && (
                <button className={`chip-x ${targets.has(h.id) ? "on" : ""}`} onClick={() => toggleTarget(h.id)}
                        title={targets.has(h.id) ? "Remove from targets" : "Add to targets"}>
                  {targets.has(h.id) ? "★" : "☆"}
                </button>
              )}
            </li>
          ))}
        </ul>
      )}
    </section>
  );
}

function QtyEditor({ q, onChange, templates }: { q: Qty; onChange: (q: Qty) => void; templates: string[] }) {
  return (
    <>
      <select value={q.kind} onChange={(e) => onChange({ ...q, kind: e.target.value as QtyKind })}>
        {(Object.keys(QTY_LABELS) as QtyKind[]).map((k) => <option key={k} value={k}>{QTY_LABELS[k]}</option>)}
      </select>
      {q.kind === "stat" && (
        <input className="template" list="templates" value={q.template} placeholder={templates[0] ?? "#% increased Damage"}
               onChange={(e) => onChange({ ...q, template: e.target.value })} />
      )}
      {q.kind === "count" && (
        <select value={q.option} onChange={(e) => onChange({ ...q, option: e.target.value })}>
          {ATTR_OPTIONS.map((o) => <option key={o} value={o}>{o}</option>)}
        </select>
      )}
    </>
  );
}

function ConstraintRow({ c, onChange, onRemove, templates }: {
  c: Constraint; onChange: (c: Constraint) => void; onRemove: () => void; templates: string[];
}) {
  return (
    <div className="constraint">
      <QtyEditor q={c.qty} templates={templates} onChange={(qty) => onChange({ ...c, qty })} />
      <select className="op" value={c.op} onChange={(e) => onChange({ ...c, op: e.target.value as Constraint["op"] })}>
        <option value=">=">≥</option>
        <option value="=<">≤</option>
      </select>
      <input className="num" type="number" value={c.value} onChange={(e) => onChange({ ...c, value: Number(e.target.value) })} />
      <button className="chip-x" onClick={onRemove} title="Delete">×</button>
    </div>
  );
}

function ObjectiveRow({ o, onChange, templates }: { o: Objective; onChange: (o: Objective) => void; templates: string[] }) {
  return (
    <div className="constraint">
      <select value={o.kind} onChange={(e) => onChange({ ...o, kind: e.target.value as Objective["kind"] })}>
        <option value="none">none</option>
        <option value="max">maximize</option>
        <option value="min">minimize</option>
      </select>
      {o.kind !== "none" && <QtyEditor q={o.qty} templates={templates} onChange={(qty) => onChange({ ...o, qty })} />}
    </div>
  );
}
