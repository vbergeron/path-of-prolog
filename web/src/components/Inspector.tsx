import type { TreeModel } from "../model";
import type { BuildReport, NodeInfo, PathInfo } from "../types";
import { explainError, fillTemplate, modelGoal, type BuildSpec } from "../build";

interface Props {
  tree: TreeModel;
  node: NodeInfo | null;
  nodeError: string | null;
  path: PathInfo | null;
  pathError: string | null;
  alloc: number[];
  spec: BuildSpec;
  report: BuildReport | null;
  reportError: string | null;
  lastGoal: { spec: BuildSpec; alloc?: number[] } | null;
  toggleTarget: (id: number) => void;
  allocatePath: (path: number[]) => void;
  removeNode: (id: number) => void;
  onSelect: (id: number) => void;
  openInConsole: (text: string) => void;
}

export function Inspector(p: Props) {
  return (
    <aside className="panel right">
      <NodeCard {...p} />
      <ReportCard {...p} />
    </aside>
  );
}

function NodeCard({ tree, node, nodeError, path, pathError, alloc, spec, toggleTarget, allocatePath, removeNode, onSelect, openInConsole }: Props) {
  if (nodeError) return <section><p className="error">{nodeError}</p></section>;
  if (!node) return (
    <section className="empty">
      <h3>Node</h3>
      <p className="hint">Click a node in the tree to see its stats and the path from your build.</p>
    </section>
  );
  const isTarget = spec.targets.includes(node.id) || spec.ascTargets.includes(node.id);
  const inAlloc = alloc.includes(node.id);
  const pickable = node.kind !== "start" && node.kind !== "asc_start";
  return (
    <section className="node-card">
      <h2 className={`kind-${node.kind}`}>{node.name || "(unnamed)"}</h2>
      <div className="meta">
        <span className={`kind kind-${node.kind}`}>{node.kind}</span>
        <span className="muted">#{node.id}</span>
        {node.ascendancy && <span className="muted">{tree.ascendancies.get(node.ascendancy)?.name ?? node.ascendancy}</span>}
        <button className="link-btn" onClick={() => openInConsole(`ui_node(${node.id}, Out).`)}>→ console</button>
      </div>
      {node.stats.length > 0 && <ul className="stats">{node.stats.map((s, i) => <li key={i}>{s}</li>)}</ul>}
      {node.skills.length > 0 && <p>Grants skill: <b>{node.skills.join(", ")}</b></p>}
      {node.flavour && <p className="flavour">{node.flavour}</p>}
      {node.options.length > 0 && (
        <>
          <h4>Options</h4>
          <ul className="options">
            {node.options.map((o) => (
              <li key={o.option}>
                <b>{o.label}</b> {o.stats.length > 0 && <span className="muted">— {o.stats.join(" · ")}</span>}
                {o.requires && <div className="req">requires {o.requires}</div>}
              </li>
            ))}
          </ul>
        </>
      )}
      {node.overrides.length > 0 && (
        <>
          <h4>Replaced when</h4>
          {node.overrides.map((o) => (
            <p key={o.when}><b>{o.when}</b> : {o.stats.join(" · ")}</p>
          ))}
        </>
      )}
      {node.requires.length > 0 && (
        <p className="req">Unlocked by: {node.requires.map((id) => (
          <button key={id} className="link-btn" onClick={() => onSelect(id)}>{tree.byId.get(id)?.name ?? id}</button>
        ))}</p>
      )}
      {node.mechanics.length > 0 && <p className="mech">Mechanics: <code>{node.mechanics.join(", ")}</code></p>}
      {node.flags.length > 0 && <p className="muted">Flags: {node.flags.join(", ")}</p>}

      <div className="node-actions">
        {pickable && (
          <button onClick={() => toggleTarget(node.id)}>{isTarget ? "★ Remove target" : "☆ Add as target"}</button>
        )}
        {inAlloc ? (
          pickable && <button onClick={() => removeNode(node.id)}>Deallocate</button>
        ) : path ? (
          <button onClick={() => allocatePath(path.path)} disabled={!path.path.length}>
            Allocate path (+{path.points} pt{path.points > 1 ? "s" : ""})
          </button>
        ) : null}
      </div>
      {!inAlloc && pickable && pathError && (
        <p className="req">No path in this context (class, ascendancy, locked node or another class's start).</p>
      )}
      {!inAlloc && path && <p className="muted">{path.path.length} node(s) to add from {alloc.length ? "the build" : "the start"}.</p>}
    </section>
  );
}

function ReportCard({ tree, report, reportError, lastGoal, onSelect, openInConsole }: Props) {
  if (reportError) return <section><h3>Build</h3><p className="error">{reportError}</p></section>;
  if (!report || !lastGoal) return (
    <section className="empty">
      <h3>Build</h3>
      <p className="hint">Pick targets: Prolog plans the path (greedy) then solves attribute and variant choices with CLP(FD).</p>
    </section>
  );
  const goal = modelGoal(lastGoal.spec, lastGoal.alloc);
  if (!report.planned) return (
    <section>
      <h3>Build</h3>
      <p className="error">No plan: a target is unreachable in this context (class, ascendancy, locked nodes).</p>
      <GoalBlock goal={goal} openInConsole={openInConsole} />
    </section>
  );
  const a = report.attributes!;
  return (
    <section className="report">
      <h3>Build {report.errors!.length === 0 ? <span className="ok">valid</span> : <span className="bad">invalid</span>}</h3>
      <div className="kpis">
        <div><b>{report.main_points}</b><span>points{report.extra_points ? ` (+${report.extra_points} granted)` : ""}</span></div>
        <div><b>{report.asc_points}</b><span>ascendancy</span></div>
        <div><b className="str">{a.str ?? "?"}</b><span>Str</span></div>
        <div><b className="dex">{a.dex ?? "?"}</b><span>Dex</span></div>
        <div><b className="int">{a.int ?? "?"}</b><span>Int</span></div>
      </div>
      {!report.solved && <p className="error">Unsatisfiable constraints: choices left unsolved.</p>}
      {report.errors!.length > 0 && (
        <ul className="errors">{report.errors!.map((e) => <li key={e}>{explainError(e)} <code>{e}</code></li>)}</ul>
      )}
      {report.choices!.length > 0 && (
        <>
          <h4>Solved choices</h4>
          <ul className="choices">
            {report.choices!.map((c) => (
              <li key={c.node}>
                <button className="link-btn" onClick={() => onSelect(c.node)}>{c.name} <span className="muted">#{c.node}</span></button>
                → <b>{c.label}</b>
              </li>
            ))}
          </ul>
        </>
      )}
      {report.effects!.length > 0 && (
        <>
          <h4>Active effects</h4>
          <ul className="effects">{report.effects!.map((e) => <li key={e}><code>{e}</code></li>)}</ul>
        </>
      )}
      {report.summary!.length > 0 && (
        <>
          <h4>Total stats</h4>
          <ul className="stats">{report.summary!.map((s) => <li key={s.template}>{fillTemplate(s.template, s.value)}</li>)}</ul>
        </>
      )}
      {(report.skills?.length ?? 0) > 0 && (
        <>
          <h4>Granted skills</h4>
          <ul className="skills">
            {report.skills!.map((g) => (
              <li key={`${g.node}-${g.name}`}>
                {g.node !== null
                  ? <button className="link-btn" onClick={() => onSelect(g.node!)}><b>{g.name}</b></button>
                  : <b>{g.name}</b>}
                {" "}<span className="muted">level {g.level}{g.gem ? ` · ${g.gem}` : ""}</span>
                <button className="link-btn" onClick={() => openInConsole(`ui_gem(${JSON.stringify(g.name)}, Out).`)}>→ console</button>
                <ul>
                  {g.skills.map((s) => (
                    <li key={s.id}>
                      {s.name || s.id} {s.is.length > 0 && <span className="muted">— {s.is.join(", ")}</span>}
                      {s.keywords.length > 0 && <div className="muted">keywords: {s.keywords.join(", ")}</div>}
                      {s.stats.length > 0 && (
                        <ul className="stats">{s.stats.map((t) => <li key={t.template}>{fillTemplate(t.template, t.value)}</li>)}</ul>
                      )}
                    </li>
                  ))}
                </ul>
              </li>
            ))}
          </ul>
        </>
      )}
      <h4>Allocation <span className="muted">({report.alloc!.length} nodes)</span></h4>
      <p className="alloc-list">
        {report.alloc!.map((id) => {
          const n = tree.byId.get(id);
          return n && (n.kind === "notable" || n.kind === "keystone" || n.kind === "asc_start" || n.kind === "start") ? (
            <button key={id} className={`chip-label kind-${n.kind}`} onClick={() => onSelect(id)}>{n.name}</button>
          ) : null;
        })}
      </p>
      <GoalBlock goal={goal} openInConsole={openInConsole} />
    </section>
  );
}

function GoalBlock({ goal, openInConsole }: { goal: string; openInConsole: (t: string) => void }) {
  return (
    <>
      <h4>Equivalent query</h4>
      <pre className="goal">{goal}</pre>
      <button className="small-btn" onClick={() => openInConsole(goal)}>Open in console</button>
    </>
  );
}
