import { pl } from "./prolog/client";

export type QtyKind = "str" | "dex" | "int" | "stat" | "count";
export interface Qty { kind: QtyKind; template: string; option: string }
export interface Constraint { qty: Qty; op: ">=" | "=<"; value: number }
export interface Objective { kind: "none" | "max" | "min"; qty: Qty }

export const ATTR_OPTIONS = ["strength", "dexterity", "intelligence", "damage", "defences", "cost_efficiency"];

export const QTY_LABELS: Record<QtyKind, string> = {
  str: "Strength (str)",
  dex: "Dexterity (dex)",
  int: "Intelligence (int)",
  stat: "Stat…",
  count: "Attribute count…",
};

export const newQty = (kind: QtyKind = "str"): Qty => ({ kind, template: "#% increased Damage", option: "strength" });

export function qtyTerm(q: Qty): string {
  switch (q.kind) {
    case "stat": return `stat(${pl.str(q.template)})`;
    case "count": return `count(${q.option})`;
    default: return q.kind;
  }
}

export function constraintsTerm(cs: Constraint[]): string {
  return pl.list(cs.map((c) => `${qtyTerm(c.qty)} ${c.op} ${pl.num(c.value)}`));
}

export function objectiveTerm(o: Objective): string {
  return o.kind === "none" ? "none" : `${o.kind}(${qtyTerm(o.qty)})`;
}

export const ascTerm = (asc: string | null) => (asc ? pl.str(asc) : "none");

export interface BuildSpec {
  cls: string;
  asc: string | null;
  targets: number[];
  ascTargets: number[];
  constraints: Constraint[];
  objective: Objective;
}

/** Equivalent goal using the model's predicates (shown, can be copied into the console). */
export function modelGoal(s: BuildSpec, alloc?: number[]): string {
  const head = alloc
    ? `B0 = build(${pl.str(s.cls)}, ${ascTerm(s.asc)}, ${pl.ints(alloc)}, [])`
    : `plan_build(${pl.str(s.cls)}, [asc(${ascTerm(s.asc)}), asc_targets(${pl.ints(s.ascTargets)}),\n             targets(${pl.ints(s.targets)})], B0)`;
  return [
    `${head},`,
    `solve_choices(B0, ${constraintsTerm(s.constraints)}, ${objectiveTerm(s.objective)}, B),`,
    `build_points(B, Points, PointsAsc),`,
    `build_attributes(B, [Str, Dex, Int]),`,
    `build_errors(B, Errors).`,
  ].join("\n");
}

const ERRORS: [RegExp, string][] = [
  [/^unknown_class/, "Unknown class"],
  [/^main_tree_invalid$/, "Invalid main tree: allocation not connected to the start, or a locked node"],
  [/^ascendancy_without_choice$/, "Ascendancy nodes allocated without a chosen ascendancy"],
  [/^wrong_ascendancy/, "Ascendancy of another class"],
  [/^ascendancy_invalid$/, "Invalid ascendancy (not connected to its entry)"],
  [/^missing_choice\((\d+)\)$/, "Missing choice for node $1"],
  [/^invalid_choice\((\d+)-(.*)\)$/, "Invalid choice for node $1: $2"],
];

export function explainError(e: string): string {
  for (const [re, txt] of ERRORS) if (re.test(e)) return e.replace(re, txt);
  return e;
}

export function fillTemplate(t: string, v: number): string {
  const s = Number.isInteger(v) ? String(v) : String(Math.round(v * 100) / 100);
  return t.includes("#") ? t.replace("#", s) : `${s} × ${t}`;
}
