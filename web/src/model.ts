import type { AscInfo, ClassInfo, RawLink, TreeData, TreeNode } from "./types";

export interface Graph { nodes: TreeNode[]; links: RawLink[] }

export interface TreeModel {
  byId: Map<number, TreeNode>;
  main: Graph;
  /** sous-graphes d'ascendance, par graphe (ex. Witch3 pour Lich et Abyssal Lich) */
  asc: Map<string, Graph>;
  classes: ClassInfo[];
  ascendancies: Map<string, AscInfo>;
}

export function buildModel(d: TreeData): TreeModel {
  const byId = new Map<number, TreeNode>();
  const main: Graph = { nodes: [], links: [] };
  const asc = new Map<string, Graph>();
  const graphOf = (a: string) => {
    let g = asc.get(a);
    if (!g) asc.set(a, (g = { nodes: [], links: [] }));
    return g;
  };
  for (const [id, kind, name, x, y, a] of d.nodes) {
    const n: TreeNode = { id, kind, name, x, y, asc: a };
    byId.set(id, n);
    (a ? graphOf(a) : main).nodes.push(n);
  }
  for (const l of d.links) {
    const a = byId.get(l[0]);
    if (!a) continue;
    (a.asc ? graphOf(a.asc) : main).links.push(l);
  }
  // les noeuds les plus importants dessinés en dernier
  const order: Record<string, number> = { mastery: 0, small: 1, attribute: 1, jewel: 2, notable: 3, keystone: 4, asc_start: 5, start: 5 };
  const sort = (g: Graph) => g.nodes.sort((p, q) => order[p.kind] - order[q.kind]);
  sort(main);
  asc.forEach(sort);
  return {
    byId, main, asc,
    classes: [...d.classes].sort((p, q) => p.name.localeCompare(q.name)),
    ascendancies: new Map(d.ascendancies.map((a) => [a.id, a])),
  };
}
