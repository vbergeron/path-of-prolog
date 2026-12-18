import { useCallback, useEffect, useLayoutEffect, useRef, useState } from "react";
import type { Kind, RawLink, TreeNode } from "../types";

export interface Highlights {
  alloc: Set<number>;
  targets: Set<number>;
  path: Set<number>;
  hits: Set<number>;
  selected: number | null;
  start: number | null;
}

export interface ClickInfo { double: boolean; shift: boolean; alt: boolean }

interface Props {
  nodes: TreeNode[];
  links: RawLink[];
  byId: Map<number, TreeNode>;
  hl: Highlights;
  /** demande de centrage : change `n` pour recentrer sur le même noeud */
  focus?: { id: number; n: number } | null;
  labels?: "auto" | "always";
  onPick: (id: number | null, info: ClickInfo) => void;
  className?: string;
}

const WORLD_R: Record<Kind, number> = {
  start: 70, asc_start: 50, keystone: 52, notable: 38, jewel: 34,
  mastery: 30, small: 20, attribute: 20,
};
const MIN_PX: Record<Kind, number> = {
  start: 6, asc_start: 5, keystone: 4.5, notable: 3.2, jewel: 3,
  mastery: 1.6, small: 1.6, attribute: 1.6,
};
const FILL: Record<Kind, string> = {
  start: "#b7a77a", asc_start: "#b7a77a", keystone: "#a8603f", notable: "#8c7d5c",
  jewel: "#3f8f87", mastery: "#34323e", small: "#5c606b", attribute: "#5f6f8c",
};

const C = {
  bg: "#0d0e12",
  link: "rgba(120, 125, 140, 0.35)",
  linkAlloc: "#f0c060",
  linkPath: "#5ad1ff",
  alloc: "#ffd36b",
  path: "#5ad1ff",
  target: "#ff8a3d",
  hit: "#e05ad8",
  selected: "#ffffff",
  label: "rgba(230, 225, 210, 0.9)",
};

interface View { scale: number; ox: number; oy: number }

