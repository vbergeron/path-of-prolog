import type { Status } from "../prolog/client";
import { source, repoUrl } from "../config";

export function LoadingScreen({ status, treeError }: { status: Status; treeError: string | null }) {
  const failed = status.state === "failed" || treeError;
  const p = status.state === "loading" ? status.progress : null;
  const pct = p && p.total ? Math.round((p.done / p.total) * 100) : 0;
  return (
    <div className="loading">
      <div className="loading-card">
        <div className="brand big">Path of <span>Prolog</span></div>
        <p className="muted">
          SWI-Prolog model of the Path of Exile 2 passive tree, running in your browser (WebAssembly).
        </p>
        {failed ? (
          <>
            <p className="error">{status.state === "failed" ? status.error : treeError}</p>
            <p className="muted">
              Source: <a href={repoUrl(source)}>{source.repo}@{source.ref}</a>, tree {source.tree}.
              Use the <code>?ref=</code>, <code>?repo=</code> and <code>?tree=</code> URL parameters to pick another one.
            </p>
            <button className="primary" onClick={() => window.location.reload()}>Retry</button>
          </>
        ) : (
          <>
            <div className="progress"><div style={{ width: `${status.state === "ready" ? 100 : pct}%` }} /></div>
            <p>{status.state === "loading" ? status.phase : "Reading the tree"}</p>
            {p && p.file && (
              <p className="muted mono">{p.file} · {p.done}/{p.total} files · {(p.bytes / 1024 / 1024).toFixed(1)} MB</p>
            )}
            <p className="muted mono">raw.githubusercontent.com/{source.repo}/{source.ref}</p>
          </>
        )}
      </div>
    </div>
  );
}
