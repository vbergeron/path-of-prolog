export type Kind =
  | "start" | "asc_start" | "small" | "notable" | "keystone"
  | "jewel" | "mastery" | "attribute";

/** [id, kind, name, x, y, ascendancy|null] */
export type RawNode = [number, Kind, string, number, number, string | null];
/** [a, b] (straight) or [a, b, cx, cy] (arc around the group centre) */
export type RawLink = [number, number] | [number, number, number, number];

export interface ClassInfo {
  name: string;
  start: number;
  base: [number, number, number];
  ascendancies: string[];
}

export interface AscInfo {
  id: string;
  class: string;
  name: string;
  graph: string;
}

export interface TreeData {
  nodes: RawNode[];
  links: RawLink[];
  classes: ClassInfo[];
  ascendancies: AscInfo[];
}

export interface TreeNode {
  id: number;
  kind: Kind;
  name: string;
  x: number;
  y: number;
  asc: string | null;
}

export interface SlotOption {
  option: string;
  label: string;
  stats: string[];
  requires: string | null;
}

export interface NodeInfo {
  id: number;
  kind: Kind;
  name: string;
  ascendancy: string | null;
  stats: string[];
  flags: string[];
  skills: string[];
  flavour: string | null;
  options: SlotOption[];
  mechanics: string[];
  requires: number[];
  overrides: { when: string; stats: string[] }[];
}

export interface SearchHit {
  id: number;
  kind: Kind;
  name: string;
  ascendancy: string | null;
  match: string | null;
}

export interface PathInfo {
  path: number[];
  points: number;
}

export interface BuildReport {
  planned: boolean;
  solved?: boolean;
  alloc?: number[];
  choices?: { node: number; name: string; option: string; label: string }[];
  errors?: string[];
  main_points?: number;
  asc_points?: number;
  extra_points?: number;
  attributes?: { str: number | null; dex: number | null; int: number | null };
  effects?: string[];
  summary?: { value: number; template: string }[];
  skills?: BuildSkill[];
}

export interface BuildSkill {
  name: string;
  gem: string | null;
  level: number;
  node: number | null;
  skills: { id: string; name: string; is: string[]; keywords: string[];
            stats: { value: number; template: string }[] }[];
}

export interface AscNotable {
  id: number;
  name: string;
  points: number;
}

export interface QueryResult {
  ok: boolean;
  error?: string;
  output: string;
  more?: boolean;
  solutions?: { name: string; value: string }[][];
}

export interface LoadProgress {
  file: string;
  done: number;
  total: number;
  bytes: number;
  /** total expected bytes (an estimate until the file list is known) */
  totalBytes: number;
}

/** Messages worker -> page */
export type WorkerOut =
  | { type: "progress"; progress: LoadProgress; phase: string }
  | { type: "ready"; ms: number; files: string[] }
  | { type: "failed"; error: string }
  | { type: "result"; id: number; json: string }
  | { type: "error"; id: number; error: string };

/** Messages page -> worker */
export type WorkerIn =
  | { type: "init"; base: string; tree: string; glue: string }
  | { type: "run"; id: number; goal: string }
  | { type: "query"; id: number; text: string; max: number }
  | { type: "read"; id: number; path: string }
  | { type: "consult"; id: number; path: string; text: string };

export interface ConsultResult {
  ok: boolean;
  messages: { kind: "error" | "warning"; text: string }[];
}
