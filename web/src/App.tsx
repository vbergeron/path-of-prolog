import { useCallback, useEffect, useMemo, useState } from "react";
import { PrologClient, pl, useBusy, useGoal, useStatus } from "./prolog/client";
import { source, repoUrl } from "./config";
import { buildModel, type TreeModel } from "./model";
import { ascTerm, constraintsTerm, objectiveTerm, newQty, type BuildSpec } from "./build";
import type { AscNotable, BuildReport, NodeInfo, PathInfo, TreeData } from "./types";
import { TreeCanvas, type ClickInfo, type Highlights } from "./components/TreeCanvas";
import { BuildPanel } from "./components/BuildPanel";
import { Inspector } from "./components/Inspector";
import { Console, type ConsoleHandle } from "./components/Console";
import { LoadingScreen } from "./components/LoadingScreen";
import { Editor } from "./components/Editor";

const EMPTY = new Set<number>();

const EXAMPLE: BuildSpec = {
  cls: "Warrior",
  asc: null,
  targets: [1087, 52392, 14540],
  ascTargets: [],
  constraints: [
    { qty: newQty("str"), op: ">=", value: 40 },
    { qty: newQty("dex"), op: ">=", value: 25 },
  ],
  objective: { kind: "max", qty: newQty("str") },
};

