/*  Où trouver la base Prolog.
    Les fichiers .pl sont téléchargés à l'exécution depuis raw.githubusercontent.com.
    Surcharges possibles : variables VITE_* au build, ou paramètres d'URL
    ?repo=owner/name&ref=branche-ou-sha&tree=1.0.0  */

const params = new URLSearchParams(window.location.search);

export interface SourceConfig {
  repo: string;
  ref: string;
  tree: string;
}

export const source: SourceConfig = {
  repo: params.get("repo") ?? import.meta.env.VITE_PROLOG_REPO ?? "vbergeron/path-of-prolog",
  ref: params.get("ref") ?? import.meta.env.VITE_PROLOG_REF ?? "main",
  tree: params.get("tree") ?? import.meta.env.VITE_TREE_TAG ?? "1.0.0",
};

export function rawUrl(cfg: SourceConfig, path: string): string {
  return `https://raw.githubusercontent.com/${cfg.repo}/${cfg.ref}/${path}`;
}

export function repoUrl(cfg: SourceConfig, path = ""): string {
  return `https://github.com/${cfg.repo}/blob/${cfg.ref}/${path}`;
}
