# poe2-passive-tree-prolog

A SWI-Prolog model of the Path of Exile 2 passive tree, built from Grinding Gear Games' official export ([grindinggear/poe2-skilltree-export](https://github.com/grindinggear/poe2-skilltree-export)), with the skill, spirit and support gems from the RePoE export of the game data ([repoe-fork/poe2](https://github.com/repoe-fork/poe2)).

## Getting started

```sh
swipl import_tree.pl 1.0.0              # (optional) regenerates the tree facts of facts/1.0.0/
swipl import_gems.pl 1.0.0              # (optional) regenerates gems.pl and keywords.pl
swipl -g run_tests -t halt tests.pl     # tests (plunit)
swipl demo.pl                           # demo
```

The facts for version 1.0.0 are committed in `facts/1.0.0/`, so the tests and the demo work offline. `import_tree.pl` and `import_gems.pl` regenerate them or import another version; they are the only steps that read the JSON. `import_gems.pl TAG REF` takes a branch or commit of `repoe-fork/poe2` (default `master`; the committed facts come from game version 1.0.0.5.3, see `gems_info/2`), `import_gems.pl TAG - DIR` a local copy of its `data/`. It honours `HTTPS_PROXY` and `SSL_CERT_FILE` when they are set. The model only loads the fact files.

## Files

| File | Role |
|---|---|
| `import_tree.pl` | tree JSON → `facts/<tag>/{graph,content,rules,classes,layout}.pl` |
| `import_gems.pl` | RePoE JSON → `facts/<tag>/{gems,keywords}.pl` |
| `import_common.pl` | shared by the importers: download, writing, markup and stat-line parsing |
| `tree.pl` | fact loading (`load_tree/1`), subsets (`restrict_to/2`) |
| `conditions.pl` | condition language `holds/2`, shared by structure and content |
| `passives.pl` | **structure**: graph, access (`gate/2`), context (`ctx/3`), paths, greedy plan |
| `mechanics.pl` | **content**: replaced effects (`alternative/3`), mechanics as effects (`mechanic/2`), choice slots |
| `build.pl` | `build/4`: effective references, points, validity, stats, `plan_build/3` (a shortcut over the toolkit) |
| `solver.pl` | CLP(FD) slot choices: `solve_choices/4` |
| `skills.pl` | gems, skills, unified tags, supports, `build_skills/2` |
| `alloc.pl` | **toolkit 1**: allocations, distances, editing (`connect`, `prune`, `reroute`), evaluation that never fails |
| `find.pl` | **toolkit 2**: `find_nodes/2` (filters as data), `node_info/3`, `requires/3`, `dependents/3` |
| `skillfacts.pl` | **toolkit 3**: `skill_facts/2`, `support_fit/4`, loadout, relevance of stat lines |
| `model.pl` | loads the whole model |
| `web/` | web interface (swipl-wasm), published on GitHub Pages |
| `mcp/server.pl` | MCP server: downloads a release and answers Prolog queries for an agent |

## Web interface