export default function App() {
  const client = useMemo(() => new PrologClient(source), []);
  const status = useStatus(client);
  const busy = useBusy(client);
  const ready = status.state === "ready";

  const [tab, setTab] = useState<"tree" | "console">("tree");
  const [leftTab, setLeftTab] = useState<"build" | "editor">("build");
  const [generation, setGeneration] = useState(0); // incrémenté quand du code est reconsulté
  const [tree, setTree] = useState<TreeModel | null>(null);
  const [templates, setTemplates] = useState<string[]>([]);
  const [treeError, setTreeError] = useState<string | null>(null);

  useEffect(() => {
    if (!ready || tree) return;
    client.run<TreeData>("ui_tree(Out)").then((d) => setTree(buildModel(d)), (e: Error) => setTreeError(e.message));
    client.run<string[]>("ui_templates(Out)").then(setTemplates, () => {});
  }, [ready, tree, client]);

  // ---------------------------------------------------------------- build
  const [spec, setSpec] = useState<BuildSpec>({ ...EXAMPLE, targets: [], constraints: [], objective: { kind: "none", qty: newQty() } });
  const [auto, setAuto] = useState(true);
  const [manual, setManual] = useState<number[] | null>(null); // allocation éditée à la main
  const [report, setReport] = useState<BuildReport | null>(null);
  const [reportError, setReportError] = useState<string | null>(null);
  const [lastGoal, setLastGoal] = useState<{ spec: BuildSpec; alloc?: number[] } | null>(null);

  const cls = tree?.classes.find((c) => c.name === spec.cls) ?? null;
  const asc = spec.asc ? tree?.ascendancies.get(spec.asc) ?? null : null;
  const alloc = useMemo(() => (report?.planned ? report.alloc ?? [] : []), [report]);

  const runReport = useCallback(async (goal: string, s: BuildSpec, a?: number[]) => {
    setReportError(null);
    try {
      const r = await client.run<BuildReport>(goal);
      setReport(r);
      setLastGoal({ spec: s, alloc: a });
    } catch (e) {
      setReportError((e as Error).message);
    }
  }, [client]);

  const plan = useCallback((s: BuildSpec) => {
    setManual(null);
    return runReport(
      `ui_plan(${pl.str(s.cls)}, ${ascTerm(s.asc)}, ${pl.ints(s.targets)}, ${pl.ints(s.ascTargets)}, ` +
      `${constraintsTerm(s.constraints)}, ${objectiveTerm(s.objective)}, Out)`, s);
  }, [runReport]);

  const solve = useCallback((s: BuildSpec, a: number[]) => {
    setManual(a);
    return runReport(
      `ui_solve(${pl.str(s.cls)}, ${ascTerm(s.asc)}, ${pl.ints(a)}, ` +
      `${constraintsTerm(s.constraints)}, ${objectiveTerm(s.objective)}, Out)`, s, a);
  }, [runReport]);

  // recalcul automatique : plan depuis les cibles, ou re-résolution de l'allocation manuelle
  useEffect(() => {
    if (!ready || !auto) return;
    const t = setTimeout(() => {
      if (manual) void solve(spec, manual);
      else if (spec.targets.length || spec.ascTargets.length) void plan(spec);
      else { setReport(null); setLastGoal(null); }
    }, 150);
    return () => clearTimeout(t);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [spec, auto, ready, generation]);

  const updateSpec = (patch: Partial<BuildSpec>) => setSpec((s) => ({ ...s, ...patch }));

  const changeClass = (name: string) => {
    setManual(null);
    setReport(null);
    setSelected(null);
    setSpec((s) => ({ ...s, cls: name, asc: null, targets: [], ascTargets: [] }));
  };
  const changeAsc = (id: string | null) => {
    setManual(null);
    setSpec((s) => ({ ...s, asc: id, ascTargets: [] }));
  };

  const toggleTarget = (id: number) => {
    const n = tree?.byId.get(id);
    if (!n || n.kind === "start" || n.kind === "asc_start") return;
    setManual(null);
    setSpec((s) => {
      const key = n.asc ? "ascTargets" : "targets";
      const list = s[key];
      return { ...s, [key]: list.includes(id) ? list.filter((x) => x !== id) : [...list, id] };
    });
  };

  const clearAll = () => {
    setManual(null);
    setReport(null);
    setLastGoal(null);
    setSpec((s) => ({ ...s, targets: [], ascTargets: [] }));
  };

  // ---------------------------------------------------------------- sélection
  const [selected, setSelected] = useState<number | null>(null);
  const [focus, setFocus] = useState<{ id: number; n: number } | null>(null);
  const [hits, setHits] = useState<Set<number>>(EMPTY);

  const selectNode = (id: number, center = false) => {
    setSelected(id);
    const n = tree?.byId.get(id);
    if (n?.asc && tree && (!asc || asc.graph !== n.asc)) {
      // noeud d'une autre ascendance de la classe : on bascule dessus
      const a = [...tree.ascendancies.values()].find((x) => x.graph === n.asc && x.class === spec.cls);
      if (a) changeAsc(a.id);
    }
    if (center) setFocus((f) => ({ id, n: (f?.n ?? 0) + 1 }));
  };

  const nodeInfo = useGoal<NodeInfo>(client, selected != null ? `ui_node(${selected}, Out)` : null, ready);
  const pathGoal = selected != null && cls && !alloc.includes(selected)
    && !(tree?.byId.get(selected)?.asc && !asc)
    ? `ui_path(${pl.str(cls.name)}, ${ascTerm(spec.asc)}, ${pl.ints(alloc)}, ${selected}, Out)` : null;
  const pathInfo = useGoal<PathInfo>(client, pathGoal, ready);
  const ascNotables = useGoal<AscNotable[]>(client, spec.asc ? `ui_asc_notables(${pl.str(spec.asc)}, Out)` : null, ready);

  const allocatePath = (path: number[]) => {
    if (path.length) void solve(spec, [...new Set([...alloc, ...path])]);
  };
  const removeNode = (id: number) => void solve(spec, alloc.filter((x) => x !== id));

  const onPick = (id: number | null, info: ClickInfo) => {
    if (id == null) { setSelected(null); return; }
    if (info.double) { toggleTarget(id); return; }
    if (info.alt) {
      if (alloc.includes(id)) removeNode(id);
      else {
        setSelected(id);
        client.run<PathInfo>(`ui_path(${pl.str(spec.cls)}, ${ascTerm(spec.asc)}, ${pl.ints(alloc)}, ${id}, Out)`)
          .then((p) => allocatePath(p.path), (e: Error) => setReportError(e.message));
      }
      return;
    }
    selectNode(id);
  };

  // ---------------------------------------------------------------- surbrillances
  const pathSet = useMemo(() => new Set(pathInfo.value?.path ?? []), [pathInfo.value]);
  const hl: Highlights = useMemo(() => ({
    alloc: new Set(alloc.length ? alloc : cls ? [cls.start] : []),
    targets: new Set([...spec.targets, ...spec.ascTargets]),
    path: pathSet,
    hits,
    selected,
    start: cls?.start ?? null,
  }), [alloc, cls, spec.targets, spec.ascTargets, pathSet, hits, selected]);

  const ascHl: Highlights = useMemo(() => {
    let start: number | null = null;
    if (asc && tree) start = tree.asc.get(asc.graph)?.nodes.find((n) => n.kind === "asc_start")?.id ?? null;
    return { ...hl, alloc: new Set([...hl.alloc, ...(start != null ? [start] : [])]), start };
  }, [hl, asc, tree]);

  // ---------------------------------------------------------------- console
  const [consoleRef, setConsoleRef] = useState<ConsoleHandle | null>(null);
  const openInConsole = (text: string) => {
    setTab("console");
    setTimeout(() => consoleRef?.setInput(text), 0);
  };

  if (!ready || !tree) {
    return <LoadingScreen status={status} treeError={treeError} />;
  }

  const ascGraph = asc ? tree.asc.get(asc.graph) : null;

  return (
    <div className="app">
      <header className="topbar">
        <div className="brand">Path of <span>Prolog</span></div>
        <nav className="tabs">
          <button className={tab === "tree" ? "active" : ""} onClick={() => setTab("tree")}>Tree &amp; build</button>
          <button className={tab === "console" ? "active" : ""} onClick={() => setTab("console")}>Prolog console</button>
        </nav>
        <div className="source">
          {busy && <span className="spinner" title="Prolog is working…" />}
          {busy && <button className="link-btn" onClick={() => client.restart()} title="Interrupt and reload Prolog">Stop</button>}
          <a href={repoUrl(source)} target="_blank" rel="noreferrer">{source.repo}@{source.ref.slice(0, 12)}</a>
          <span className="muted"> · tree {source.tree} · {tree.byId.size} nodes · loaded in {(status.ms / 1000).toFixed(1)} s</span>
        </div>
      </header>

      <main className={`layout ${tab} left-${leftTab}`}>
        {tab === "tree" ? (
          <>
            <aside className="panel left">
              <nav className="side-tabs">
                <button className={leftTab === "build" ? "active" : ""} onClick={() => setLeftTab("build")}>Build</button>
                <button className={leftTab === "editor" ? "active" : ""} onClick={() => setLeftTab("editor")}>Prolog editor</button>
              </nav>
              <Editor client={client} files={status.files} hidden={leftTab !== "editor"} onConsulted={() => setGeneration((g) => g + 1)} />
              <div hidden={leftTab !== "build"}>
            <BuildPanel
              client={client}
              tree={tree}
              spec={spec}
              updateSpec={updateSpec}
              changeClass={changeClass}
              changeAsc={changeAsc}
              ascNotables={ascNotables.value}
              templates={templates}
              auto={auto}
              setAuto={setAuto}
              manual={manual != null}
              onPlan={() => void plan(spec)}
              onClear={clearAll}
              onExample={() => { setManual(null); setSpec(EXAMPLE); }}
              onSelect={(id) => selectNode(id, true)}
              toggleTarget={toggleTarget}
              setHits={setHits}
            />
              </div>
            </aside>
            <section className="stage">
              <TreeCanvas nodes={tree.main.nodes} links={tree.main.links} byId={tree.byId} hl={hl} focus={focus} onPick={onPick} />
              <div className="legend">
                <span><i className="dot alloc" />allocated</span>
                <span><i className="dot target" />target</span>
                <span><i className="dot path" />path to selection</span>
                <span className="muted">click: details · double-click: target · Alt/Ctrl+click: allocate / remove</span>
              </div>
              {asc && ascGraph && (
                <div className="asc-inset">
                  <div className="asc-title">{asc.name} <span className="muted">({asc.id})</span></div>
                  <TreeCanvas nodes={ascGraph.nodes} links={ascGraph.links} byId={tree.byId} hl={ascHl} labels="always" onPick={onPick} />
                </div>
              )}
            </section>
            <Inspector
              tree={tree}
              node={nodeInfo.value}
              nodeError={nodeInfo.error}
              path={pathInfo.value}
              pathError={pathInfo.error}
              alloc={alloc}
              spec={spec}
              report={report}
              reportError={reportError}
              lastGoal={lastGoal}
              toggleTarget={toggleTarget}
              allocatePath={allocatePath}
              removeNode={removeNode}
              onSelect={(id) => selectNode(id, true)}
              openInConsole={openInConsole}
            />
          </>
        ) : null}
        <Console ref={setConsoleRef} client={client} hidden={tab !== "console"} />
      </main>
    </div>
  );
}