export function TreeCanvas({ nodes, links, byId, hl, focus, labels = "auto", onPick, className }: Props) {
  const wrap = useRef<HTMLDivElement>(null);
  const canvas = useRef<HTMLCanvasElement>(null);
  const view = useRef<View>({ scale: 0.02, ox: 0, oy: 0 });
  const size = useRef({ w: 0, h: 0 });
  const frame = useRef(0);
  const [hover, setHover] = useState<{ id: number; x: number; y: number } | null>(null);
  const hoverId = useRef<number | null>(null);
  const fitted = useRef<TreeNode[] | null>(null);
  const radiusRef = useRef((n: TreeNode) => Math.max(WORLD_R[n.kind] * view.current.scale, MIN_PX[n.kind]));

  const draw = useCallback(() => {
    frame.current = 0;
    const cv = canvas.current;
    if (!cv) return;
    const ctx = cv.getContext("2d")!;
    const dpr = window.devicePixelRatio || 1;
    const { w, h } = size.current;
    const { scale, ox, oy } = view.current;
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    ctx.fillStyle = C.bg;
    ctx.fillRect(0, 0, w, h);
    const sx = (x: number) => x * scale + ox;
    const sy = (y: number) => y * scale + oy;
    const margin = 80;
    const visible = (n: TreeNode) => {
      const x = sx(n.x), y = sy(n.y);
      return x > -margin && x < w + margin && y > -margin && y < h + margin;
    };

    // --- liens, par couche
    const layers: { style: string; width: number; test: (a: number, b: number) => boolean }[] = [
      { style: C.link, width: 1, test: () => true },
      { style: C.linkPath, width: 2.5, test: (a, b) => (hl.path.has(a) || hl.path.has(b)) && (hl.path.has(a) || hl.alloc.has(a)) && (hl.path.has(b) || hl.alloc.has(b)) },
      { style: C.linkAlloc, width: 3, test: (a, b) => hl.alloc.has(a) && hl.alloc.has(b) },
    ];
    for (const layer of layers) {
      ctx.beginPath();
      let any = false;
      for (const l of links) {
        const a = byId.get(l[0]), b = byId.get(l[1]);
        if (!a || !b || !layer.test(l[0], l[1])) continue;
        if (!visible(a) && !visible(b)) continue;
        any = true;
        if (l.length === 4) {
          const cx = l[2], cy = l[3];
          const r = Math.hypot(a.x - cx, a.y - cy) * scale;
          const t1 = Math.atan2(a.y - cy, a.x - cx);
          let d = Math.atan2(b.y - cy, b.x - cx) - t1;
          while (d > Math.PI) d -= 2 * Math.PI;
          while (d < -Math.PI) d += 2 * Math.PI;
          ctx.moveTo(sx(a.x), sy(a.y));
          ctx.arc(sx(cx), sy(cy), r, t1, t1 + d, d < 0);
        } else {
          ctx.moveTo(sx(a.x), sy(a.y));
          ctx.lineTo(sx(b.x), sy(b.y));
        }
      }
      if (!any) continue;
      ctx.strokeStyle = layer.style;
      ctx.lineWidth = layer.width;
      ctx.stroke();
    }

    // --- noeuds
    // petits écrans : noeuds plus petits au zoom minimal
    const k = Math.min(Math.max(Math.min(w, h) / 800, 0.45), 1);
    const radius = (n: TreeNode) => Math.max(WORLD_R[n.kind] * scale, MIN_PX[n.kind] * k);
    radiusRef.current = radius;
    const showLabels = labels === "always" || scale > 0.09;
    ctx.textAlign = "center";
    ctx.textBaseline = "top";
    ctx.font = "11px system-ui, sans-serif";
    const labelsToDraw: { t: string; x: number; y: number; prio: number }[] = [];
    for (const n of nodes) {
      if (!visible(n)) continue;
      const x = sx(n.x), y = sy(n.y);
      const r = radius(n);
      const inAlloc = hl.alloc.has(n.id), inPath = hl.path.has(n.id);
      ctx.beginPath();
      if (n.kind === "keystone" || n.kind === "jewel") {
        ctx.moveTo(x, y - r); ctx.lineTo(x + r, y); ctx.lineTo(x, y + r); ctx.lineTo(x - r, y); ctx.closePath();
      } else {
        ctx.arc(x, y, r, 0, 2 * Math.PI);
      }
      ctx.fillStyle = inAlloc ? C.alloc : inPath ? C.path : FILL[n.kind];
      ctx.globalAlpha = n.kind === "mastery" && !inAlloc ? 0.6 : 1;
      ctx.fill();
      ctx.globalAlpha = 1;
      const ring = (color: string, extra: number, width = 2) => {
        ctx.beginPath();
        ctx.arc(x, y, r + extra, 0, 2 * Math.PI);
        ctx.strokeStyle = color;
        ctx.lineWidth = width;
        ctx.stroke();
      };
      if (inAlloc && r > 2.5) ring("rgba(255, 211, 107, 0.35)", 3, 3);
      if (n.id === hl.start) ring(C.alloc, 3, 1.5);
      if (hl.hits.has(n.id)) ring(C.hit, 4, 2);
      if (hl.targets.has(n.id)) ring(C.target, 3, 2.5);
      if (n.id === hl.selected) ring(C.selected, 6, 2);
      if (n.id === hoverId.current) ring("rgba(255,255,255,0.5)", 4, 1);
      if (showLabels && n.name && (n.kind === "notable" || n.kind === "keystone" || n.kind === "start"
          || (labels === "always" && n.kind === "asc_start")))
        labelsToDraw.push({
          t: n.name, x, y: y + r + 3,
          prio: (n.id === hl.selected ? 100 : 0) + (hl.targets.has(n.id) ? 50 : 0) + (inAlloc ? 20 : 0)
            + (n.kind === "keystone" || n.kind === "start" || n.kind === "asc_start" ? 10 : 0),
        });
    }
    // étiquettes sans chevauchement, les plus importantes d'abord
    labelsToDraw.sort((a, b) => b.prio - a.prio);
    const placed: [number, number, number, number][] = [];
    for (const { t, x, y } of labelsToDraw) {
      const w2 = ctx.measureText(t).width / 2 + 2;
      const box: [number, number, number, number] = [x - w2, y, x + w2, y + 13];
      if (placed.some((b) => box[0] < b[2] && box[2] > b[0] && box[1] < b[3] && box[3] > b[1])) continue;
      placed.push(box);
      ctx.lineWidth = 3;
      ctx.strokeStyle = C.bg;
      ctx.strokeText(t, x, y);
      ctx.fillStyle = C.label;
      ctx.fillText(t, x, y);
    }
  }, [nodes, links, byId, hl, labels]);

  const redraw = useCallback(() => {
    if (!frame.current) frame.current = requestAnimationFrame(draw);
  }, [draw]);

  const fit = useCallback(() => {
    if (!nodes.length) return;
    const { w, h } = size.current;
    if (!w || !h) return;
    let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity;
    for (const n of nodes) { x0 = Math.min(x0, n.x); y0 = Math.min(y0, n.y); x1 = Math.max(x1, n.x); y1 = Math.max(y1, n.y); }
    const pad = 40;
    const scale = Math.min((w - 2 * pad) / Math.max(x1 - x0, 1), (h - 2 * pad) / Math.max(y1 - y0, 1));
    view.current = { scale, ox: w / 2 - ((x0 + x1) / 2) * scale, oy: h / 2 - ((y0 + y1) / 2) * scale };
    fitted.current = nodes;
    redraw();
  }, [nodes, redraw]);

  // taille du canvas
  useLayoutEffect(() => {
    const el = wrap.current, cv = canvas.current;
    if (!el || !cv) return;
    const ro = new ResizeObserver(() => {
      const r = el.getBoundingClientRect();
      const dpr = window.devicePixelRatio || 1;
      const first = !size.current.w;
      size.current = { w: r.width, h: r.height };
      cv.width = Math.round(r.width * dpr);
      cv.height = Math.round(r.height * dpr);
      cv.style.width = `${r.width}px`;
      cv.style.height = `${r.height}px`;
      if (first || fitted.current !== nodes) fit(); else redraw();
    });
    ro.observe(el);
    return () => ro.disconnect();
  }, [fit, redraw, nodes]);

  useEffect(() => { if (fitted.current !== nodes) fit(); }, [nodes, fit]);
  useEffect(() => { redraw(); }, [redraw]);

  // centrage demandé
  useEffect(() => {
    if (!focus) return;
    const n = byId.get(focus.id);
    if (!n) return;
    const { w, h } = size.current;
    const scale = Math.max(view.current.scale, 0.12);
    view.current = { scale, ox: w / 2 - n.x * scale, oy: h / 2 - n.y * scale };
    redraw();
  }, [focus, byId, redraw]);

  // --- interaction
  const pick = useCallback((px: number, py: number): TreeNode | null => {
    const { scale, ox, oy } = view.current;
    let best: TreeNode | null = null, bestD = Infinity;
    for (const n of nodes) {
      const x = n.x * scale + ox, y = n.y * scale + oy;
      const d = Math.hypot(x - px, y - py);
      const r = radiusRef.current(n) + 5;
      if (d < r && d < bestD) { best = n; bestD = d; }
    }
    return best;
  }, [nodes]);

  const drag = useRef<{ x: number; y: number; ox: number; oy: number; moved: boolean } | null>(null);
  const pointers = useRef(new Map<number, { x: number; y: number }>());
  const pinch = useRef<{ d: number; scale: number } | null>(null);

  const local = (e: { clientX: number; clientY: number }) => {
    const r = canvas.current!.getBoundingClientRect();
    return { x: e.clientX - r.left, y: e.clientY - r.top };
  };

  const zoomAt = (px: number, py: number, scale: number) => {
    const v = view.current;
    const s = Math.min(Math.max(scale, 0.004), 1.5);
    view.current = { scale: s, ox: px - ((px - v.ox) / v.scale) * s, oy: py - ((py - v.oy) / v.scale) * s };
    redraw();
  };

  useEffect(() => {
    const cv = canvas.current;
    if (!cv) return;
    const onWheel = (e: WheelEvent) => {
      e.preventDefault();
      const p = local(e);
      zoomAt(p.x, p.y, view.current.scale * Math.exp(-e.deltaY * (e.deltaMode ? 0.05 : 0.0015)));
    };
    cv.addEventListener("wheel", onWheel, { passive: false });
    return () => cv.removeEventListener("wheel", onWheel);
  });

  const onPointerDown = (e: React.PointerEvent) => {
    canvas.current!.setPointerCapture(e.pointerId);
    const p = local(e);
    pointers.current.set(e.pointerId, p);
    if (pointers.current.size === 2) {
      const [a, b] = [...pointers.current.values()];
      pinch.current = { d: Math.hypot(a.x - b.x, a.y - b.y), scale: view.current.scale };
      drag.current = null;
      return;
    }
    drag.current = { x: p.x, y: p.y, ox: view.current.ox, oy: view.current.oy, moved: false };
  };

  const onPointerMove = (e: React.PointerEvent) => {
    const p = local(e);
    if (pointers.current.has(e.pointerId)) pointers.current.set(e.pointerId, p);
    if (pinch.current && pointers.current.size === 2) {
      const [a, b] = [...pointers.current.values()];
      zoomAt((a.x + b.x) / 2, (a.y + b.y) / 2, pinch.current.scale * Math.hypot(a.x - b.x, a.y - b.y) / pinch.current.d);
      return;
    }
    const d = drag.current;
    if (d) {
      if (Math.hypot(p.x - d.x, p.y - d.y) > 4) d.moved = true;
      if (d.moved) {
        view.current = { ...view.current, ox: d.ox + p.x - d.x, oy: d.oy + p.y - d.y };
        redraw();
        return;
      }
    }
    const n = pick(p.x, p.y);
    if ((n?.id ?? null) !== hoverId.current) {
      hoverId.current = n?.id ?? null;
      redraw();
    }
    setHover(n ? { id: n.id, x: p.x, y: p.y } : null);
  };

  const onPointerUp = (e: React.PointerEvent) => {
    pointers.current.delete(e.pointerId);
    if (pointers.current.size < 2) pinch.current = null;
    const d = drag.current;
    drag.current = null;
    if (!d || d.moved) return;
    const p = local(e);
    const n = pick(p.x, p.y);
    onPick(n?.id ?? null, { double: false, shift: e.shiftKey, alt: e.altKey || e.ctrlKey || e.metaKey });
  };

  const onDoubleClick = (e: React.MouseEvent) => {
    const p = local(e);
    const n = pick(p.x, p.y);
    if (n) onPick(n.id, { double: true, shift: e.shiftKey, alt: e.altKey });
  };

  const hovered = hover ? byId.get(hover.id) : null;

  return (
    <div ref={wrap} className={`tree-canvas ${className ?? ""}`}>
      <canvas
        ref={canvas}
        onPointerDown={onPointerDown}
        onPointerMove={onPointerMove}
        onPointerUp={onPointerUp}
        onPointerCancel={onPointerUp}
        onPointerLeave={() => { hoverId.current = null; setHover(null); redraw(); }}
        onDoubleClick={onDoubleClick}
      />
      {hovered && (
        <div className="tree-tooltip" style={{ left: hover!.x + 14, top: hover!.y + 14 }}>
          <b>{hovered.name || "(unnamed)"}</b> <span className={`kind kind-${hovered.kind}`}>{hovered.kind}</span>
          <span className="muted"> #{hovered.id}</span>
        </div>
      )}
      <button className="fit-btn" title="Fit" onClick={fit}>⤢</button>
    </div>
  );
}