`web/` contains an interface (TypeScript, Vite, React) that runs the model in the browser with [swipl-wasm](https://github.com/SWI-Prolog/npm-swipl-wasm). The `.pl` files are not bundled: on startup, a Web Worker downloads `model.pl`, the files it consults and `facts/<tag>/*.pl` from `raw.githubusercontent.com`, then calls `load_tree/1`.

- **Tree & build**: interactive tree (zoom, pan), search by name or by stat, targets, constraints and CLP(FD) objective. The plan (`plan_build/3`) and the choices (`solve_choices/4`) are recomputed on every change. Alt/Ctrl+click allocates or removes a node by hand. The equivalent Prolog query is shown.
- **Prolog editor** (tab in the left panel): a `scratch.pl` draft kept in the browser, and the model files, editable and reconsultable on the fly (errors and warnings shown). Consulted predicates can be used in the console and by the planner.
- **Prolog console**: free queries over the whole database.

```sh
cd web
npm install
npm run dev        # http://localhost:5173
npm run build      # web/dist
```

Database source: `VITE_PROLOG_REPO`, `VITE_PROLOG_REF` and `VITE_TREE_TAG` at build time (defaults: `vbergeron/path-of-prolog`, `main`, `1.0.0`), or the URL parameters `?repo=`, `?ref=` and `?tree=`.
`web/src/prolog/ui.pl` is the only Prolog code specific to the interface: it turns results into JSON.

The `.github/workflows/pages.yml` workflow publishes the site to GitHub Pages on every push to `main`. The deployed site reads the database at the very commit it was built from. *Settings → Pages → Source* must first be set to **GitHub Actions**.

## MCP server (agents)

`mcp/server.pl` is a [Model Context Protocol](https://modelcontextprotocol.io) server (JSON-RPC 2.0 over stdio, SWI-Prolog only). It downloads a release of this repository, keeps it in a cache, loads the model and the facts, and lets an agent query the database. It is a single file, so it can be loaded straight from GitHub; the only prerequisites are `swipl` (≥ 9) and `tar`.

```sh
claude mcp add path-of-prolog -- swipl -q \
  -g "use_module(library(http/http_load)),consult('https://raw.githubusercontent.com/vbergeron/path-of-prolog/main/mcp/server.pl')" \
  -g mcp_main
```

or, for any MCP client (`.mcp.json`, `claude_desktop_config.json`…):

```json
{
  "mcpServers": {
    "path-of-prolog": {
      "command": "swipl",
      "args": ["-q",
               "-g", "use_module(library(http/http_load)),consult('https://raw.githubusercontent.com/vbergeron/path-of-prolog/main/mcp/server.pl')",
               "-g", "mcp_main",
               "--", "--release=latest"]
    }
  }
}
```

From a checkout: `swipl mcp/server.pl --dir=.` (uses the local files, downloads nothing).

| Tool | Role |
|---|---|
| `load_release` | downloads (or reuses from the cache) a release — `latest`, a tag, or a branch — and loads it; replaces what was loaded |
| `list_releases` | the releases published on GitHub, and what is loaded |
| `query` | runs a Prolog goal in the sandbox, returns up to `max_solutions` bindings (default 20, at most 1000) and what it printed with `format/2`, within `timeout` seconds (default 30, at most 120) |
| `list_files`, `read_file` | the files of the loaded release (README, model sources, facts) |

`query` loads the default release on its first call. Options, after `--` (or environment variables): `--release=` (`POP_RELEASE`, default `latest`), `--tree=` (`POP_TREE`, default: the newest `facts/` version), `--repo=` (`POP_REPO`), `--cache=` (`POP_CACHE`, default `~/.cache/path-of-prolog`), `--dir=` (`POP_DIR`, a local checkout). A release is the asset `path-of-prolog-<tag>.tar.gz`, or else the source archive of the tag; while no release is published, `latest` falls back to the default branch (downloaded again on every load). Downloads honour `HTTPS_PROXY` and `SSL_CERT_FILE`; `GITHUB_TOKEN`, when set, is sent to `api.github.com` only.

The `.github/workflows/release.yml` workflow runs the tests and publishes a release with its asset when a `v*` tag is pushed (`git tag v1.0.0 && git push origin v1.0.0`).

### Security

Queries are treated as untrusted, always:

- a query must pass [`library(sandbox)`](https://www.swi-prolog.org/pldoc/man?section=sandbox) (`safe_goal/1`): no files, processes, network, flags, threads, global variables, `listing/1` or `write/1` (`format/2` is allowed and captured);
- module-qualified goals (`M:G`) are refused: the sandbox would let `M:assertz(...)` reach any module;
- the facts are compiled to static code once loaded, so the database cannot be changed; what a query asserts lives in its own module, emptied after the query;
- each query runs in its own thread with a 256 MB stack limit (which also bounds `findall/3`), and is aborted when its time is up — an abort cannot be swallowed by `catch/3`, unlike a time-limit exception;
- release and tree names are checked before they are used in URLs and cache paths.

What remains: a query can use one CPU for up to 120 s and a few hundred MB of memory. Behind a public endpoint, also limit requests per client and run the server in a container (non-root, read-only file system, no outbound network once the release is cached).

## Toolkit

Granular, pure operations to build and judge a build step by step. They work on an **allocation**: a list of node Ids, main tree and ascendancy together. The context is `ctx(Class, Asc, _)` (or a class name). Each call takes milliseconds, so it fits in a `findall/3`, which matters because a sandboxed query cannot define helper predicates. An evaluation never fails silently: a slot without a choice is `unresolved(Id)` and is reported, not a failure.

**Finding** (`find.pl`)

| Predicate | Role |
|---|---|
| `find_nodes(Filters, Ids)` | filters as data: `kind(K)`, `name(T)`, `stat(T)`, `tag(Keyword)`, `tree(main\|asc\|asc(A))`, `mechanic(M)`, `allocatable`, `ctx(Ctx)`, `within(Ctx, Alloc, MaxPts)` (result sorted by distance), `not(F)`, `any(Fs)` |
| `node_info(Ctx, Id, Info)` | name, kind, tree, cost, effect in the context, stats, tags, options, gates, mechanics, alternatives, neighbours |
| `requires(Ctx, Id, Ids)` | nodes on every path from the tree's root to `Id` |
| `dependents(Ctx, Id, Ids)` | nodes that can only be reached through `Id` |

`tag("Shield")` finds equipped-shield lines, where `stat("Shield")` also finds Energy Shield.

**Allocations** (`alloc.pl`)

| Predicate | Role |
|---|---|
| `alloc_new(Ctx, Alloc)` | class start (+ ascendancy start) |
| `distance(Ctx, Alloc, To, Pts, Added[, Opts])` | cheapest connection (fails if unreachable); `Opts`: `avoid(Ids)` |
| `distances(Ctx, Alloc, Targets, Pairs[, Opts])` | one BFS for all targets: `Id-Pts`, `Id-unreachable` last |
| `distance_matrix(Ctx, Ids, Triples)`, `reachable_within(Ctx, Alloc, Max, Pairs)` | distances between nodes, nodes at =< Max points |
| `connect(Ctx, Alloc, To, Alloc1, Added[, Opts])` | add one connection |
| `connect_all(Ctx, Alloc, Targets, Alloc1, Unreached[, Opts])` | greedy connection (what `plan_build/3` does) |
| `prune(Ctx, Alloc, Keep, Alloc1)` | drop cut-off nodes and leaves not in `Keep` |
| `disconnect(Ctx, Alloc, Id, Keep, Alloc1, Removed)` | remove a node and what only served it |
| `alloc_dependents(Ctx, Alloc, Id, Ids)` | allocated nodes cut off if `Id` goes |
| `marginal(Ctx, Alloc, Keep, Id, Saved[, Opts])`, `marginals/4,5` | points saved by dropping `Id`, cut-off kept nodes reconnected (can be negative) |
| `reroute(Ctx, Alloc, Keep, Alloc1[, Opts])` | local search after the greedy plan (Steiner moves: key paths and junctions, best improvement), never more expensive |
| `alloc_cost(Alloc, Main, Asc)` | points spent |
| `alloc_build(Ctx, Alloc, Choices, Build)` | bridge to `build/4`, `solve_choices/4`… |
| `alloc_issues(Ctx, Alloc, Choices, [budget(Main, Asc)], Issues)` | `build_errors/2`, grouped `missing_choices(Ids)`, `over_budget/3` |
| `alloc_stats(Ctx, Alloc, Choices, Lines, Unresolved)` | `build_summary/2` and the slots left to choose |
| `derived_stats(Ctx, Alloc, Choices, Derived)` | inherent bonuses of the attributes (+2 Life per Strength…) |

`solve_choices/4` also takes `fix(Id, Option)`, with an option term or its label (`fix(52121, "Crusade of Faith")`).

**Skills and relevance** (`skillfacts.pl`)

| Predicate | Role |
|---|---|
| `skill_facts(X, Facts)` | from types and texts: `attack`, `strike`, `dual_wield_only`, `enters_ready_stance`, `weapon(sword)`, `inflicts(A)`, `cannot_inflict(A)`, `needs_on_target(A)`, `usage_condition`… (X: gem Id, skill Id or gem name) |
| `support_facts(Sup, Facts)` | `boosts(inflict(A))`, `removes(inflict(A))`, `adds(usage_condition)`… |
| `support_fit(Sup, X, Verdict, Reasons)` | `ok`, `conflict`, `useless` or `incompatible`, with reasons |
| `weapon_conditions(Text, Conds)` | `hands(one\|two)`, `dual`, `shield`, `class(sword)`… asked by a stat line |
| `stat_relevance(Ref, Template, Spec, Verdict)` | `applies`, `wrong_weapon(Conds)`, `needs_source(A)`, `not_for_skills(Scope)` |
| `node_relevance(Ctx, Id, Spec, Report)`, `alloc_relevance(Ctx, Alloc, Choices, Spec, Lines)` | the same for a node, for a whole allocation |
| `wasted_nodes(Ctx, Alloc, Choices, Spec, Ids)` | allocated nodes none of whose lines apply |

`Spec` is `[loadout(Items), skills(Xs)]`, with `Items` among `one_hand(Class)`, `two_hand(Class)`, `shield`, `buckler`, `focus`, `unarmed`. Facts read from texts come from simple patterns: check a surprising one with `skill_texts_at/4`.

```prolog
?- Ctx = ctx("Duelist", "Duelist2", []), alloc_new(Ctx, A0),
   dependents(Ctx, 7040, []),                          % nothing depends on the Chariot
   find_nodes([kind(notable), tag("Shield"), within(Ctx, A0, 20)], Shield),
   connect_all(Ctx, A0, [60095, 36189 | Shield], A1, []),
   reroute(Ctx, A1, [60095, 36189 | Shield], A2, [avoid([52006, 7040])]),
   support_fit("Incision", "Haemorrhage", V, _).        % V = useless
```

## Example

```prolog
?- consult(model), load_tree('1.0.0'),
   plan_build("Warrior", [targets([1087, 52392, 14540])], B0),
   solve_choices(B0, [str >= 40, dex >= 25], max(str), B),
   build_attributes(B, Attrs).
Attrs = [40, 27, 7].
```

## Structure and content

The graph **structure** (nodes, edges, who may traverse what: `graph.pl`, `passives.pl`) is kept apart from the **content** (what a node gives: `content.pl`, `rules.pl`, `gems.pl`, `keywords.pl`, `mechanics.pl`, `skills.pl`). Paths and validity never read the content; the effects of a build never change the graph.

Parts of the tree that only exist under a condition use one rule on each side:

- structure, `gate(Id, Cond)`: node `Id` can only be traversed when `Cond` holds (other classes' starts, the nodes revealed by the Oracle's *The Unseen Path*);
- content, `alternative(Id, Ref, Cond)`: node `Id` gives `Ref` instead of its own effect when `Cond` holds (class overrides of the shared start areas, e.g. the Witch's *Raw Power* becomes *Raw Destruction*; Abyssal Lich overrides).

A condition is `true`, `class(C)`, `ascendancy(A)`, `allocated(Id)`, `all(L)`, `any(L)` or `not(C)`, evaluated by `holds(Ctx, Cond)` in the context of a build.

## Tags, spells and hits

Every tag is a game **keyword** id (`keyword(K, Term, Definition)`): the passive stats' markup (`[Hit|Hits]` → `"Hit"`), the gem tags (`area` → `"AoESkill"`) and the skill types that mean a keyword (`"Spell"`, `"Attack"`, `"Hit"`, `"Area"` → `"AoESkill"`…). `tagged(Thing, K)` is the unified relation; `keyword_implies/2` adds what follows (a Strike is Melee, Melee is an Attack, Fire is Elemental Damage).

*Spell*, *attack* and *hit* are properties of each **skill**, not of the gem (`skill_is/2`): Burning Effigy summons a totem (neither spell nor hit) whose projectile is a spell that hits. A gem is a spell when one of its skills is (`gem_is/2`).

Each passive stat line keeps its own tags (`mod_tag/3`). Its scope is the tags that describe skills (`stat_scope/3`), and it applies to a skill that has them all (`stat_applies/3`): `"#% increased Attack Damage"` has scope `["Attack"]` and applies to attack skills, which hit (`skill_hit_kind(S, attack_hit)`); `build_skill_summary/3` gives a skill's share of a build's stats.

```prolog
?- gem_named("Fireball", G), gem_main_skill(G, S), skill_keywords(S, Ks).
Ks = ["AoESkill", "ElementalDamage", "Fire", "Hit", "Projectile", "Spell"].
?- gem_named("Spell Echo", SE), gem_named("Frost Bomb", F), gem_supports(SE, F).
true.
```

## Limitations

- Weapon sets are not modelled.
- Attributes do not take equipment into account.
- A stat line with several numbers is summed on one of them (the first followed by `%`, else after `+`/`-`, else the first); the others stay in the template, which is then its own kind of stat. Similar templates are not merged.
- Supports are checked against the skill's own types only (types added by other supports are ignored); gem level requirements are not modelled.
- `plan/4` is greedy: good, but not always optimal.
